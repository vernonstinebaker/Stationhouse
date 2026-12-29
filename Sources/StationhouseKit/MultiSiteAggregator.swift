import Foundation

/// Merges snapshots from multiple sites without device ID collisions and applies
/// global manual category overrides.
public enum MultiSiteAggregator {
    public static func namespacedID(siteID: String, deviceID: String) -> String {
        deviceID.contains("::") ? deviceID : "\(siteID)::\(deviceID)"
    }

    public static func mergeSnapshots(
        _ snapshots: [SiteSnapshot],
        classifier: DeviceClassifier? = nil
    ) -> [DeviceNode] {
        var result: [DeviceNode] = []
        var seen: Set<String> = []
        for snapshot in snapshots.sorted(by: { $0.siteID < $1.siteID }) {
            for device in snapshot.devices {
                let mergedID = namespacedID(siteID: snapshot.siteID, deviceID: device.id)
                guard !seen.contains(mergedID) else { continue }
                seen.insert(mergedID)

                var node = device
                node.id = mergedID
                node.siteID = snapshot.siteID
                if let parent = device.parentID {
                    node.parentID = namespacedID(siteID: snapshot.siteID, deviceID: parent)
                }
                if let classifier {
                    node = classifier.classify(node, hints: ClassificationHints(deviceKind: node.kind, name: node.name))
                }
                result.append(node)
            }
        }
        return result
    }
}
