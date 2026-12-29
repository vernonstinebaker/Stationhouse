import Foundation

public struct TrafficSample: Codable, Sendable, Equatable, Hashable {
    public var timestamp: Date
    public var rxBytesPerSecond: Double
    public var txBytesPerSecond: Double

    public init(timestamp: Date, rxBytesPerSecond: Double, txBytesPerSecond: Double) {
        self.timestamp = timestamp
        self.rxBytesPerSecond = rxBytesPerSecond
        self.txBytesPerSecond = txBytesPerSecond
    }
}

/// Computes non-negative Rx/Tx byte rates between sequential Tailscale counter
/// snapshots and stores a rolling window per peer (default 90 min at 10 s).
public struct TrafficSampler: Sendable {
    private struct Counter {
        let rx: UInt64
        let tx: UInt64
        let at: Date
    }

    public let capacity: Int
    private var lastCounters: [String: Counter] = [:]
    private var seriesByPeer: [String: RingBuffer<TrafficSample>] = [:]

    public init(capacity: Int = 540) {
        self.capacity = capacity
    }

    @discardableResult
    public mutating func record(peerID: String, rxBytes: UInt64, txBytes: UInt64, at date: Date) -> TrafficSample? {
        defer { lastCounters[peerID] = Counter(rx: rxBytes, tx: txBytes, at: date) }
        guard let previous = lastCounters[peerID] else { return nil }
        let dt = date.timeIntervalSince(previous.at)
        guard dt > 0 else { return nil }

        let rxDelta = rxBytes >= previous.rx ? Double(rxBytes - previous.rx) : 0
        let txDelta = txBytes >= previous.tx ? Double(txBytes - previous.tx) : 0
        let sample = TrafficSample(
            timestamp: date,
            rxBytesPerSecond: rxDelta / dt,
            txBytesPerSecond: txDelta / dt
        )
        var buffer = seriesByPeer[peerID] ?? RingBuffer<TrafficSample>(capacity: capacity)
        buffer.append(sample)
        seriesByPeer[peerID] = buffer
        return sample
    }

    public func samples(for peerID: String) -> [TrafficSample] {
        seriesByPeer[peerID]?.elements ?? []
    }
}
