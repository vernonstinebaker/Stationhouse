import Foundation
import StationhouseKit

#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

/// Thread-safe holder for the latest live read-only `SiteSnapshot` and rolling
/// traffic history served by `stationhouse-collector`.
private final class SnapshotBox: @unchecked Sendable {
    private let lock = NSLock()
    private var snapshot: SiteSnapshot
    private var history: [TrafficSample] = []
    private var sampler = TrafficSampler(capacity: 540)

    init(siteID: String) {
        self.snapshot = SiteSnapshot(siteID: siteID, capturedAt: Date(), devices: [])
    }

    func recordPoll(siteID: String, peers: [TailscalePeer], devices: [DeviceNode], at now: Date) {
        lock.withLock {
            var rxTotal = 0.0
            var txTotal = 0.0
            var hasRate = false
            for peer in peers {
                if let sample = sampler.record(peerID: peer.id, rxBytes: peer.rxBytes, txBytes: peer.txBytes, at: now) {
                    rxTotal += sample.rxBytesPerSecond
                    txTotal += sample.txBytesPerSecond
                    hasRate = true
                }
            }
            if hasRate {
                history.append(TrafficSample(timestamp: now, rxBytesPerSecond: rxTotal, txBytesPerSecond: txTotal))
                if history.count > 540 {
                    history.removeFirst(history.count - 540)
                }
            }
            snapshot = SiteSnapshot(siteID: siteID, capturedAt: now, devices: devices)
        }
    }

    func currentSnapshot() -> SiteSnapshot {
        lock.withLock { snapshot }
    }

    func currentHistory() -> [TrafficSample] {
        lock.withLock { history }
    }
}

/// Runs one read-only `tailscale status --json` poll and updates `box`.
private func pollOnce(siteID: String, box: SnapshotBox) {
    let candidates = [
        "/Applications/Tailscale.app/Contents/MacOS/tailscale",
        "/Applications/Tailscale.app/Contents/MacOS/Tailscale",
        "/opt/homebrew/bin/tailscale",
        "/usr/local/bin/tailscale"
    ]
    guard let binary = candidates.first(where: { FileManager.default.isExecutableFile(atPath: $0) }) else {
        return
    }

    let process = Process()
    process.executableURL = URL(fileURLWithPath: binary)
    process.arguments = ["status", "--json"]
    let stdout = Pipe()
    process.standardOutput = stdout
    process.standardError = FileHandle.nullDevice

    do {
        try process.run()
        let data = stdout.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0,
              let status = try? TailscaleStatus.decode(from: data) else {
            return
        }

        let now = Date()
        let peers = [status.selfPeer] + status.peers
        let observations: [DiscoveryObservation] = peers.map { peer in
            let isSelf = (peer.id == status.selfPeer.id)
            let os = peer.os.lowercased()
            let lowerName = peer.hostName.lowercased()
            let kind: DeviceKind = {
                if os == "ios" { return .phone }
                if os == "ipados" { return .tablet }
                if os.contains("tvos") { return .appleTV }
                if lowerName.contains("spark") || lowerName.contains("gpu") { return .server }
                if lowerName.contains("pi") || lowerName.contains("orangepi") || lowerName.contains("radxa") { return .singleBoardComputer }
                if lowerName.contains("nas") || lowerName.contains("terra") || lowerName.contains("synology") { return .nas }
                if peer.isExitNode { return .server }
                return .computer
            }()
            var ips = peer.tailscaleIPs
            if let cur = peer.currentAddress, !cur.isEmpty { ips.append(cur) }
            return DiscoveryObservation(
                stableID: "ts-\(peer.id)",
                siteID: siteID,
                name: peer.hostName,
                hostnames: [peer.hostName, peer.dnsName].filter { !$0.isEmpty },
                ipAddresses: ips,
                hardware: peer.os.isEmpty ? nil : peer.os,
                operatingSystem: peer.os.isEmpty ? nil : peer.os,
                kind: kind,
                reachability: peer.isOnline ? .online : .offline,
                lastSeen: peer.isOnline ? now : nil,
                isTrackWhenOffline: true,
                capabilities: [.tailscalePeer],
                source: "tailscale",
                isSelfHost: isSelf
            )
        }

        let devices = DeviceDeduplicator.merge(observations: observations)
        box.recordPoll(siteID: siteID, peers: peers, devices: devices, at: now)
    } catch {
        return
    }
}

