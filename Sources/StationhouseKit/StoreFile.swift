import Foundation

public enum StoreLoadError: Error, Sendable, Equatable {
    case corruptFile(backupURL: URL?, underlyingDescription: String)
}

/// Abstraction over persistent storage so tests can run in memory.
public protocol StorePersisting: Sendable {
    func load() throws -> StationhouseStore
    func save(_ store: StationhouseStore) throws
}

/// Atomic JSON file persistence for `StationhouseStore`.
/// Distinguishes missing files (returns `.empty()`) from decode failures
/// (moves the corrupt file aside with a timestamp and throws `StoreLoadError.corruptFile`).
public struct DiskStoreFile: StorePersisting, Sendable {
    public let url: URL

    public init(url: URL) {
        self.url = url
    }

    public func load() throws -> StationhouseStore {
        let fm = FileManager.default
        guard fm.fileExists(atPath: url.path) else {
            return StationhouseStore.empty()
        }
        let data = try Data(contentsOf: url)
        do {
            return try StationhouseStore.decoded(from: data)
        } catch {
            let stamp = Self.compactTimestamp()
            let base = url.deletingPathExtension().lastPathComponent
            let ext = url.pathExtension.isEmpty ? "json" : url.pathExtension
            let backupURL = url.deletingLastPathComponent()
                .appendingPathComponent("\(base).corrupt-\(stamp).\(ext)")
            var movedURL: URL? = nil
            do {
                if fm.fileExists(atPath: backupURL.path) {
                    try fm.removeItem(at: backupURL)
                }
                try fm.moveItem(at: url, to: backupURL)
                movedURL = backupURL
            } catch {
                // Keep original path intact if move fails
                movedURL = nil
            }
            throw StoreLoadError.corruptFile(
                backupURL: movedURL,
                underlyingDescription: error.localizedDescription
            )
        }
    }

    public func save(_ store: StationhouseStore) throws {
        let dir = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let data = try store.encodedJSON()
        try data.write(to: url, options: [.atomic])
    }

    private static func compactTimestamp() -> String {
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.timeZone = TimeZone(secondsFromGMT: 0)
        fmt.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
        return fmt.string(from: Date())
    }
}

/// Background actor for non-blocking disk persistence of `StationhouseStore`.
public actor StorePersistenceActor {
    private let storeFile: any StorePersisting

    public init(storeFile: any StorePersisting) {
        self.storeFile = storeFile
    }

    public func save(_ store: StationhouseStore) throws {
        try storeFile.save(store)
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
