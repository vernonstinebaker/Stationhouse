import Foundation

/// High-water memory pressure band for a device's session peak RAM sample.
public enum MemoryPressureLevel: String, Codable, Sendable, Equatable {
    case normal
    case elevated
    case critical
}

/// Highest observed RAM usage sample recorded for a device during the current session.
public struct MemoryPeakRecord: Codable, Sendable, Equatable {
    public var peakUsedMB: UInt32
    public var totalMB: UInt32?
    public var recordedAt: Date

    public init(peakUsedMB: UInt32, totalMB: UInt32?, recordedAt: Date) {
        self.peakUsedMB = peakUsedMB
        self.totalMB = totalMB
        self.recordedAt = recordedAt
    }

    public var peakFraction: Double? {
        guard let totalMB, totalMB > 0 else { return nil }
        return Double(peakUsedMB) / Double(totalMB)
    }

    public var peakPercent: Int? {
        guard let peakFraction else { return nil }
        return Int((peakFraction * 100.0).rounded())
    }

    public var pressureLevel: MemoryPressureLevel {
        guard let peakFraction else { return .normal }
        if peakFraction >= 0.95 { return .critical }
        if peakFraction >= 0.85 { return .elevated }
        return .normal
    }
}

/// Tracks the rolling session high-water RAM usage per canonical device ID.
/// Missing `memUsedMB` samples are ignored so peaks are never coerced to zero.
public struct MemoryPeakTracker: Sendable, Equatable {
    public private(set) var allPeaks: [String: MemoryPeakRecord] = [:]

    public init() {}

    public mutating func record(deviceID: String, snapshot: StatV2Snapshot) {
        guard let used = snapshot.memUsedMB else { return }
        if let existing = allPeaks[deviceID] {
            if used > existing.peakUsedMB {
                allPeaks[deviceID] = MemoryPeakRecord(
                    peakUsedMB: used,
                    totalMB: snapshot.memTotalMB ?? existing.totalMB,
                    recordedAt: snapshot.sampledAt
                )
            } else if used == existing.peakUsedMB, existing.totalMB == nil, let total = snapshot.memTotalMB {
                allPeaks[deviceID] = MemoryPeakRecord(
                    peakUsedMB: used,
                    totalMB: total,
                    recordedAt: existing.recordedAt
                )
            }
        } else {
            allPeaks[deviceID] = MemoryPeakRecord(
                peakUsedMB: used,
                totalMB: snapshot.memTotalMB,
                recordedAt: snapshot.sampledAt
            )
        }
    }

    public func peak(for deviceID: String) -> MemoryPeakRecord? {
        allPeaks[deviceID]
    }

    public mutating func reset(deviceID: String) {
        allPeaks.removeValue(forKey: deviceID)
    }

    public mutating func resetAll() {
        allPeaks.removeAll()
    }

    public mutating func prune(keepingDeviceIDs activeIDs: Set<String>) {
        allPeaks = allPeaks.filter { activeIDs.contains($0.key) }
    }
}
