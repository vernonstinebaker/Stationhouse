import Foundation

/// Abstraction over persistent storage so tests can run in memory.
public protocol StorePersisting: Sendable {
    func load() throws -> StationhouseStore
    func save(_ store: StationhouseStore) throws
}

/// Atomic JSON file persistence for `StationhouseStore`.
public struct DiskStoreFile: StorePersisting, Sendable {
    public let url: URL

    public init(url: URL) {
        self.url = url
    }

    public func load() throws -> StationhouseStore {
        guard FileManager.default.fileExists(atPath: url.path) else {
            return StationhouseStore.empty()
        }
        let data = try Data(contentsOf: url)
        return try StationhouseStore.decoded(from: data)
    }

    public func save(_ store: StationhouseStore) throws {
        let dir = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let data = try store.encodedJSON()
        try data.write(to: url, options: [.atomic])
    }
}

/// Thread-safe in-memory fake for `StorePersisting`.
public final class InMemoryStoreFile: StorePersisting, @unchecked Sendable {
    private let lock = NSLock()
    private var snapshot: StationhouseStore

    public init(initial: StationhouseStore = .empty()) {
        self.snapshot = initial
    }

    public func load() throws -> StationhouseStore {
        lock.withLock { snapshot }
    }

    public func save(_ store: StationhouseStore) throws {
        lock.withLock { snapshot = store }
    }
}
