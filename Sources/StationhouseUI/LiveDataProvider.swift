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

/// Snapshot produced by one deep, read-only live probe cycle.
public struct LiveProbeResult: Sendable {
    public var tailscaleState: TailscalePollState?
    public var aiStatuses: [LocalAIStatus]
    public var telemetryByDeviceID: [String: StatV2Snapshot]
    public var arpEntries: [ARPEntry]
    public var bonjourRecords: [MDNSServiceRecord]
    public var miioDevices: [MiIODeviceRecord]
    public var latencyMSByDeviceID: [String: Double]
    public var capturedAt: Date

    public init(
        tailscaleState: TailscalePollState? = nil,
        aiStatuses: [LocalAIStatus] = [],
        telemetryByDeviceID: [String: StatV2Snapshot] = [:],
        arpEntries: [ARPEntry] = [],
        bonjourRecords: [MDNSServiceRecord] = [],
        miioDevices: [MiIODeviceRecord] = [],
        latencyMSByDeviceID: [String: Double] = [:],
        capturedAt: Date = Date()
    ) {
        self.tailscaleState = tailscaleState
        self.aiStatuses = aiStatuses
        self.telemetryByDeviceID = telemetryByDeviceID
        self.arpEntries = arpEntries
        self.bonjourRecords = bonjourRecords
        self.miioDevices = miioDevices
        self.latencyMSByDeviceID = latencyMSByDeviceID
        self.capturedAt = capturedAt
    }
}

/// Deep multi-source read-only prober combining:
/// - `tailscale status --json` (read-only CLI, macOS)
/// - Kernel ARP neighbor table via `sysctl(NET_RT_DUMP)` (reused from `ARPListing`)
/// - Bonjour / mDNS browsing via `NWBrowser` (reused from `BonjourScanner`)
/// - Non-privileged TCP RTT latency (`ms`)
/// - Local AI metadata endpoints (`GET /v1/models`, `/api/tags`, `/api/ps`, `/props`, `/health`)
/// - Optional existing `GET /stat?v=2` telemetry endpoints
///
/// Zero new node-agents installed on devices.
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
        async let tsTask: TailscalePollState? = {
            if let tailscaleService { return await tailscaleService.poll(at: now) }
            return nil
        }()
        async let aiTask = aiProbe.probeAll(aiEndpoints, now: now)
        async let bonjourTask = DeepLANProbe.browseBonjour(timeoutSeconds: 1.4)
        async let miioTask = DeepLANProbe.discoverMiIODevices(timeoutSeconds: 0.8)
        var arpEntries = DeepLANProbe.readARPTable()

        let tsState = await tsTask
        let probedAI = await aiTask
        let bonjourRecords = await bonjourTask
        let miioDevices = await miioTask
        let aiStatuses = probedAI.filter { $0.health != .unreachable || $0.endpointID == "local-mlx" }

        // Best-effort reverse DNS on up to 16 ARP entries for cross-protocol dedup
        for i in arpEntries.indices.prefix(16) {
            if let resolved = DeepLANProbe.reverseDNS(ip: arpEntries[i].ipAddress) {
                arpEntries[i].hostname = resolved
            }
        }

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

        // Measure fast non-privileged TCP RTT for up to 12 discovered LAN hosts (port 80/443/22)
        var latencies: [String: Double] = [:]
        for entry in arpEntries.prefix(10) {
            if let rtt = await DeepLANProbe.measureTCPLatencyMS(host: entry.ipAddress, port: 80, timeoutSeconds: 0.25) {
                latencies["arp-\(entry.macAddress)"] = rtt
            } else if let rtt = await DeepLANProbe.measureTCPLatencyMS(host: entry.ipAddress, port: 443, timeoutSeconds: 0.25) {
                latencies["arp-\(entry.macAddress)"] = rtt
            } else if let rtt = await DeepLANProbe.measureTCPLatencyMS(host: entry.ipAddress, port: 22, timeoutSeconds: 0.25) {
                latencies["arp-\(entry.macAddress)"] = rtt
            }
        }

        return LiveProbeResult(
            tailscaleState: tsState,
            aiStatuses: aiStatuses,
            telemetryByDeviceID: telemetry,
            arpEntries: arpEntries,
            bonjourRecords: bonjourRecords,
            miioDevices: miioDevices,
            latencyMSByDeviceID: latencies,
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
