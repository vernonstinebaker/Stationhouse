import Foundation

/// Read-only metadata prober for local AI backends.
///
/// Invariant: only GET metadata endpoints (`/health`, `/props`, `/v1/models`,
/// `/api/tags`, `/api/ps`) are ever requested. Never sends prompts or loads models.
public struct LocalAIProbe: Sendable {
    public let http: any HTTPFetching
    public let timeoutSeconds: TimeInterval

    public init(http: any HTTPFetching, timeoutSeconds: TimeInterval = 5) {
        self.http = http
        self.timeoutSeconds = timeoutSeconds
    }

    public func probeAll(_ endpoints: [LocalAIEndpoint], now: Date = Date()) async -> [LocalAIStatus] {
        var results: [LocalAIStatus] = []
        results.reserveCapacity(endpoints.count)
        for endpoint in endpoints {
            results.append(await probe(endpoint: endpoint, now: now))
        }
        return results
    }

    public func probe(endpoint: LocalAIEndpoint, now: Date = Date()) async -> LocalAIStatus {
        switch endpoint.kind {
        case .llamaCpp:
            return await probeLlamaCpp(endpoint: endpoint, now: now)
        case .ollama:
            return await probeOllama(endpoint: endpoint, now: now)
        case .vLLM:
            return await probeVLLM(endpoint: endpoint, now: now)
        case .openAICompatibleMLX, .tensorFold:
            return await probeOpenAICompatible(endpoint: endpoint, now: now)
        case .healthJSON:
            return await probeHealthJSON(endpoint: endpoint, now: now)
        }
    }

    private func get(_ baseURL: URL, path: String) async throws -> HTTPResponse {
        let trimmed = path.hasPrefix("/") ? String(path.dropFirst()) : path
        let url = baseURL.appendingPathComponent(trimmed)
        var request = URLRequest(url: url, timeoutInterval: timeoutSeconds)
        request.httpMethod = "GET"
        return try await http.fetch(request)
    }

    private func probeLlamaCpp(endpoint: LocalAIEndpoint, now: Date) async -> LocalAIStatus {
        do {
            let healthResp = try await get(endpoint.baseURL, path: "/health")
            let health: LocalAIHealth = healthResp.statusCode == 200 ? .healthy : .degraded
            var models: [LocalAIModelInfo] = []
            if let propsResp = try? await get(endpoint.baseURL, path: "/props"), propsResp.statusCode == 200 {
                models = parseLlamaCppProps(propsResp.body)
            }
            return LocalAIStatus(
                endpointID: endpoint.id,
                name: endpoint.name,
                kind: endpoint.kind,
                health: health,
                loadedModels: models,
                availableModelCount: models.isEmpty ? nil : models.count,
                hostDeviceID: endpoint.hostDeviceID,
                checkedAt: now
            )
        } catch {
            return unreachableStatus(for: endpoint, now: now)
        }
    }

    private func probeOllama(endpoint: LocalAIEndpoint, now: Date) async -> LocalAIStatus {
        do {
            let tagsResp = try await get(endpoint.baseURL, path: "/api/tags")
            guard tagsResp.statusCode == 200 else {
                return LocalAIStatus(endpointID: endpoint.id, name: endpoint.name, kind: endpoint.kind, health: .degraded, hostDeviceID: endpoint.hostDeviceID, checkedAt: now)
            }
            let availableCount = parseOllamaTagsCount(tagsResp.body)
            var loaded: [LocalAIModelInfo] = []
            if let psResp = try? await get(endpoint.baseURL, path: "/api/ps"), psResp.statusCode == 200 {
                loaded = parseOllamaPS(psResp.body)
            }
            return LocalAIStatus(
                endpointID: endpoint.id,
                name: endpoint.name,
                kind: endpoint.kind,
                health: .healthy,
                loadedModels: loaded,
                availableModelCount: availableCount,
                hostDeviceID: endpoint.hostDeviceID,
                checkedAt: now
            )
        } catch {
            return unreachableStatus(for: endpoint, now: now)
        }
    }

