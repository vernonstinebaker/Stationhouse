import Foundation

public enum LocalAIBackendKind: String, Codable, Sendable, CaseIterable, Hashable {
    case llamaCpp
    case ollama
    case vLLM
    case openAICompatibleMLX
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

    public init(id: String, name: String, baseURL: URL, kind: LocalAIBackendKind) {
        self.id = id
        self.name = name
        self.baseURL = baseURL
        self.kind = kind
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
    public var checkedAt: Date

    public init(
        endpointID: String,
        name: String,
        kind: LocalAIBackendKind,
        health: LocalAIHealth,
        loadedModels: [LocalAIModelInfo] = [],
        availableModelCount: Int? = nil,
        checkedAt: Date = Date()
    ) {
        self.endpointID = endpointID
        self.name = name
        self.kind = kind
        self.health = health
        self.loadedModels = loadedModels
        self.availableModelCount = availableModelCount
        self.checkedAt = checkedAt
    }
}
