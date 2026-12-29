import Foundation

/// Pure reconciler preserving tracked devices (`isTrackWhenOffline == true`)
/// across discovery cycles so offline and sleeping devices never vanish when
/// a probe cycle misses them.
public enum DeviceReconciler {
    public static func reconcile(
        previous: [DeviceNode],
        incoming: [DeviceNode],
        at now: Date,
        sleepGraceSeconds: TimeInterval = 300
    ) -> [DeviceNode] {
        var result: [DeviceNode] = incoming
        let incomingIDs = Set(incoming.map(\.id))

        for prev in previous where prev.isTrackWhenOffline && !incomingIDs.contains(prev.id) {
            var retained = prev
            if let lastSeen = prev.lastSeen {
                let elapsed = now.timeIntervalSince(lastSeen)
                retained.reachability = elapsed <= sleepGraceSeconds ? .sleeping : .offline
            } else {
                retained.reachability = .offline
            }
            result.append(retained)
        }

        return result.sorted { ($0.effectiveCategory, $0.name, $0.id) < ($1.effectiveCategory, $1.name, $1.id) }
    }
}
