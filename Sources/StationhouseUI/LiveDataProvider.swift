import Foundation
import StationhouseKit

#if os(macOS)
/// Reads live `tailscale status --json` using the installed Tailscale CLI.
/// Never modifies Tailscale state or sends network writes.
public struct LocalTailscaleCLIProvider: TailscaleStatusProviding, Sendable {
    public let timeoutSeconds: TimeInterval

    public init(timeoutSeconds: TimeInterval = 5.0) {
        self.timeoutSeconds = max(0.5, timeoutSeconds)
    }

    public func fetchStatusJSON() async throws -> Data {
        let candidates = [
            "/Applications/Tailscale.app/Contents/MacOS/tailscale",
            "/Applications/Tailscale.app/Contents/MacOS/Tailscale",
            "/opt/homebrew/bin/tailscale",
            "/usr/local/bin/tailscale",
            "/usr/bin/tailscale"
        ]
        guard let binary = candidates.first(where: { FileManager.default.isExecutableFile(atPath: $0) }) else {
            throw TailscaleError.binaryUnavailable
        }

        let timeout = timeoutSeconds
        return try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: binary)
                process.arguments = ["status", "--json"]
                let stdout = Pipe()
                process.standardOutput = stdout
                process.standardError = FileHandle.nullDevice

                final class OnceFlag: @unchecked Sendable {
                    let lock = NSLock()
                    var fired = false
                    func claim() -> Bool {
                        lock.withLock {
                            if fired { return false }
                            fired = true
                            return true
                        }
                    }
                }
                let once = OnceFlag()
                let timer = DispatchSource.makeTimerSource(queue: DispatchQueue.global(qos: .utility))
                timer.schedule(deadline: .now() + timeout)
                timer.setEventHandler {
                    if process.isRunning { process.terminate() }
                    if once.claim() {
                        continuation.resume(throwing: TailscaleError.commandFailed(-1))
                    }
                }
                timer.resume()

