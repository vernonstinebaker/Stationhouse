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

/// Writes all bytes of `data` to `fd`, retrying short writes and `EINTR`,
/// avoiding `SIGPIPE` termination.
private func writeAll(fd: Int32, data: Data) {
    data.withUnsafeBytes { raw in
        guard let base = raw.baseAddress else { return }
        var sent = 0
        while sent < data.count {
            let ptr = base.advanced(by: sent)
            let remaining = data.count - sent
            #if canImport(Glibc)
            let n = send(fd, ptr, remaining, Int32(MSG_NOSIGNAL))
            #else
            let n = write(fd, ptr, remaining)
            #endif
            if n > 0 {
                sent += n
            } else if n < 0 && errno == EINTR {
                continue
            } else {
                break
            }
        }
    }
}

/// Extracts the `Authorization` header value from raw HTTP request text.
private func parseAuthorizationHeader(from requestText: String) -> String? {
    for line in requestText.split(whereSeparator: { $0 == "\r" || $0 == "\n" }).dropFirst() {
        let lower = line.lowercased()
        if lower.hasPrefix("authorization:") {
            let idx = line.index(line.startIndex, offsetBy: 14)
            return line[idx...].trimmingCharacters(in: .whitespaces)
        }
    }
    return nil
}

/// Runs one read-only `tailscale status --json` poll with a hard deadline and updates `box`.
private func pollOnce(siteID: String, box: SnapshotBox) {
    let candidates = [
        "/Applications/Tailscale.app/Contents/MacOS/tailscale",
        "/Applications/Tailscale.app/Contents/MacOS/Tailscale",
        "/opt/homebrew/bin/tailscale",
        "/usr/local/bin/tailscale",
        "/usr/bin/tailscale"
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

    let timer = DispatchSource.makeTimerSource(queue: DispatchQueue.global(qos: .utility))
    timer.schedule(deadline: .now() + 5.0)
    timer.setEventHandler {
        if process.isRunning { process.terminate() }
    }
    timer.resume()

    do {
        try process.run()
        let data = stdout.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        timer.cancel()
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
        timer.cancel()
    }
}

private func handleClient(clientFD: Int32, api: CollectorAPI) {
    defer { close(clientFD) }
    #if canImport(Darwin)
    var noSigPipe: Int32 = 1
    setsockopt(clientFD, SOL_SOCKET, SO_NOSIGPIPE, &noSigPipe, socklen_t(MemoryLayout<Int32>.size))
    #endif

    var timeout = timeval(tv_sec: 2, tv_usec: 0)
    setsockopt(clientFD, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
    setsockopt(clientFD, SOL_SOCKET, SO_SNDTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))

    var buffer = [UInt8](repeating: 0, count: 4096)
    let bytesRead = read(clientFD, &buffer, buffer.count)
    guard bytesRead > 0 else { return }

    let requestText = String(decoding: buffer.prefix(bytesRead), as: UTF8.self)
    let firstLine = requestText.split(whereSeparator: { $0 == "\r" || $0 == "\n" }).first ?? ""
    let parts = firstLine.split(separator: " ")
    let method = parts.count >= 1 ? String(parts[0]) : "GET"
    let path = parts.count >= 2 ? String(parts[1]) : "/"
    let authHeader = parseAuthorizationHeader(from: requestText)

    let response = api.handle(method: method, path: path, authorizationHeader: authHeader)
    let statusText: String
    switch response.statusCode {
    case 200: statusText = "OK"
    case 401: statusText = "Unauthorized"
    case 405: statusText = "Method Not Allowed"
    default: statusText = "Not Found"
    }
    var header = "HTTP/1.1 \(response.statusCode) \(statusText)\r\n"
    header += "Content-Type: application/json\r\n"
    header += "Content-Length: \(response.body.count)\r\n"
    header += "Connection: close\r\n\r\n"
    var payload = Data(header.utf8)
    payload.append(response.body)
    writeAll(fd: clientFD, data: payload)
}

/// Read-only HTTP server for `stationhouse-collector`.
/// Defaults to `127.0.0.1:7840`, 10s poll interval (540 samples = 90 min).
/// Supports opt-in `STATIONHOUSE_BIND_HOST` and `STATIONHOUSE_BEARER_TOKEN`.
@main
struct StationhouseCollectorMain {
    static func main() {
        let env = ProcessInfo.processInfo.environment
        let siteID = env["STATIONHOUSE_SITE_ID"] ?? "site-primary"
        let port = UInt16(env["STATIONHOUSE_PORT"] ?? "7840") ?? 7840
        let pollInterval = max(5, Int(env["STATIONHOUSE_POLL_INTERVAL"] ?? "10") ?? 10)
        let bindHost = env["STATIONHOUSE_BIND_HOST"] ?? "127.0.0.1"
        let bearerToken = env["STATIONHOUSE_BEARER_TOKEN"]

        if bindHost != "127.0.0.1" && (bearerToken?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true) {
            fputs("stationhouse-collector: WARNING non-loopback bind without STATIONHOUSE_BEARER_TOKEN\n", stderr)
        }

        let box = SnapshotBox(siteID: siteID)
        let api = CollectorAPI(
            snapshotProvider: { box.currentSnapshot() },
            historyProvider: { box.currentHistory() },
            bearerToken: bearerToken
        )

        #if canImport(Darwin) || canImport(Glibc)
        let pollQueue = DispatchQueue(label: "stationhouse.collector.poll", qos: .utility)
        pollQueue.async {
            while true {
                pollOnce(siteID: siteID, box: box)
                sleep(UInt32(pollInterval))
            }
        }

        let serverFD = socket(AF_INET, Int32(SOCK_STREAM), 0)
        guard serverFD >= 0 else {
            fputs("stationhouse-collector: failed to create socket\n", stderr)
            exit(1)
        }
        var reuse: Int32 = 1
        setsockopt(serverFD, SOL_SOCKET, SO_REUSEADDR, &reuse, socklen_t(MemoryLayout<Int32>.size))

        var addr = sockaddr_in()
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = port.bigEndian
        var inAddr = in_addr()
        guard inet_pton(AF_INET, bindHost, &inAddr) == 1 else {
            fputs("stationhouse-collector: invalid STATIONHOUSE_BIND_HOST\n", stderr)
            close(serverFD)
            exit(1)
        }
        addr.sin_addr = inAddr

        let bindResult = withUnsafePointer(to: &addr) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(serverFD, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        guard bindResult == 0, listen(serverFD, 32) == 0 else {
            fputs("stationhouse-collector: failed to bind/listen on \(bindHost):\(port)\n", stderr)
            close(serverFD)
            exit(1)
        }

        fputs("stationhouse-collector listening (read-only GET) on \(bindHost):\(port) for site=\(siteID) poll=\(pollInterval)s\n", stderr)

        // Bounded concurrent client queue so a slow client cannot stall /health
        let clientQueue = DispatchQueue(label: "stationhouse.collector.clients", qos: .utility, attributes: .concurrent)
        let clientSlots = DispatchSemaphore(value: 16)

        while true {
            var clientAddr = sockaddr()
            var clientLen = socklen_t(MemoryLayout<sockaddr>.size)
            let clientFD = accept(serverFD, &clientAddr, &clientLen)
            guard clientFD >= 0 else { continue }
            clientSlots.wait()
            clientQueue.async {
                defer { clientSlots.signal() }
                handleClient(clientFD: clientFD, api: api)
            }
        }
        #else
        _ = (api, box, pollInterval)
        fputs("stationhouse-collector: unsupported platform\n", stderr)
        #endif
    }
}
