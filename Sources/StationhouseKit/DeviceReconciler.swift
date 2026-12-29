import Foundation

/// Pure reconciler preserving tracked devices (`isTrackWhenOffline == true`)
/// across discovery cycles so offline and sleeping devices never vanish when
/// a probe cycle misses them — while dropping superseded legacy IDs (`arp-…`,
/// `mdns-…`, or aliased `ts-…` IDs) that have consolidated onto canonical IDs.
public enum DeviceReconciler {
    public static func reconcile(
        previous: [DeviceNode],
        incoming: [DeviceNode],
        aliases: [String: String] = [:],
        at now: Date,
        sleepGraceSeconds: TimeInterval = 300
    ) -> [DeviceNode] {
        var result: [DeviceNode] = incoming
        let incomingIDs = Set(incoming.map(\.id))

        func canonicalBucketKey(for node: DeviceNode) -> String? {
            let bucket = DeviceDeduplicator.siteBucket(for: node.siteID)
            guard let host = DeviceDeduplicator.canonicalHostname(node.name) else { return nil }
            return "\(bucket)|host:\(host)"
        }

        func exactBucketKey(for node: DeviceNode) -> String? {
            let lower = node.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !lower.isEmpty, lower != "localhost", lower != "router", lower != "gateway", lower != "device", lower != "unknown" else {
                return nil
            }
            let bucket = DeviceDeduplicator.siteBucket(for: node.siteID)
            return "\(bucket)|exact:\(lower)"
        }

        let incomingCanonicalKeys = Set(incoming.compactMap(canonicalBucketKey))
        let incomingExactKeys = Set(incoming.compactMap(exactBucketKey))

        // Prefer most recently seen / canonical `mac-` entries when collapsing legacy offline duplicates
        let orderedPrevious = previous.sorted { lhs, rhs in
            let lIsMAC = lhs.id.hasPrefix("mac-") ? 0 : 1
            let rIsMAC = rhs.id.hasPrefix("mac-") ? 0 : 1
            if lIsMAC != rIsMAC { return lIsMAC < rIsMAC }
            let lSeen = lhs.lastSeen ?? .distantPast
            let rSeen = rhs.lastSeen ?? .distantPast
            if lSeen != rSeen { return lSeen > rSeen }
            return lhs.id < rhs.id
        }

        var retainedIDs: Set<String> = incomingIDs
        var retainedCanonicalKeys: Set<String> = incomingCanonicalKeys
        var retainedExactKeys: Set<String> = incomingExactKeys

        for prev in orderedPrevious where prev.isTrackWhenOffline {
            if incomingIDs.contains(prev.id) || retainedIDs.contains(prev.id) {
                continue
            }
            // Drop legacy ID if its alias resolves to a device already in incoming or retained
            if let canonical = aliases[prev.id], retainedIDs.contains(canonical) {
                continue
            }
            // Drop pre-P0-2 `arp-<mac>` ID when `mac-<hex>` exists
            if prev.id.hasPrefix("arp-"),
               let macHex = DeviceDeduplicator.canonicalMAC(String(prev.id.dropFirst(4))),
               retainedIDs.contains("mac-\(macHex)") {
                continue
            }
            // Drop duplicate sharing the same canonical hostname in the same site bucket
            if let cKey = canonicalBucketKey(for: prev), retainedCanonicalKeys.contains(cKey) {
                continue
            }
            // Drop duplicate sharing the same non-generic exact name in the same site bucket
            if let eKey = exactBucketKey(for: prev), retainedExactKeys.contains(eKey) {
                continue
            }

            var retained = prev
            if let lastSeen = prev.lastSeen {
                let elapsed = now.timeIntervalSince(lastSeen)
                retained.reachability = elapsed <= sleepGraceSeconds ? .sleeping : .offline
            } else {
                retained.reachability = .offline
            }
            result.append(retained)
            retainedIDs.insert(prev.id)
            if let canonical = aliases[prev.id] {
                retainedIDs.insert(canonical)
            }
            if let cKey = canonicalBucketKey(for: prev) {
                retainedCanonicalKeys.insert(cKey)
            }
            if let eKey = exactBucketKey(for: prev) {
                retainedExactKeys.insert(eKey)
            }
        }

        return result.sorted { ($0.effectiveCategory, $0.name, $0.id) < ($1.effectiveCategory, $1.name, $1.id) }
    }
}