                do {
                    try process.run()
                    let data = stdout.fileHandleForReading.readDataToEndOfFile()
                    process.waitUntilExit()
                    timer.cancel()
                    if once.claim() {
                        guard process.terminationStatus == 0 else {
                            continuation.resume(throwing: TailscaleError.commandFailed(process.terminationStatus))
                            return
                        }
                        continuation.resume(returning: data)
                    }
                } catch {
                    timer.cancel()
                    if once.claim() {
                        continuation.resume(throwing: TailscaleError.binaryUnavailable)
                    }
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
    public var localHostAddresses: LocalHostAddresses
    public var capturedAt: Date
    public var lanCapturedAt: Date?
    public var didRunLANDiscovery: Bool

    public init(
        tailscaleState: TailscalePollState? = nil,
        aiStatuses: [LocalAIStatus] = [],
        telemetryByDeviceID: [String: StatV2Snapshot] = [:],
        arpEntries: [ARPEntry] = [],
        bonjourRecords: [MDNSServiceRecord] = [],
        miioDevices: [MiIODeviceRecord] = [],
        latencyMSByDeviceID: [String: Double] = [:],
        localHostAddresses: LocalHostAddresses = LocalHostAddresses(),
        capturedAt: Date = Date(),
        lanCapturedAt: Date? = nil,
        didRunLANDiscovery: Bool = true
    ) {
        self.tailscaleState = tailscaleState
        self.aiStatuses = aiStatuses
        self.telemetryByDeviceID = telemetryByDeviceID
        self.arpEntries = arpEntries
        self.bonjourRecords = bonjourRecords
        self.miioDevices = miioDevices
        self.latencyMSByDeviceID = latencyMSByDeviceID
        self.localHostAddresses = localHostAddresses
        self.capturedAt = capturedAt
        self.lanCapturedAt = lanCapturedAt
        self.didRunLANDiscovery = didRunLANDiscovery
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
    private var peerProbeBackoff: [String: (failures: Int, nextAllowed: Date)] = [:]
    private var lastLANDiscoveryAt: Date? = nil
    private var lastARPEntries: [ARPEntry] = []
    private var lastBonjourRecords: [MDNSServiceRecord] = []
    private var lastMiIODevices: [MiIODeviceRecord] = []
    private var lastLatenciesByDeviceID: [String: Double] = [:]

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
                id: "local-tensorfold-8889",
                name: "TensorFold (Local :8889)",
                baseURL: URL(string: "http://127.0.0.1:8889")!,
                kind: .tensorFold
            ),
            LocalAIEndpoint(
                id: "local-tensorfold-8888",
                name: "TensorFold / vLLM (Local :8888)",
                baseURL: URL(string: "http://127.0.0.1:8888")!,
                kind: .tensorFold
            ),
            LocalAIEndpoint(
                id: "local-decision-5812",
                name: "Decision Model (Local :5812)",
                baseURL: URL(string: "http://127.0.0.1:5812")!,
                kind: .healthJSON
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

    private static let peerAIProbeSpecs: [(port: UInt16, suffix: String, label: String, kind: LocalAIBackendKind)] = [
        (5801, "mlx", "LLMServerPlus", .openAICompatibleMLX),
        (8888, "tf-8888", "TensorFold / vLLM", .tensorFold),
        (8889, "tf-8889", "TensorFold", .tensorFold),
        (5812, "decision", "Decision Model", .healthJSON),
        (11434, "ollama", "Ollama", .ollama),
        (8080, "llamacpp", "llama.cpp", .llamaCpp)
    ]

    public func probe(
        aiEndpoints: [LocalAIEndpoint] = LiveDataProvider.defaultLocalAIEndpoints,
        telemetryURLs: [String: URL] = [:],
        forceLANDiscovery: Bool = true,
        lanDiscoveryInterval: TimeInterval = 60,
        at now: Date = Date()
    ) async -> LiveProbeResult {
        let runLAN = PollingPolicy.shouldRunLANDiscovery(
            lastRun: lastLANDiscoveryAt,
            now: now,
            interval: lanDiscoveryInterval,
            force: forceLANDiscovery
        )

        async let tsTask: TailscalePollState? = {
            if let tailscaleService { return await tailscaleService.poll(at: now) }
            return nil
        }()
        async let bonjourTask: [MDNSServiceRecord] = runLAN
            ? DeepLANProbe.browseBonjour(timeoutSeconds: 1.4)
            : lastBonjourRecords
        async let miioTask: [MiIODeviceRecord] = runLAN
            ? DeepLANProbe.discoverMiIODevices(timeoutSeconds: 0.8)
            : lastMiIODevices
        var arpEntries = runLAN ? DeepLANProbe.readARPTable() : lastARPEntries

        let tsState = await tsTask

        // Build local + dynamic Tailscale peer AI endpoints (read-only metadata GET only)
        var taggedLocalEndpoints = aiEndpoints
        var selfDeviceID: String? = nil
        var candidatePeerEndpoints: [LocalAIEndpoint] = []
        var telemetryTargets = telemetryURLs

        if case .available(let status) = tsState {
            selfDeviceID = "ts-\(status.selfPeer.id)"
            for idx in taggedLocalEndpoints.indices where taggedLocalEndpoints[idx].hostDeviceID == nil {
                taggedLocalEndpoints[idx].hostDeviceID = selfDeviceID
            }
            if telemetryTargets[selfDeviceID!] == nil,
               let selfURL = URL(string: "http://127.0.0.1:5280/stat?v=2") {
                telemetryTargets[selfDeviceID!] = selfURL
            }

            for peer in status.peers where peer.isOnline {
                let os = peer.os.lowercased()
                guard os.contains("mac") || os.contains("linux") || os.contains("darwin") else { continue }
                guard let ipv4 = peer.tailscaleIPs.first(where: { !$0.contains(":") && !$0.isEmpty }) else { continue }
                let hostID = "ts-\(peer.id)"
                if telemetryTargets[hostID] == nil,
                   let url = URL(string: "http://\(ipv4):5280/stat?v=2") {
                    telemetryTargets[hostID] = url
                }
                for spec in Self.peerAIProbeSpecs {
                    let epID = "peer-\(peer.id)-\(spec.suffix)"
                    if let entry = peerProbeBackoff[epID], now < entry.nextAllowed {
                        continue
                    }
                    guard let url = URL(string: "http://\(ipv4):\(spec.port)") else { continue }
                    candidatePeerEndpoints.append(LocalAIEndpoint(
                        id: epID,
                        name: "\(spec.label) (\(peer.hostName))",
                        baseURL: url,
                        kind: spec.kind,
                        hostDeviceID: hostID
                    ))
                }
            }
        } else {
            for idx in taggedLocalEndpoints.indices where taggedLocalEndpoints[idx].hostDeviceID == nil {
                taggedLocalEndpoints[idx].hostDeviceID = "local-self"
            }
            if telemetryTargets["local-self"] == nil,
               let selfURL = URL(string: "http://127.0.0.1:5280/stat?v=2") {
                telemetryTargets["local-self"] = selfURL
            }
        }

        let fastAIProbe = LocalAIProbe(http: http, timeoutSeconds: 0.9)
        async let localAITask: [LocalAIStatus] = withTaskGroup(of: LocalAIStatus.self) { group in
            for ep in taggedLocalEndpoints {
                group.addTask { await fastAIProbe.probe(endpoint: ep, now: now) }
            }
            var out: [LocalAIStatus] = []
            for await item in group { out.append(item) }
            return out
        }
        async let peerAITask: [LocalAIStatus] = withTaskGroup(of: LocalAIStatus.self) { group in
            for ep in candidatePeerEndpoints {
                group.addTask { await fastAIProbe.probe(endpoint: ep, now: now) }
            }
            var out: [LocalAIStatus] = []
            for await item in group {
                if item.health != .unreachable { out.append(item) }
            }
            return out
        }
        async let telemetryTask: [String: StatV2Snapshot] = {
            let parser = StatV2Parser()
            let fetcher = http
            return await withTaskGroup(of: (String, StatV2Snapshot?).self) { group in
                for (deviceID, url) in telemetryTargets {
                    group.addTask {
                        var request = URLRequest(url: url, timeoutInterval: 0.8)
                        request.httpMethod = "GET"
                        if let response = try? await fetcher.fetch(request),
                           response.statusCode == 200,
                           let line = String(data: response.body, encoding: .utf8),
                           let parsed = try? parser.parse(line, sampledAt: now) {
                            return (deviceID, parsed)
                        }
                        return (deviceID, nil)
                    }
                }
                var out: [String: StatV2Snapshot] = [:]
                for await (id, snap) in group {
                    if let snap { out[id] = snap }
                }
                return out
            }
        }()

        let localAIResults = await localAITask
        let peerAIResults = await peerAITask
        let telemetry = await telemetryTask
        let bonjourRecords = await bonjourTask
        let miioDevices = await miioTask

        // Update backoff for unreachable remote peer AI ports (exponential cap 5 min)
        let probedPeerIDs = Set(candidatePeerEndpoints.map(\.id))
        let responsivePeerIDs = Set(peerAIResults.map(\.endpointID))
        for epID in probedPeerIDs {
            if responsivePeerIDs.contains(epID) {
                peerProbeBackoff[epID] = nil
            } else {
                let prevFailures = peerProbeBackoff[epID]?.failures ?? 0
                let nextFailures = prevFailures + 1
                let delay = min(300.0, 20.0 * pow(2.0, Double(min(nextFailures - 1, 5))))
                peerProbeBackoff[epID] = (nextFailures, now.addingTimeInterval(delay))
            }
        }

        // Retain all configured local AI endpoints (even when unreachable) + reachable peer AI endpoints
        let aiStatuses = (localAIResults + peerAIResults)
            .sorted {
                let rank0 = $0.health == .healthy ? 0 : ($0.health == .degraded ? 1 : 2)
                let rank1 = $1.health == .healthy ? 0 : ($1.health == .degraded ? 1 : 2)
                return (rank0, $0.name) < (rank1, $1.name)
            }

        let latencies: [String: Double]
        let lanTimestamp: Date?
        if runLAN {
            // Concurrent bounded reverse DNS on up to 16 ARP entries
            let dnsSlice = Array(arpEntries.prefix(16).enumerated())
            let resolvedDNS: [Int: String] = await withTaskGroup(of: (Int, String?).self) { group in
                for (idx, entry) in dnsSlice {
                    group.addTask { (idx, DeepLANProbe.reverseDNS(ip: entry.ipAddress)) }
                }
                var out: [Int: String] = [:]
                for await (idx, name) in group {
                    if let name { out[idx] = name }
                }
                return out
            }
            for (idx, name) in resolvedDNS {
                arpEntries[idx].hostname = name
            }

            // Concurrent bounded TCP RTT probe on up to 10 discovered LAN hosts
            let rttSlice = Array(arpEntries.prefix(10))
            latencies = await withTaskGroup(of: (String, Double?).self) { group in
                for entry in rttSlice {
                    group.addTask {
                        if let rtt = await DeepLANProbe.measureTCPLatencyMS(host: entry.ipAddress, port: 80, timeoutSeconds: 0.25) {
                            return ("arp-\(entry.macAddress)", rtt)
                        } else if let rtt = await DeepLANProbe.measureTCPLatencyMS(host: entry.ipAddress, port: 443, timeoutSeconds: 0.25) {
                            return ("arp-\(entry.macAddress)", rtt)
                        } else if let rtt = await DeepLANProbe.measureTCPLatencyMS(host: entry.ipAddress, port: 22, timeoutSeconds: 0.25) {
                            return ("arp-\(entry.macAddress)", rtt)
                        }
                        return ("arp-\(entry.macAddress)", nil)
                    }
                }
                var out: [String: Double] = [:]
                for await (id, rtt) in group {
                    if let rtt { out[id] = rtt }
                }
                return out
            }
            lastLANDiscoveryAt = now
            lastARPEntries = arpEntries
            lastBonjourRecords = bonjourRecords
            lastMiIODevices = miioDevices
            lastLatenciesByDeviceID = latencies
            lanTimestamp = now
        } else {
            latencies = lastLatenciesByDeviceID
            lanTimestamp = lastLANDiscoveryAt
        }

        return LiveProbeResult(
            tailscaleState: tsState,
            aiStatuses: aiStatuses,
            telemetryByDeviceID: telemetry,
            arpEntries: arpEntries,
            bonjourRecords: bonjourRecords,
            miioDevices: miioDevices,
            latencyMSByDeviceID: latencies,
            localHostAddresses: DeepLANProbe.readLocalInterfaceAddresses(),
            capturedAt: now,
            lanCapturedAt: lanTimestamp,
            didRunLANDiscovery: runLAN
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
