import Foundation

public enum LocalAIBackendKind: String, Codable, Sendable, CaseIterable, Hashable {
    case llamaCpp
    case ollama
    case vLLM
    case openAICompatibleMLX
    case tensorFold
    case healthJSON
}

public enum LocalAIHealth: String, Codable, Sendable, Equatable, Hashable {
    case healthy
    case degraded
    case unreachable
    case unknown
}

public struct LocalAIModelInfo: Identifiable, Codable, Sendable, Equatable, Hashable {
    public var id: String
    public var contextLength: Int?
    public var memoryBytes: UInt64?

    public init(id: String, contextLength: Int? = nil, memoryBytes: UInt64? = nil) {
        self.id = id
        self.contextLength = contextLength
        self.memoryBytes = memoryBytes
    }
}

public struct LocalAIEndpoint: Identifiable, Codable, Sendable, Equatable, Hashable {
    public var id: String
    public var name: String
    public var baseURL: URL
    public var kind: LocalAIBackendKind
    public var hostDeviceID: String?

    public init(id: String, name: String, baseURL: URL, kind: LocalAIBackendKind, hostDeviceID: String? = nil) {
        self.id = id
        self.name = name
        self.baseURL = baseURL
        self.kind = kind
        self.hostDeviceID = hostDeviceID
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decode(String.self, forKey: .id)
        self.name = try c.decode(String.self, forKey: .name)
        self.baseURL = try c.decode(URL.self, forKey: .baseURL)
        self.kind = try c.decode(LocalAIBackendKind.self, forKey: .kind)
        self.hostDeviceID = try c.decodeIfPresent(String.self, forKey: .hostDeviceID)
    }
}

public struct LocalAIStatus: Identifiable, Codable, Sendable, Equatable, Hashable {
    public var id: String { endpointID }
    public var endpointID: String
    public var name: String
    public var kind: LocalAIBackendKind
    public var health: LocalAIHealth
    public var loadedModels: [LocalAIModelInfo]
    public var availableModelCount: Int?
    public var hostDeviceID: String?
    public var authRequired: Bool
    public var checkedAt: Date

    public init(
        endpointID: String,
        name: String,
        kind: LocalAIBackendKind,
        health: LocalAIHealth,
        loadedModels: [LocalAIModelInfo] = [],
        availableModelCount: Int? = nil,
        hostDeviceID: String? = nil,
        authRequired: Bool = false,
        checkedAt: Date = Date()
    ) {
        self.endpointID = endpointID
        self.name = name
        self.kind = kind
        self.health = health
        self.loadedModels = loadedModels
        self.availableModelCount = availableModelCount
        self.hostDeviceID = hostDeviceID
        self.authRequired = authRequired
        self.checkedAt = checkedAt
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.endpointID = try c.decode(String.self, forKey: .endpointID)
        self.name = try c.decode(String.self, forKey: .name)
        self.kind = try c.decode(LocalAIBackendKind.self, forKey: .kind)
        self.health = try c.decode(LocalAIHealth.self, forKey: .health)
        self.loadedModels = try c.decodeIfPresent([LocalAIModelInfo].self, forKey: .loadedModels) ?? []
        self.availableModelCount = try c.decodeIfPresent(Int.self, forKey: .availableModelCount)
        self.hostDeviceID = try c.decodeIfPresent(String.self, forKey: .hostDeviceID)
        self.authRequired = try c.decodeIfPresent(Bool.self, forKey: .authRequired) ?? false
        self.checkedAt = try c.decode(Date.self, forKey: .checkedAt)
    }
}
