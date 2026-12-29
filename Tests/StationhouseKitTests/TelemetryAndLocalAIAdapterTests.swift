import Foundation
import Testing
@testable import StationhouseKit

private func fixturesDirectory() -> URL {
    URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appendingPathComponent("Fixtures")
}

private actor FakeHTTPClient: HTTPFetching {
    struct RecordedRequest: Sendable, Equatable {
        let method: String
        let path: String
    }

    private(set) var requests: [RecordedRequest] = []
    private let responder: @Sendable (URLRequest) throws -> HTTPResponse

    init(responder: @escaping @Sendable (URLRequest) throws -> HTTPResponse) {
        self.responder = responder
    }

    func fetch(_ request: URLRequest) async throws -> HTTPResponse {
        let method = request.httpMethod ?? "GET"
        let path = request.url?.path ?? ""
        requests.append(RecordedRequest(method: method, path: path))
        return try responder(request)
    }

    func recordedRequests() -> [RecordedRequest] {
        requests
    }
}

@Suite("Phase 2 — Existing telemetry & Local AI adapter layer")
struct TelemetryAndLocalAIAdapterTests {
    private let baseTime = ISO8601DateFormatter().date(from: "2026-12-29T05:00:00Z")!

    @Test func stat_v2_parser_matches_telemetrydashboard_golden() throws {
        let url = fixturesDirectory().appendingPathComponent("stat_v2_golden.txt")
        let line = try String(contentsOf: url, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)
        let snapshot = try StatV2Parser().parse(line, sampledAt: baseTime)

        #expect(snapshot.version == .v2)
        #expect(snapshot.cpuPercent == 6)
        #expect(snapshot.gpuPercent == 91)
        #expect(snapshot.memUsedMB == 46_328)
        #expect(snapshot.memTotalMB == 130_661)
        #expect(snapshot.temperatureC == 60)
        #expect(snapshot.powerDeciwatts == 410)
        #expect(snapshot.cores.count == 20)
        #expect(snapshot.host == "spark-1a2b")
        #expect(snapshot.gpuMHz == 2405)
        #expect(snapshot.gpuStuck == false)
    }

    @Test func stat_v2_missing_metric_dash_stays_nil() throws {
        let line = "stat - 45 - 65536 - - - mac-node - -"
        let snapshot = try StatV2Parser().parse(line, sampledAt: baseTime)

        #expect(snapshot.cpuPercent == nil)
        #expect(snapshot.gpuPercent == 45)
        #expect(snapshot.memUsedMB == nil)
        #expect(snapshot.memTotalMB == 65_536)
        #expect(snapshot.temperatureC == nil)
        #expect(snapshot.powerDeciwatts == nil)
        #expect(snapshot.cores.isEmpty)
        #expect(snapshot.host == "mac-node")
        #expect(snapshot.gpuMHz == nil)
        #expect(snapshot.gpuStuck == nil)
    }

    @Test func stat_v2_stale_after_threshold() throws {
        let snapshot = try StatV2Parser().parse(
            "stat 10 20 1000 8000 45 120 10,10 mac-node 1000 0",
            sampledAt: baseTime
        )
        #expect(snapshot.isStale(at: baseTime.addingTimeInterval(29), threshold: 30) == false)
        #expect(snapshot.isStale(at: baseTime.addingTimeInterval(31), threshold: 30) == true)
    }