    private func probeVLLM(endpoint: LocalAIEndpoint, now: Date) async -> LocalAIStatus {
        do {
            let healthResp = try await get(endpoint.baseURL, path: "/health")
            let health: LocalAIHealth = healthResp.statusCode == 200 ? .healthy : .degraded
            var models: [LocalAIModelInfo] = []
            var authRequired = false
            if let modelsResp = try? await get(endpoint.baseURL, path: "/v1/models") {
                if modelsResp.statusCode == 200 {
                    models = parseOpenAIModels(modelsResp.body)
                } else if modelsResp.statusCode == 401 || modelsResp.statusCode == 403 {
                    authRequired = true
                }
            }
            return LocalAIStatus(
                endpointID: endpoint.id,
                name: endpoint.name,
                kind: endpoint.kind,
                health: health,
                loadedModels: models,
                availableModelCount: models.isEmpty ? nil : models.count,
                hostDeviceID: endpoint.hostDeviceID,
                authRequired: authRequired,
                checkedAt: now
            )
        } catch {
            return unreachableStatus(for: endpoint, now: now)
        }
    }

    private func probeOpenAICompatible(endpoint: LocalAIEndpoint, now: Date) async -> LocalAIStatus {
        do {
            let modelsResp = try await get(endpoint.baseURL, path: "/v1/models")
            if modelsResp.statusCode == 200 {
                let models = parseOpenAIModels(modelsResp.body)
                if !models.isEmpty {
                    return LocalAIStatus(
                        endpointID: endpoint.id,
                        name: endpoint.name,
                        kind: endpoint.kind,
                        health: .healthy,
                        loadedModels: models,
                        availableModelCount: models.count,
                        hostDeviceID: endpoint.hostDeviceID,
                        checkedAt: now
                    )
                }
                // Check /health fallback in case 200 body wasn't an OpenAI model list
                if let healthResp = try? await get(endpoint.baseURL, path: "/health"),
                   healthResp.statusCode == 200 {
                    let healthModels = parseHealthModels(healthResp.body)
                    return LocalAIStatus(
                        endpointID: endpoint.id,
                        name: endpoint.name,
                        kind: endpoint.kind,
                        health: .healthy,
                        loadedModels: healthModels,
                        availableModelCount: healthModels.isEmpty ? nil : healthModels.count,
                        hostDeviceID: endpoint.hostDeviceID,
                        checkedAt: now
                    )
                }
                return LocalAIStatus(
                    endpointID: endpoint.id,
                    name: endpoint.name,
                    kind: endpoint.kind,
                    health: .healthy,
                    loadedModels: [],
                    availableModelCount: nil,
                    hostDeviceID: endpoint.hostDeviceID,
                    checkedAt: now
                )
            }

            if modelsResp.statusCode == 401 || modelsResp.statusCode == 403 {
                if let healthResp = try? await get(endpoint.baseURL, path: "/health"),
                   healthResp.statusCode == 200 {
                    let healthModels = parseHealthModels(healthResp.body)
                    return LocalAIStatus(
                        endpointID: endpoint.id,
                        name: endpoint.name,
                        kind: endpoint.kind,
                        health: .healthy,
                        loadedModels: healthModels,
                        availableModelCount: healthModels.isEmpty ? nil : healthModels.count,
                        hostDeviceID: endpoint.hostDeviceID,
                        authRequired: true,
                        checkedAt: now
                    )
                }
                return LocalAIStatus(
                    endpointID: endpoint.id,
                    name: endpoint.name,
                    kind: endpoint.kind,
                    health: .degraded,
                    loadedModels: [],
                    availableModelCount: nil,
                    hostDeviceID: endpoint.hostDeviceID,
                    authRequired: true,
                    checkedAt: now
                )
            }

            // 404 or non-200 on /v1/models: fall back to /health JSON (e.g., decision model servers)
            if let healthResp = try? await get(endpoint.baseURL, path: "/health"),
               healthResp.statusCode == 200 {
                let healthModels = parseHealthModels(healthResp.body)
                return LocalAIStatus(
                    endpointID: endpoint.id,
                    name: endpoint.name,
                    kind: endpoint.kind,
                    health: .healthy,
                    loadedModels: healthModels,
                    availableModelCount: healthModels.isEmpty ? nil : healthModels.count,
                    hostDeviceID: endpoint.hostDeviceID,
                    checkedAt: now
                )
            }

            return LocalAIStatus(
                endpointID: endpoint.id,
                name: endpoint.name,
                kind: endpoint.kind,
                health: .degraded,
                hostDeviceID: endpoint.hostDeviceID,
                checkedAt: now
            )
        } catch {
            return unreachableStatus(for: endpoint, now: now)
        }
    }

