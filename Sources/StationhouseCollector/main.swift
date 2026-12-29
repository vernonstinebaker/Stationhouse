import Foundation
import StationhouseKit

#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

/// Minimal read-only loopback HTTP server for `stationhouse-collector`.
/// Defaults to `127.0.0.1:7840`. Serves GET `/health`, `/snapshot`, and `/history` only.
@main
struct StationhouseCollectorMain {
    static func main() {
        let env = ProcessInfo.processInfo.environment
        let siteID = env["STATIONHOUSE_SITE_ID"] ?? "site-primary"
        let port = UInt16(env["STATIONHOUSE_PORT"] ?? "7840") ?? 7840
        let api = CollectorAPI(
            snapshotProvider: {
                SiteSnapshot(siteID: siteID, capturedAt: Date(), devices: [])
            },
            historyProvider: { [] }
        )

        #if canImport(Darwin)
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

        fputs("stationhouse-collector listening (read-only GET) on 127.0.0.1:\(port) for site=\(siteID)\n", stderr)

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
        _ = api
        fputs("stationhouse-collector: unsupported platform\n", stderr)
        #endif
    }
}