    @Test func ai_probe_llamacpp_reads_props_and_health_metadata() async throws {
        let client = FakeHTTPClient { request in
            switch request.url?.path {
            case "/health":
                return HTTPResponse(statusCode: 200, body: Data(#"{"status":"ok"}"#.utf8))
            case "/props":
                return HTTPResponse(statusCode: 200, body: Data(#"{"model_path":"Qwen3-30B.gguf","default_generation_settings":{"n_ctx":32768}}"#.utf8))
            default:
                return HTTPResponse(statusCode: 404, body: Data())
            }
        }

        let probe = LocalAIProbe(http: client)
        let status = await probe.probe(endpoint: LocalAIEndpoint(id: "lc-1", name: "Local llama.cpp", baseURL: URL(string: "http://ai-node.example:8080")!, kind: .llamaCpp))

        #expect(status.health == .healthy)
        #expect(status.loadedModels.count == 1)
        #expect(status.loadedModels.first?.id == "Qwen3-30B.gguf")
        #expect(status.loadedModels.first?.contextLength == 32_768)
    }

    @Test func ai_probe_ollama_reads_tags_and_ps() async throws {
        let client = FakeHTTPClient { request in
            switch request.url?.path {
            case "/api/tags":
                return HTTPResponse(statusCode: 200, body: Data(#"{"models":[{"name":"qwen3:8b","size":5000000000}]}"#.utf8))
            case "/api/ps":
                return HTTPResponse(statusCode: 200, body: Data(#"{"models":[{"name":"qwen3:8b","size_vram":4800000000,"context_length":16384}]}"#.utf8))
            default:
                return HTTPResponse(statusCode: 404, body: Data())
            }
        }

        let probe = LocalAIProbe(http: client)
        let status = await probe.probe(endpoint: LocalAIEndpoint(id: "ol-1", name: "Ollama Node", baseURL: URL(string: "http://ollama.example:11434")!, kind: .ollama))

        #expect(status.health == .healthy)
        #expect(status.loadedModels.first?.id == "qwen3:8b")
        #expect(status.loadedModels.first?.contextLength == 16_384)
        #expect(status.availableModelCount == 1)
    }

    @Test func ai_probe_vllm_handles_plain_text_health_and_v1_models() async throws {
        let client = FakeHTTPClient { request in
            switch request.url?.path {
            case "/health":
                return HTTPResponse(statusCode: 200, body: Data("ok".utf8))
            case "/v1/models":
                return HTTPResponse(statusCode: 200, body: Data(#"{"data":[{"id":"spark/Qwen3-Flash","max_model_len":65536}]}"#.utf8))
            default:
                return HTTPResponse(statusCode: 404, body: Data())
            }
        }

        let probe = LocalAIProbe(http: client)
        let status = await probe.probe(endpoint: LocalAIEndpoint(id: "vl-1", name: "Spark vLLM", baseURL: URL(string: "http://spark.example:8888")!, kind: .vLLM))

        #expect(status.health == .healthy)
        #expect(status.loadedModels.first?.id == "spark/Qwen3-Flash")
        #expect(status.loadedModels.first?.contextLength == 65_536)
    }

    @Test func ai_probe_openai_compatible_mlx_uses_v1_models() async throws {
        let client = FakeHTTPClient { request in
            switch request.url?.path {
            case "/v1/models":
                return HTTPResponse(statusCode: 200, body: Data(#"{"data":[{"id":"mlx-community/Qwen3-27B-4bit"},{"id":"mlx-community/Inkling-2-Mini-4bit"}]}"#.utf8))
            default:
                return HTTPResponse(statusCode: 404, body: Data())
            }
        }

        let probe = LocalAIProbe(http: client)
        let status = await probe.probe(endpoint: LocalAIEndpoint(id: "mlx-1", name: "LLMServerPlus", baseURL: URL(string: "http://mac.example:5801")!, kind: .openAICompatibleMLX))

        #expect(status.health == .healthy)
        #expect(status.loadedModels.count == 2)
    }

    @Test func ai_probe_never_sends_generation_requests() async throws {
        let client = FakeHTTPClient { _ in
            HTTPResponse(statusCode: 200, body: Data(#"{"data":[{"id":"test-model"}]}"#.utf8))
        }
        let probe = LocalAIProbe(http: client)
        let allowedPaths: Set<String> = ["/health", "/props", "/v1/models", "/api/tags", "/api/ps"]

        for kind in LocalAIBackendKind.allCases {
            _ = await probe.probe(endpoint: LocalAIEndpoint(id: "id-\(kind.rawValue)", name: kind.rawValue, baseURL: URL(string: "http://ai.example:8000")!, kind: kind))
        }

        let recorded = await client.recordedRequests()
        #expect(!recorded.isEmpty)
        for req in recorded {
            #expect(req.method == "GET")
            #expect(allowedPaths.contains(req.path))
        }
    }

    @Test func ai_probe_unreachable_backend_reports_unknown_not_crash() async throws {
        let client = FakeHTTPClient { _ in
            throw URLError(.cannotConnectToHost)
        }
        let probe = LocalAIProbe(http: client)
        let status = await probe.probe(endpoint: LocalAIEndpoint(id: "down-1", name: "Offline Node", baseURL: URL(string: "http://down.example:8000")!, kind: .vLLM))

        #expect(status.health == .unreachable)
        #expect(status.loadedModels.isEmpty)
        #expect(status.availableModelCount == nil)
    }

    @Test func multiple_backends_reported_side_by_side() async throws {
        let client = FakeHTTPClient { request in
            let host = request.url?.host ?? ""
            if host == "mac.example" {
                return HTTPResponse(statusCode: 200, body: Data(#"{"data":[{"id":"mlx-model"}]}"#.utf8))
            }
            if request.url?.path == "/health" {
                return HTTPResponse(statusCode: 200, body: Data("ok".utf8))
            }
            return HTTPResponse(statusCode: 200, body: Data(#"{"data":[{"id":"vllm-model"}]}"#.utf8))
        }

        let probe = LocalAIProbe(http: client)
        let results = await probe.probeAll([
            LocalAIEndpoint(id: "mac", name: "LLMServerPlus", baseURL: URL(string: "http://mac.example:5801")!, kind: .openAICompatibleMLX),
            LocalAIEndpoint(id: "spark", name: "Spark vLLM", baseURL: URL(string: "http://spark.example:8888")!, kind: .vLLM)
        ])

        #expect(results.count == 2)
        #expect(results.map(\.endpointID) == ["mac", "spark"])
        #expect(results[0].loadedModels.first?.id == "mlx-model")
        #expect(results[1].loadedModels.first?.id == "vllm-model")
    }
}
