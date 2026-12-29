import Foundation
import StationhouseKit

#if os(macOS)
/// Reads live `tailscale status --json` using the installed Tailscale CLI.
/// Never modifies Tailscale state or sends network writes.
public struct LocalTailscaleCLIProvider: TailscaleStatusProviding, Sendable {
    public init() {}

    public func fetchStatusJSON() async throws -> Data {
        let candidates = [
            "/Applications/Tailscale.app/Contents/MacOS/tailscale",
            "/Applications/Tailscale.app/Contents/MacOS/Tailscale",
            "/opt/homebrew/bin/tailscale",
            "/usr/local/bin/tailscale"
        ]
        guard let binary = candidates.first(where: { FileManager.default.isExecutableFile(atPath: $0) }) else {
            throw TailscaleError.binaryUnavailable
        }

        return try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: binary)
                process.arguments = ["status", "--json"]
                let stdout = Pipe()
                let stderr = Pipe()
                process.standardOutput = stdout
                process.standardError = stderr
                do {
                    try process.run()
                    let data = stdout.fileHandleForReading.readDataToEndOfFile()
                    process.waitUntilExit()
                    guard process.terminationStatus == 0 else {
                        continuation.resume(throwing: TailscaleError.commandFailed(process.terminationStatus))
                        return
                    }
                    continuation.resume(returning: data)
                } catch {
                    continuation.resume(throwing: TailscaleError.binaryUnavailable)
                }
            }
        }
    }
}
#endif

/// Snapshot produced by one read-only live probe cycle.
public struct LiveProbeResult: Sendable {
    public var tailscaleState: TailscalePollState?
    public var aiStatuses: [LocalAIStatus]
    public var telemetryByDeviceID: [String: StatV2Snapshot]
    public var capturedAt: Date

    public init(
        tailscaleState: TailscalePollState? = nil,
        aiStatuses: [LocalAIStatus] = [],
        telemetryByDeviceID: [String: StatV2Snapshot] = [:],
        capturedAt: Date = Date()
    ) {
        self.tailscaleState = tailscaleState
        self.aiStatuses = aiStatuses
        self.telemetryByDeviceID = telemetryByDeviceID
        self.capturedAt = capturedAt
    }
}

/// Coordinates live read-only probes across existing system sources:
/// - `tailscale status --json` (read-only CLI, macOS)
/// - Local AI metadata endpoints (`GET /v1/models`, `/api/tags`, `/api/ps`, `/props`, `/health`)
/// - Optional existing `GET /stat?v=2` telemetry endpoints
///
/// Does not require any new node-agent on devices.
public actor LiveDataProvider {
    private let http: any HTTPFetching
    private let tailscaleService: TailscaleService?
    private let aiProbe: LocalAIProbe

    public init(http: any HTTPFetching = URLSessionHTTPFetcher()) {
        self.http = http
        self.aiProbe = LocalAIProbe(http: http, timeoutSeconds: 2.5)
        #if os(macOS)
        self.tailscaleService = TailscaleService(provider: LocalTailscaleCLIProvider(), sampleCapacity: 540)
        #else
        self.tailscaleService = nil
        #endif
    }

    public static var defaultLocalAIEndpoints: [LocalAIEndpoint] {
        [
            LocalAIEndpoint(
                id: "local-mlx",
                name: "LLMServerPlus (Local)",
                baseURL: URL(string: "http://127.0.0.1:5801")!,
                kind: .openAICompatibleMLX
            ),
            LocalAIEndpoint(
                id: "local-ollama",
                name: "Ollama (Local)",
                baseURL: URL(string: "http://127.0.0.1:11434")!,
                kind: .ollama
            ),
            LocalAIEndpoint(
                id: "local-llamacpp",
                name: "llama.cpp (Local)",
                baseURL: URL(string: "http://127.0.0.1:8080")!,
                kind: .llamaCpp
            )
        ]
    }

    public func probe(
        aiEndpoints: [LocalAIEndpoint] = LiveDataProvider.defaultLocalAIEndpoints,
        telemetryURLs: [String: URL] = [:],
        at now: Date = Date()
    ) async -> LiveProbeResult {
        var tsState: TailscalePollState? = nil
        if let tailscaleService {
            tsState = await tailscaleService.poll(at: now)
        }

        let probedAI = await aiProbe.probeAll(aiEndpoints, now: now)
        // Keep healthy/degraded local AI backends; always keep LLMServerPlus visible even if down
        let aiStatuses = probedAI.filter { $0.health != .unreachable || $0.endpointID == "local-mlx" }

        var telemetry: [String: StatV2Snapshot] = [:]
        let parser = StatV2Parser()
        for (deviceID, url) in telemetryURLs {
            var request = URLRequest(url: url, timeoutInterval: 2.5)
            request.httpMethod = "GET"
            if let response = try? await http.fetch(request),
               response.statusCode == 200,
               let line = String(data: response.body, encoding: .utf8),
               let parsed = try? parser.parse(line, sampledAt: now) {
                telemetry[deviceID] = parsed
            }
        }

        return LiveProbeResult(
            tailscaleState: tsState,
            aiStatuses: aiStatuses,
            telemetryByDeviceID: telemetry,
            capturedAt: now
        )
    }

    public func trafficSeries(for peerID: String) async -> [TrafficSample] {
        guard let tailscaleService else { return [] }
        return await tailscaleService.sampler.samples(for: peerID)
    }

    public func aggregateTrafficSeries(for peers: [TailscalePeer]) async -> [TrafficSample] {
        guard let tailscaleService else { return [] }
        var buckets: [Int: (timestamp: Date, rx: Double, tx: Double)] = [:]
        for peer in peers {
            let samples = await tailscaleService.sampler.samples(for: peer.id)
            for sample in samples {
                let bucketKey = Int(sample.timestamp.timeIntervalSince1970 / 10.0)
                var current = buckets[bucketKey] ?? (sample.timestamp, 0, 0)
                current.rx += sample.rxBytesPerSecond
                current.tx += sample.txBytesPerSecond
                buckets[bucketKey] = current
            }
        }
        return buckets.keys.sorted().compactMap { key in
            guard let b = buckets[key] else { return nil }
            return TrafficSample(timestamp: b.timestamp, rxBytesPerSecond: b.rx, txBytesPerSecond: b.tx)
        }
    }
}
