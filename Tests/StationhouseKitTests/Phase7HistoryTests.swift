import Foundation
import Testing
@testable import StationhouseKit

@Suite("Phase 7 — Activity feed, sparklines, and widget DTO")
struct Phase7HistoryTests {
    private let t0 = ISO8601DateFormatter().date(from: "2026-12-29T05:00:00Z")!

    @Test func activity_log_records_state_changes_only() {
        var log = ActivityLog(maxEntries: 10)
        let dOnline = DeviceNode(id: "d1", siteID: "s1", name: "Mac mini", reachability: .online)
        let dSleep = DeviceNode(id: "d1", siteID: "s1", name: "Mac mini", reachability: .sleeping)

        #expect(log.record(device: dOnline, at: t0) == nil)
        #expect(log.record(device: dOnline, at: t0.addingTimeInterval(10)) == nil)
        let event = log.record(device: dSleep, at: t0.addingTimeInterval(20))
        #expect(event?.previousReachability == .online)
        #expect(event?.newReachability == .sleeping)
        #expect(log.events.count == 1)
    }

    @Test func activity_log_is_bounded() {
        var log = ActivityLog(maxEntries: 5)
        for i in 0..<20 {
            let state: DeviceReachability = i.isMultiple(of: 2) ? .online : .offline
            log.record(device: DeviceNode(id: "d1", siteID: "s1", name: "Node", reachability: state), at: t0.addingTimeInterval(Double(i)))
        }
        #expect(log.events.count == 5)
    }

    @Test func sparkline_downsamples_rolling_90_minutes() {
        let samples = (0..<540).map { i in
            TrafficSample(timestamp: t0.addingTimeInterval(Double(i * 10)), rxBytesPerSecond: Double(i), txBytesPerSecond: Double(i * 2))
        }
        let down = SparklineDownsampler.downsample(samples, maxPoints: 36)
        #expect(down.count == 36)
        #expect(down.first!.rxBytesPerSecond < down.last!.rxBytesPerSecond)
    }

    @Test func offline_and_sleeping_badges_derive_from_reachability() {
        #expect(ReachabilityBadge.label(for: .online) == "Online")
        #expect(ReachabilityBadge.label(for: .sleeping) == "Sleeping")
        #expect(ReachabilityBadge.label(for: .offline) == "Offline")
        #expect(ReachabilityBadge.label(for: .unknown) == "Unknown")
    }

    @Test func widget_snapshot_round_trips_through_app_group_dto() throws {
        let dto = WidgetSnapshotDTO.build(
            sites: [
                Site(id: "s1", name: "Primary Home", kind: .home, connectivity: .online),
                Site(id: "s2", name: "Apartment A", kind: .home, connectivity: .dormant)
            ],
            devices: [
                DeviceNode(id: "d1", siteID: "s1", name: "Mac", reachability: .online),
                DeviceNode(id: "d2", siteID: "s1", name: "Fridge", reachability: .sleeping, isTrackWhenOffline: true),
                DeviceNode(id: "d3", siteID: "s1", name: "Sensor", reachability: .offline, isTrackWhenOffline: true)
            ],
            at: t0
        )
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(dto)

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let decoded = try decoder.decode(WidgetSnapshotDTO.self, from: data)
        #expect(decoded == dto)
        #expect(decoded.dormantSiteCount == 1)
        #expect(decoded.sleepingDeviceCount == 1)
    }
}
