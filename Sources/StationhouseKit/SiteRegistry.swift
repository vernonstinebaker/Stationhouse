import Foundation

/// Exponential backoff policy to limit probe traffic to offline sites.
public struct SiteProbeBackoff: Sendable {
    public let baseInterval: TimeInterval
    public let maxInterval: TimeInterval

    public init(baseInterval: TimeInterval = 30, maxInterval: TimeInterval = 600) {
        self.baseInterval = max(1, baseInterval)
        self.maxInterval = max(self.baseInterval, maxInterval)
    }

    public func nextInterval(failures: Int) -> TimeInterval {
        guard failures > 0 else { return baseInterval }
        let exponent = min(failures - 1, 16)
        return min(maxInterval, baseInterval * pow(2.0, Double(exponent)))
    }

    public mutating func shouldProbe(siteID _: String, failures: Int, lastAttempt: Date?, now: Date) -> Bool {
        guard let lastAttempt else { return true }
        return now.timeIntervalSince(lastAttempt) >= nextInterval(failures: failures)
    }
}

/// Manages configured sites, last-known snapshots, and direct (collector-less) devices.
public struct SiteRegistry: Sendable, Equatable {
    public private(set) var sites: [Site]
    public private(set) var directDevices: [DeviceNode]
    private var snapshotsBySite: [String: SiteSnapshot] = [:]
    private var failureCounts: [String: Int] = [:]

    public init(sites: [Site] = [], directDevices: [DeviceNode] = []) {
        self.sites = sites.sorted { ($0.sortOrder, $0.name) < ($1.sortOrder, $1.name) }
        self.directDevices = directDevices
    }

    public func site(id: String) -> Site? {
        sites.first { $0.id == id }
    }

    public func lastKnownSnapshot(for siteID: String) -> SiteSnapshot? {
        snapshotsBySite[siteID]
    }

    public func failureCount(for siteID: String) -> Int {
        failureCounts[siteID] ?? 0
    }

    public mutating func upsertSite(_ site: Site) {
        if let idx = sites.firstIndex(where: { $0.id == site.id }) {
            sites[idx] = site
        } else {
            sites.append(site)
        }
        sites.sort { ($0.sortOrder, $0.name) < ($1.sortOrder, $1.name) }
    }

    public mutating func removeSite(id: String) {
        sites.removeAll { $0.id == id }
        snapshotsBySite[id] = nil
        failureCounts[id] = nil
        directDevices.removeAll { $0.siteID == id }
    }

    public mutating func recordSuccess(siteID: String, snapshot: SiteSnapshot, at date: Date) {
        snapshotsBySite[siteID] = snapshot
        failureCounts[siteID] = 0
        if let idx = sites.firstIndex(where: { $0.id == siteID }) {
            sites[idx] = SiteReachability.afterSuccessfulProbe(sites[idx], at: date)
        }
    }

    public mutating func recordFailure(siteID: String, at _: Date) {
        failureCounts[siteID] = (failureCounts[siteID] ?? 0) + 1
        if let idx = sites.firstIndex(where: { $0.id == siteID }) {
            sites[idx] = SiteReachability.afterFailedProbe(sites[idx])
        }
    }

    public func allDevices(classifier: DeviceClassifier? = nil) -> [DeviceNode] {
        var collected = MultiSiteAggregator.mergeSnapshots(
            Array(snapshotsBySite.values),
            classifier: classifier
        )
        for device in directDevices {
            var node = device
            if let classifier {
                if let manual = classifier.manualOverrides[node.id], classifier.category(id: manual) != nil {
                    node.manualCategoryOverride = manual
                } else if classifier.category(id: node.autoCategory) == nil {
                    node = classifier.classify(node, hints: ClassificationHints(deviceKind: node.kind, name: node.name))
                }
            }
            if !collected.contains(where: { $0.id == node.id }) {
                collected.append(node)
            }
        }
        return collected
    }
}
