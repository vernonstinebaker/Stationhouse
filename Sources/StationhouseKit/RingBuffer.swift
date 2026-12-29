import Foundation

/// Fixed-capacity ring buffer preserving the most recent `capacity` elements in
/// chronological order. Default capacity 540 holds 90 minutes at 10 s intervals.
public struct RingBuffer<Element: Sendable>: Sendable {
    public let capacity: Int
    private var storage: [Element]

    public init(capacity: Int = 540) {
        self.capacity = max(0, capacity)
        self.storage = []
        if self.capacity > 0 {
            self.storage.reserveCapacity(self.capacity)
        }
    }

    public var count: Int { storage.count }
    public var isEmpty: Bool { storage.isEmpty }
    public var elements: [Element] { storage }

    public mutating func append(_ element: Element) {
        guard capacity > 0 else { return }
        if storage.count == capacity {
            storage.removeFirst()
        }
        storage.append(element)
    }
}

extension RingBuffer: Equatable where Element: Equatable {}
extension RingBuffer: Codable where Element: Codable {}
