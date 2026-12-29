import Foundation
import Testing
@testable import StationhouseKit

@Suite("MemoryPeakTracker — Session Peak RAM & High-Water Thresholds")
struct MemoryPeakTrackerTests {
    private let baseDate = Date(timeIntervalSince1970: 1_800_000_000)

    private func snap(used: UInt32?, total: UInt32? = 4_096, offsetSeconds: TimeInterval = 0) -> StatV2Snapshot {
        StatV2Snapshot(
            version: .v2,
            cpuPercent: 12,
            gpuPercent: nil,
            memUsedMB: used,
            memTotalMB: total,
            sampledAt: baseDate.addingTimeInterval(offsetSeconds)
        )
    }

    @Test func ignoresNilMemoryUsedSamples() {
        var tracker = MemoryPeakTracker()
        tracker.record(deviceID: "box-4g", snapshot: snap(used: nil, total: 4_096))
        #expect(tracker.peak(for: "box-4g") == nil)
        #expect(tracker.allPeaks.isEmpty)
    }

    @Test func ratchetsUpwardAndNeverDecreases() throws {
        var tracker = MemoryPeakTracker()
        tracker.record(deviceID: "box-4g", snapshot: snap(used: 1_800, total: 4_096, offsetSeconds: 0))
        tracker.record(deviceID: "box-4g", snapshot: snap(used: 3_100, total: 4_096, offsetSeconds: 10))
        tracker.record(deviceID: "box-4g", snapshot: snap(used: 2_400, total: 4_096, offsetSeconds: 20))
        // Equal sample keeps original peak timestamp
        tracker.record(deviceID: "box-4g", snapshot: snap(used: 3_100, total: 4_096, offsetSeconds: 30))

        let peak = try #require(tracker.peak(for: "box-4g"))
        #expect(peak.peakUsedMB == 3_100)
        #expect(peak.totalMB == 4_096)
        #expect(peak.recordedAt == baseDate.addingTimeInterval(10))
    }

    @Test func preservesExistingTotalMBWhenNewerSampleOmitsIt() throws {
        var tracker = MemoryPeakTracker()
        tracker.record(deviceID: "box-4g", snapshot: snap(used: 2_000, total: 4_096, offsetSeconds: 0))
        tracker.record(deviceID: "box-4g", snapshot: snap(used: 3_200, total: nil, offsetSeconds: 10))

        let peak = try #require(tracker.peak(for: "box-4g"))
        #expect(peak.peakUsedMB == 3_200)
        #expect(peak.totalMB == 4_096)
    }

    @Test func classifiesPressureThresholdsFor4GBHost() throws {
        var tracker = MemoryPeakTracker()

        // Normal: 2048 / 4096 = 50%
        tracker.record(deviceID: "box", snapshot: snap(used: 2_048, total: 4_096))
        #expect(tracker.peak(for: "box")?.pressureLevel == .normal)
        #expect(tracker.peak(for: "box")?.peakPercent == 50)

        // Elevated: 3500 / 4096 ≈ 85.4%
        tracker.record(deviceID: "box", snapshot: snap(used: 3_500, total: 4_096, offsetSeconds: 10))
        #expect(tracker.peak(for: "box")?.pressureLevel == .elevated)
        #expect(tracker.peak(for: "box")?.peakPercent == 85)

        // Critical: 3900 / 4096 ≈ 95.2%
        tracker.record(deviceID: "box", snapshot: snap(used: 3_900, total: 4_096, offsetSeconds: 20))
        #expect(tracker.peak(for: "box")?.pressureLevel == .critical)
        #expect(tracker.peak(for: "box")?.peakPercent == 95)

        // Unknown / zero total stays normal with nil fraction & percent
        tracker.record(deviceID: "no-total", snapshot: snap(used: 3_900, total: 0))
        let unknown = try #require(tracker.peak(for: "no-total"))
        #expect(unknown.peakFraction == nil)
        #expect(unknown.peakPercent == nil)
        #expect(unknown.pressureLevel == .normal)
    }

    @Test func resetAndPruneRemoveTargetedEntries() {
        var tracker = MemoryPeakTracker()
        tracker.record(deviceID: "a", snapshot: snap(used: 1_000))
        tracker.record(deviceID: "b", snapshot: snap(used: 2_000))
        tracker.record(deviceID: "c", snapshot: snap(used: 3_000))

        tracker.reset(deviceID: "a")
        #expect(tracker.peak(for: "a") == nil)
        #expect(tracker.peak(for: "b") != nil)

        tracker.prune(keepingDeviceIDs: ["b"])
        #expect(tracker.peak(for: "b") != nil)
        #expect(tracker.peak(for: "c") == nil)

        tracker.resetAll()
        #expect(tracker.allPeaks.isEmpty)
    }

    @Test func formatsMemoryMBConciseAndHandlesNil() {
        #expect(DashboardFormatting.formatMemoryMB(nil) == "--")
        #expect(DashboardFormatting.formatMemoryMB(0) == "0M")
        #expect(DashboardFormatting.formatMemoryMB(512) == "512M")
        #expect(DashboardFormatting.formatMemoryMB(1_024) == "1.0G")
        #expect(DashboardFormatting.formatMemoryMB(3_584) == "3.5G")
        #expect(DashboardFormatting.formatMemoryMB(4_096) == "4.0G")
    }
}