    private func probeHealthJSON(endpoint: LocalAIEndpoint, now: Date) async -> LocalAIStatus {
        do {
            let healthResp = try await get(endpoint.baseURL, path: "/health")
            guard healthResp.statusCode == 200 else {
                return LocalAIStatus(
                    endpointID: endpoint.id,
                    name: endpoint.name,
                    kind: endpoint.kind,
                    health: .degraded,
                    hostDeviceID: endpoint.hostDeviceID,
                    checkedAt: now
                )
            }
            let models = parseHealthModels(healthResp.body)
            let ok = parseHealthOK(healthResp.body) ?? true
            return LocalAIStatus(
                endpointID: endpoint.id,
                name: endpoint.name,
                kind: endpoint.kind,
                health: ok ? .healthy : .degraded,
                loadedModels: models,
                availableModelCount: models.isEmpty ? nil : models.count,
                hostDeviceID: endpoint.hostDeviceID,
                checkedAt: now
            )
        } catch {
            return unreachableStatus(for: endpoint, now: now)
        }
    }

    private func unreachableStatus(for endpoint: LocalAIEndpoint, now: Date) -> LocalAIStatus {
        LocalAIStatus(
            endpointID: endpoint.id,
            name: endpoint.name,
            kind: endpoint.kind,
            health: .unreachable,
            loadedModels: [],
            availableModelCount: nil,
            hostDeviceID: endpoint.hostDeviceID,
            checkedAt: now
        )
    }

    private func parseLlamaCppProps(_ data: Data) -> [LocalAIModelInfo] {
        struct Props: Decodable {
            struct DefaultSettings: Decodable { let n_ctx: Int? }
            let model_path: String?
            let default_generation_settings: DefaultSettings?
        }
        guard let props = try? JSONDecoder().decode(Props.self, from: data), let model = props.model_path, !model.isEmpty else {
            return []
        }
        return [LocalAIModelInfo(id: model, contextLength: props.default_generation_settings?.n_ctx)]
    }

    private func parseOllamaTagsCount(_ data: Data) -> Int? {
        struct Tags: Decodable {
            struct Entry: Decodable { let name: String }
            let models: [Entry]?
        }
        return (try? JSONDecoder().decode(Tags.self, from: data))?.models?.count
    }

    private func parseOllamaPS(_ data: Data) -> [LocalAIModelInfo] {
        struct PS: Decodable {
            struct Entry: Decodable {
                let name: String
                let size_vram: UInt64?
                let context_length: Int?
            }
            let models: [Entry]?
        }
        guard let entries = (try? JSONDecoder().decode(PS.self, from: data))?.models else { return [] }
        return entries.map { LocalAIModelInfo(id: $0.name, contextLength: $0.context_length, memoryBytes: $0.size_vram) }
    }

    private func parseOpenAIModels(_ data: Data) -> [LocalAIModelInfo] {
        struct Models: Decodable {
            struct Entry: Decodable {
                let id: String
                let max_model_len: Int?
                let context_length: Int?
            }
            let data: [Entry]?
        }
        guard let entries = (try? JSONDecoder().decode(Models.self, from: data))?.data else { return [] }
        return entries.map { LocalAIModelInfo(id: $0.id, contextLength: $0.max_model_len ?? $0.context_length) }
    }

    private func parseHealthModels(_ data: Data) -> [LocalAIModelInfo] {
        struct HealthBody: Decodable {
            let model: String?
            let models: [String]?
        }
        guard let parsed = try? JSONDecoder().decode(HealthBody.self, from: data) else { return [] }
        if let single = parsed.model?.trimmingCharacters(in: .whitespacesAndNewlines), !single.isEmpty {
            return [LocalAIModelInfo(id: single)]
        }
        if let list = parsed.models {
            return list.compactMap {
                let trimmed = $0.trimmingCharacters(in: .whitespacesAndNewlines)
                return trimmed.isEmpty ? nil : LocalAIModelInfo(id: trimmed)
            }
        }
        return []
    }

    private func parseHealthOK(_ data: Data) -> Bool? {
        struct StatusBody: Decodable {
            let ok: Bool?
            let status: String?
        }
        guard let parsed = try? JSONDecoder().decode(StatusBody.self, from: data) else { return nil }
        if let ok = parsed.ok { return ok }
        if let s = parsed.status?.lowercased() {
            return s == "ok" || s == "healthy" || s == "ready"
        }
        return nil
    }
}
