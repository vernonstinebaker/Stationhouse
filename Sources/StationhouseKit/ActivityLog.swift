import Foundation

public struct ActivityEvent: Identifiable, Codable, Sendable, Equatable, Hashable {
    public var id: String
    public var timestamp: Date
    public var siteID: String
    public var deviceID: String
    public var deviceName: String
    public var previousReachability: DeviceReachability
    public var newReachability: DeviceReachability

    public init(
        id: String = UUID().uuidString,
        timestamp: Date,
        siteID: String,
        deviceID: String,
        deviceName: String,
        previousReachability: DeviceReachability,
        newReachability: DeviceReachability
    ) {
        self.id = id
        self.timestamp = timestamp
        self.siteID = siteID
        self.deviceID = deviceID
        self.deviceName = deviceName
        self.previousReachability = previousReachability
        self.newReachability = newReachability
    }
}

/// Bounded activity log that records reachability state changes only.
public struct ActivityLog: Sendable, Equatable {
    public let maxEntries: Int
    public private(set) var events: [ActivityEvent] = []
    private var lastStates: [String: DeviceReachability] = [:]

    public init(maxEntries: Int = 200) {
        self.maxEntries = max(1, maxEntries)
    }

    @discardableResult
    public mutating func record(
        device: DeviceNode,
        at date: Date
    ) -> ActivityEvent? {
        let key = "\(device.siteID)::\(device.id)"
        defer { lastStates[key] = device.reachability }
        guard let previous = lastStates[key] else { return nil }
        guard previous != device.reachability else { return nil }

        let event = ActivityEvent(
            timestamp: date,
            siteID: device.siteID,
            deviceID: device.id,
            deviceName: device.name,
            previousReachability: previous,
            newReachability: device.reachability
        )
        events.append(event)
        if events.count > maxEntries {
            events.removeFirst(events.count - maxEntries)
        }
        return event
    }

    /// Removes cached reachability entries for devices no longer tracked.
    public mutating func prune(keepingDeviceIDs activeIDs: Set<String>) {
        lastStates = lastStates.filter { key, _ in
            guard let sep = key.range(of: "::") else { return true }
            let devID = String(key[sep.upperBound...])
            return activeIDs.contains(devID)
        }
    }
}

public enum SparklineDownsampler {
    /// Downsamples a rolling sample series into at most `targetBuckets` points by
    /// averaging each bucket so sparklines stay lightweight across 90 minutes.
    public static func downsample(_ samples: [TrafficSample], maxPoints: Int) -> [TrafficSample] {
        guard maxPoints > 0, !samples.isEmpty else { return [] }
        guard samples.count > maxPoints else { return samples }

        let bucketSize = Double(samples.count) / Double(maxPoints)
        var result: [TrafficSample] = []
        result.reserveCapacity(maxPoints)
        for bucket in 0..<maxPoints {
            let start = Int(Double(bucket) * bucketSize)
            let end = min(samples.count, max(start + 1, Int(Double(bucket + 1) * bucketSize)))
            let slice = samples[start..<end]
            let avgRx = slice.map(\.rxBytesPerSecond).reduce(0, +) / Double(slice.count)
            let avgTx = slice.map(\.txBytesPerSecond).reduce(0, +) / Double(slice.count)
            result.append(TrafficSample(timestamp: slice.last!.timestamp, rxBytesPerSecond: avgRx, txBytesPerSecond: avgTx))
        }
        return result
    }
}

public struct WidgetSnapshotDTO: Codable, Sendable, Equatable {
    public var capturedAt: Date
    public var siteCount: Int
    public var onlineDeviceCount: Int
    public var sleepingDeviceCount: Int
    public var offlineDeviceCount: Int
    public var dormantSiteCount: Int

    public init(
        capturedAt: Date,
        siteCount: Int,
        onlineDeviceCount: Int,
        sleepingDeviceCount: Int,
        offlineDeviceCount: Int,
        dormantSiteCount: Int
    ) {
        self.capturedAt = capturedAt
        self.siteCount = siteCount
        self.onlineDeviceCount = onlineDeviceCount
        self.sleepingDeviceCount = sleepingDeviceCount
        self.offlineDeviceCount = offlineDeviceCount
        self.dormantSiteCount = dormantSiteCount
    }

    public static func build(sites: [Site], devices: [DeviceNode], at date: Date) -> WidgetSnapshotDTO {
        WidgetSnapshotDTO(
            capturedAt: date,
            siteCount: sites.count,
            onlineDeviceCount: devices.filter { $0.reachability == .online }.count,
            sleepingDeviceCount: devices.filter { $0.reachability == .sleeping }.count,
            offlineDeviceCount: devices.filter { $0.reachability == .offline }.count,
            dormantSiteCount: sites.filter { $0.connectivity == .dormant }.count
        )
    }
}

public enum ReachabilityBadge {
    public static func label(for reachability: DeviceReachability) -> String {
        switch reachability {
        case .online: "Online"
        case .sleeping: "Sleeping"
        case .offline: "Offline"
        case .unknown: "Unknown"
        }
    }
}
