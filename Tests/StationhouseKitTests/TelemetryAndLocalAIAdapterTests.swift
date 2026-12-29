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

    @Test func tensorFoldAuthRequiredFallsBackToHealthAndReportsHealthy() async throws {
        let client = FakeHTTPClient { request in
            switch request.url?.path {
            case "/v1/models":
                return HTTPResponse(statusCode: 401, body: Data(#"{"error":{"code":"invalid_api_key"}}"#.utf8))
            case "/health":
                return HTTPResponse(statusCode: 200, body: Data(#"{"status":"ok"}"#.utf8))
            default:
                return HTTPResponse(statusCode: 404, body: Data())
            }
        }
        let probe = LocalAIProbe(http: client)
        let ep = LocalAIEndpoint(id: "tf-1", name: "TensorFold", baseURL: URL(string: "http://tf.example:8889")!, kind: .tensorFold, hostDeviceID: "ts-self")
        let status = await probe.probe(endpoint: ep, now: baseTime)

        #expect(status.health == .healthy)
        #expect(status.authRequired == true)
        #expect(status.hostDeviceID == "ts-self")
        #expect(status.loadedModels.isEmpty)
    }

    @Test func openAICompatible404FallsBackToHealthJSONModelName() async throws {
        let client = FakeHTTPClient { request in
            switch request.url?.path {
            case "/v1/models":
                return HTTPResponse(statusCode: 404, body: Data(#"{"ok":false,"error":"not_found"}"#.utf8))
            case "/health":
                return HTTPResponse(statusCode: 200, body: Data(#"{"ok":true,"model":"ExampleOrg/Decision-3B"}"#.utf8))
            default:
                return HTTPResponse(statusCode: 404, body: Data())
            }
        }
        let probe = LocalAIProbe(http: client)
        let status = await probe.probe(endpoint: LocalAIEndpoint(id: "dec-1", name: "Decision", baseURL: URL(string: "http://dec.example:5812")!, kind: .openAICompatibleMLX))

        #expect(status.health == .healthy)
        #expect(status.loadedModels.map(\.id) == ["ExampleOrg/Decision-3B"])
    }

    @Test func healthJSONBackendReadsModelAndStatus() async throws {
        let client = FakeHTTPClient { request in
            if request.url?.path == "/health" {
                return HTTPResponse(statusCode: 200, body: Data(#"{"ok":true,"model":"ExampleOrg/d1-3B"}"#.utf8))
            }
            return HTTPResponse(statusCode: 404, body: Data())
        }
        let probe = LocalAIProbe(http: client)
        let ep = LocalAIEndpoint(id: "h-1", name: "Decision Server", baseURL: URL(string: "http://mba.example:5812")!, kind: .healthJSON, hostDeviceID: "ts-mba")
        let status = await probe.probe(endpoint: ep, now: baseTime)

        #expect(status.health == .healthy)
        #expect(status.loadedModels.map(\.id) == ["ExampleOrg/d1-3B"])
        #expect(status.hostDeviceID == "ts-mba")
    }

    @Test func portCatalogLabelsAndScannedPortCodableRoundTrip() throws {
        #expect(PortCatalog.serviceName(for: 5801) == "LLMServerPlus")
        #expect(PortCatalog.serviceName(for: 8889) == "TensorFold")
        #expect(PortCatalog.serviceName(for: 5812) == "Decision Model")
        #expect(PortCatalog.serviceName(for: 5280) == "Telemetry Agent")
        #expect(PortCatalog.defaultPorts.contains(62078))
        #expect(PortCatalog.serviceName(for: 62078) == "Apple Mobile (lockdownd)")
        #expect(PortCatalog.serviceName(for: 49999) == "TCP 49999")

        let port = ScannedPort(port: 8090, serviceName: "Dashboard", banner: "Stationhouse")
        let data = try JSONEncoder().encode(port)
        let decoded = try JSONDecoder().decode(ScannedPort.self, from: data)
        #expect(decoded == port)
        #expect(decoded.id == 8090)
    }

    @Test func localAIModelsDecodeBackwardsCompatiblyWithoutNewFields() throws {
        let json = #"{"endpointID":"e1","name":"MLX","kind":"openAICompatibleMLX","health":"healthy","checkedAt":0}"#
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        let status = try decoder.decode(LocalAIStatus.self, from: Data(json.utf8))
        #expect(status.hostDeviceID == nil)
        #expect(status.authRequired == false)
        #expect(status.loadedModels.isEmpty)
    }

    @Test func mergeWithMetadataCollectsUnionedIPsAndServices() {
        let a = DiscoveryObservation(stableID: "ts-1", siteID: "site-tailnet", name: "mac-one", ipAddresses: ["198.51.100.1"], kind: .computer, source: "tailscale")
        let b = DiscoveryObservation(stableID: "arp-1", siteID: "site-local", name: "mac-one.local", ipAddresses: ["192.0.2.10"], mdnsServices: ["_airplay._tcp"], kind: .computer, source: "mdns")
        let res = DeviceDeduplicator.mergeWithMetadata(observations: [a, b])
        #expect(res.nodes.count == 1)
        let id = res.nodes[0].id
        #expect(res.ipAddressesByDeviceID[id] == ["198.51.100.1", "192.0.2.10"])
        #expect(res.mdnsServicesByDeviceID[id] == ["_airplay._tcp"])
    }

    @Test func localAIProbeCoversFallbacksDegradedAndUnreachableBranches() async throws {
        // 401 on /v1/models with failing /health -> degraded + authRequired
        let authFailClient = FakeHTTPClient { req in
            if req.url?.path == "/v1/models" { return HTTPResponse(statusCode: 401, body: Data()) }
            return HTTPResponse(statusCode: 500, body: Data())
        }
        let s1 = await LocalAIProbe(http: authFailClient).probe(
            endpoint: LocalAIEndpoint(id: "a1", name: "TF", baseURL: URL(string: "http://tf.example:8889")!, kind: .tensorFold)
        )
        #expect(s1.health == .degraded)
        #expect(s1.authRequired == true)

        // 200 empty /v1/models -> falls back to /health models array
        let emptyListClient = FakeHTTPClient { req in
            if req.url?.path == "/v1/models" { return HTTPResponse(statusCode: 200, body: Data(#"{"data":[]}"#.utf8)) }
            return HTTPResponse(statusCode: 200, body: Data(#"{"status":"ok","models":["m1"," ","m2"]}"#.utf8))
        }
        let s2 = await LocalAIProbe(http: emptyListClient).probe(
            endpoint: LocalAIEndpoint(id: "a2", name: "MLX", baseURL: URL(string: "http://mlx.example:5801")!, kind: .openAICompatibleMLX)
        )
        #expect(s2.health == .healthy)
        #expect(s2.loadedModels.map(\.id) == ["m1", "m2"])

        // 500 on /v1/models and /health -> degraded
        let downClient = FakeHTTPClient { _ in HTTPResponse(statusCode: 500, body: Data()) }
        let s3 = await LocalAIProbe(http: downClient).probe(
            endpoint: LocalAIEndpoint(id: "a3", name: "MLX", baseURL: URL(string: "http://mlx.example:5801")!, kind: .openAICompatibleMLX)
        )
        #expect(s3.health == .degraded)

        // healthJSON degraded & ok:false & unreachable
        let s4 = await LocalAIProbe(http: downClient).probe(
            endpoint: LocalAIEndpoint(id: "a4", name: "Dec", baseURL: URL(string: "http://dec.example:5812")!, kind: .healthJSON)
        )
        #expect(s4.health == .degraded)

        let notOkClient = FakeHTTPClient { _ in HTTPResponse(statusCode: 200, body: Data(#"{"ok":false}"#.utf8)) }
        let s5 = await LocalAIProbe(http: notOkClient).probe(
            endpoint: LocalAIEndpoint(id: "a5", name: "Dec", baseURL: URL(string: "http://dec.example:5812")!, kind: .healthJSON)
        )
        #expect(s5.health == .degraded)

        let throwClient = FakeHTTPClient { _ in throw URLError(.timedOut) }
        let s6 = await LocalAIProbe(http: throwClient).probe(
            endpoint: LocalAIEndpoint(id: "a6", name: "Dec", baseURL: URL(string: "http://dec.example:5812")!, kind: .healthJSON)
        )
        #expect(s6.health == .unreachable)

        // vLLM 401 on /v1/models -> healthy + authRequired
        let vllmAuth = FakeHTTPClient { req in
            if req.url?.path == "/health" { return HTTPResponse(statusCode: 200, body: Data("ok".utf8)) }
            return HTTPResponse(statusCode: 401, body: Data())
        }
        let s7 = await LocalAIProbe(http: vllmAuth).probe(
            endpoint: LocalAIEndpoint(id: "a7", name: "vLLM", baseURL: URL(string: "http://vllm.example:8888")!, kind: .vLLM)
        )
        #expect(s7.health == .healthy)
        #expect(s7.authRequired == true)

        // LocalAIEndpoint Codable round-trip
        let ep = LocalAIEndpoint(id: "ep-rt", name: "TF", baseURL: URL(string: "http://tf.example:8889")!, kind: .tensorFold, hostDeviceID: "ts-1")
        let decoded = try JSONDecoder().decode(LocalAIEndpoint.self, from: JSONEncoder().encode(ep))
        #expect(decoded == ep)
    }
}
