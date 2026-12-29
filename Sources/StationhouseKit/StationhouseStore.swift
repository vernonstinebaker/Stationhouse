import Foundation

/// Versioned, JSON-persistable snapshot of Stationhouse sites, devices,
/// categories, and manual overrides.
public struct StationhouseStore: Codable, Sendable, Equatable {
    public static let currentSchemaVersion = 1

    public var schemaVersion: Int
    public var savedAt: Date
    public var sites: [Site]
    public var devices: [DeviceNode]
    public var classifier: DeviceClassifier

    public init(
        schemaVersion: Int = Self.currentSchemaVersion,
        savedAt: Date = Date(),
        sites: [Site] = [],
        devices: [DeviceNode] = [],
        classifier: DeviceClassifier = DeviceClassifier()
    ) {
        self.schemaVersion = schemaVersion
        self.savedAt = savedAt
        self.sites = sites
        self.devices = devices
        self.classifier = classifier
    }

    public static func empty(savedAt: Date = Date()) -> StationhouseStore {
        StationhouseStore(savedAt: savedAt)
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.schemaVersion = try c.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? Self.currentSchemaVersion
        self.savedAt = try c.decodeIfPresent(Date.self, forKey: .savedAt) ?? Date(timeIntervalSince1970: 0)
        self.sites = try c.decodeIfPresent([Site].self, forKey: .sites) ?? []
        self.devices = try c.decodeIfPresent([DeviceNode].self, forKey: .devices) ?? []
        self.classifier = try c.decodeIfPresent(DeviceClassifier.self, forKey: .classifier) ?? DeviceClassifier()
    }

    /// Encodes the store as pretty-printed, sorted-keys JSON with ISO-8601 dates.
    public func encodedJSON() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(self)
    }

    /// Decodes a store from ISO-8601 JSON, tolerating unknown future fields.
    public static func decoded(from data: Data) throws -> StationhouseStore {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(StationhouseStore.self, from: data)
    }
}