/// Read-only loopback HTTP server for `stationhouse-collector`.
/// Defaults to `127.0.0.1:7840`. Serves GET `/health`, `/snapshot`, and `/history` only.
@main
struct StationhouseCollectorMain {
    static func main() {
        let env = ProcessInfo.processInfo.environment
        let siteID = env["STATIONHOUSE_SITE_ID"] ?? "site-primary"
        let port = UInt16(env["STATIONHOUSE_PORT"] ?? "7840") ?? 7840
        let pollInterval = max(5, Int(env["STATIONHOUSE_POLL_INTERVAL"] ?? "15") ?? 15)

        let box = SnapshotBox(siteID: siteID)

        let api = CollectorAPI(
            snapshotProvider: { box.currentSnapshot() },
            historyProvider: { box.currentHistory() }
        )

        #if canImport(Darwin)
        // Perform an immediate background read-only poll, then every pollInterval seconds
        let pollQueue = DispatchQueue(label: "stationhouse.collector.poll", qos: .utility)
        pollQueue.async {
            while true {
                pollOnce(siteID: siteID, box: box)
                sleep(UInt32(pollInterval))
            }
        }

        let serverFD = socket(AF_INET, SOCK_STREAM, 0)
        guard serverFD >= 0 else {
            fputs("stationhouse-collector: failed to create socket\n", stderr)
            exit(1)
        }
        var reuse: Int32 = 1
        setsockopt(serverFD, SOL_SOCKET, SO_REUSEADDR, &reuse, socklen_t(MemoryLayout<Int32>.size))

        var addr = sockaddr_in()
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = port.bigEndian
        addr.sin_addr = in_addr(s_addr: inet_addr("127.0.0.1"))

        let bindResult = withUnsafePointer(to: &addr) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(serverFD, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        guard bindResult == 0, listen(serverFD, 16) == 0 else {
            fputs("stationhouse-collector: failed to bind/listen on 127.0.0.1:\(port)\n", stderr)
            close(serverFD)
            exit(1)
        }

        fputs("stationhouse-collector listening (read-only GET) on 127.0.0.1:\(port) for site=\(siteID) poll=\(pollInterval)s\n", stderr)

        while true {
            var clientAddr = sockaddr()
            var clientLen = socklen_t(MemoryLayout<sockaddr>.size)
            let clientFD = accept(serverFD, &clientAddr, &clientLen)
            guard clientFD >= 0 else { continue }

            // Red-team hardening: bound client socket I/O to 2s so slowloris cannot stall accept loop
            var timeout = timeval(tv_sec: 2, tv_usec: 0)
            setsockopt(clientFD, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
            setsockopt(clientFD, SOL_SOCKET, SO_SNDTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))

            var buffer = [UInt8](repeating: 0, count: 4096)
            let bytesRead = read(clientFD, &buffer, buffer.count)
            if bytesRead > 0 {
                let requestText = String(decoding: buffer.prefix(bytesRead), as: UTF8.self)
                let firstLine = requestText.split(whereSeparator: { $0 == "\r" || $0 == "\n" }).first ?? ""
                let parts = firstLine.split(separator: " ")
                let method = parts.count >= 1 ? String(parts[0]) : "GET"
                let path = parts.count >= 2 ? String(parts[1]) : "/"

                let response = api.handle(method: method, path: path)
                let statusText = response.statusCode == 200 ? "OK" : (response.statusCode == 405 ? "Method Not Allowed" : "Not Found")
                var header = "HTTP/1.1 \(response.statusCode) \(statusText)\r\n"
                header += "Content-Type: application/json\r\n"
                header += "Content-Length: \(response.body.count)\r\n"
                header += "Connection: close\r\n\r\n"
                var payload = Data(header.utf8)
                payload.append(response.body)
                payload.withUnsafeBytes { raw in
                    if let base = raw.baseAddress {
                        _ = write(clientFD, base, payload.count)
                    }
                }
            }
            close(clientFD)
        }
        #else
        _ = (api, box, pollInterval)
        fputs("stationhouse-collector: unsupported platform\n", stderr)
        #endif
    }
}
