import Foundation
import Testing
@testable import StationhouseKit

private func fixturesDirectory() -> URL {
    URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appendingPathComponent("Fixtures")
}

private struct FakeMDNSBrowser: MDNSBrowsing {
    let records: [MDNSServiceRecord]
    func browse() async -> [MDNSServiceRecord] { records }
}

private actor RecordingHTTPFetcher: HTTPFetching {
    private(set) var methods: [String] = []
    func fetch(_ request: URLRequest) async throws -> HTTPResponse {
        methods.append(request.httpMethod ?? "GET")
        return HTTPResponse(statusCode: 200, body: Data("ok".utf8))
    }
    func recordedMethods() -> [String] { methods }
}

@Suite("Phase 4 — Per-site LAN prober & gateway drill-down")
struct LANProberAndCollectorTests {
    private let t0 = ISO8601DateFormatter().date(from: "2026-12-29T05:00:00Z")!

    @Test func mdns_records_map_to_device_hints() async {
        let browser = FakeMDNSBrowser(records: [
            MDNSServiceRecord(stableID: "appletv-living", name: "Living Room TV", serviceType: "_airplay._tcp", lastAddress: "198.51.100.20")
        ])
        let records = await browser.browse()
        let hints = records[0].classificationHints
        #expect(hints.mdnsServices.contains("_airplay._tcp"))
        #expect(DeviceClassifier().automaticCategoryID(for: hints) == DeviceCategory.media.id)
    }

    @Test func probe_results_merge_by_stable_identity_not_ip() {
        let first = ProbeObservation(stableID: "mac-mini-uuid", name: "Desk Mini", address: "198.51.100.10", hints: ClassificationHints(deviceKind: .computer))
        let second = ProbeObservation(stableID: "mac-mini-uuid", name: "Desk Mini", address: "198.51.100.44", hints: ClassificationHints(operatingSystem: "macOS", probeSource: "telemetry"))
        let merged = LANProber.merge(siteID: "site-1", observations: [first, second], at: t0)

        #expect(merged.count == 1)
        #expect(merged[0].id == "mac-mini-uuid")
        #expect(merged[0].capabilities.contains(.readOnlyTelemetry))
    }

    @Test func reachability_timeout_marks_offline_after_n_failures() {
        var tracker = ReachabilityTracker(failureThreshold: 3)
        #expect(tracker.recordSuccess(id: "dev-1", at: t0) == .online)
        #expect(tracker.recordFailure(id: "dev-1", at: t0.addingTimeInterval(10)) == .online)
        #expect(tracker.recordFailure(id: "dev-1", at: t0.addingTimeInterval(20)) == .online)
        #expect(tracker.recordFailure(id: "dev-1", at: t0.addingTimeInterval(30)) == .offline)
    }

    @Test func appliance_sleep_state_machine_online_sleeping_offline_with_last_seen() {
        var sm = ApplianceSleepStateMachine(sleepAfter: 60, offlineAfter: 300)
        let s1 = sm.transition(current: .online, lastSeen: t0, now: t0.addingTimeInterval(30))
        #expect(s1.reachability == .online)
        #expect(s1.lastSeen == t0)

        let s2 = sm.transition(current: s1.reachability, lastSeen: s1.lastSeen, now: t0.addingTimeInterval(120))
        #expect(s2.reachability == .sleeping)
        #expect(s2.lastSeen == t0)

        let s3 = sm.transition(current: s2.reachability, lastSeen: s2.lastSeen, now: t0.addingTimeInterval(400))
        #expect(s3.reachability == .offline)
        #expect(s3.lastSeen == t0)
    }

    @Test func tracked_offline_appliance_remains_in_snapshot() {
        let fridge = DeviceNode(
            id: "dev-fridge",
            siteID: "site-1",
            name: "Kitchen Fridge",
            kind: .appliance,
            autoCategory: DeviceCategory.home.id,
            reachability: .offline,
            lastSeen: t0,
            isTrackWhenOffline: true
        )
        let transient = DeviceNode(
            id: "dev-guest",
            siteID: "site-1",
            name: "Guest Phone",
            kind: .phone,
            reachability: .offline,
            isTrackWhenOffline: false
        )
        let snapshot = SiteSnapshot.build(siteID: "site-1", devices: [fridge, transient], capturedAt: t0)
        #expect(snapshot.devices.map(\.id) == ["dev-fridge"])
        #expect(snapshot.devices.first?.showsLastSeenBadge == true)
    }

    @Test func gateway_adapter_builds_parent_child_tree() throws {
        let url = fixturesDirectory().appendingPathComponent("gateway_xiaomi_golden.json")
        let nodes = try GatewayAdapter.decodeFixture(from: Data(contentsOf: url), siteID: "site-1", at: t0)
        let tree = DeviceTree(nodes: nodes)
        #expect(tree.roots.count == 1)
        #expect(tree.roots[0].id == "gw-xiaomi-01")
        #expect(tree.children(of: "gw-xiaomi-01").count == 3)
        #expect(tree.descendants(of: "gw-xiaomi-01").count == 3)
    }

    @Test func nas_router_media_adapters_classify_into_expected_categories() {
        let classifier = DeviceClassifier()
        let nas = classifier.classify(DeviceNode(id: "nas-1", siteID: "s1", name: "Home NAS"), hints: ClassificationHints(deviceKind: .nas, vendor: "TerraMaster"))
        let router = classifier.classify(DeviceNode(id: "rtr-1", siteID: "s1", name: "Core Router"), hints: ClassificationHints(deviceKind: .router, probeSource: "router"))
        let media = classifier.classify(DeviceNode(id: "atv-1", siteID: "s1", name: "Apple TV"), hints: ClassificationHints(deviceKind: .appleTV, mdnsServices: ["_airplay._tcp"]))

        #expect(nas.effectiveCategory == DeviceCategory.computers.id)
        #expect(router.effectiveCategory == DeviceCategory.network.id)
        #expect(media.effectiveCategory == DeviceCategory.media.id)
    }

    @Test func snapshot_api_is_read_only_get_only() throws {
        let snapshot = SiteSnapshot(siteID: "site-1", capturedAt: t0, devices: [])
        let api = CollectorAPI(snapshotProvider: { snapshot })

        let getResp = api.handle(method: "GET", path: "/snapshot")
        #expect(getResp.statusCode == 200)

        let healthResp = api.handle(method: "GET", path: "/health")
        #expect(healthResp.statusCode == 200)

        for writeMethod in ["POST", "PUT", "PATCH", "DELETE"] {
            let rejected = api.handle(method: writeMethod, path: "/snapshot")
            #expect(rejected.statusCode == 405)
        }
    }

    @Test func prober_never_sends_write_methods() async {
        let fetcher = RecordingHTTPFetcher()
        let prober = LANProber(http: fetcher)
        _ = await prober.probeHTTPHealth(url: URL(string: "http://device.example:8080/health")!)
        let methods = await fetcher.recordedMethods()
        #expect(methods == ["GET"])
    }
}
