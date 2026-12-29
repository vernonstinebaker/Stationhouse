import Foundation

/// Read-only GET-only HTTP request router for `stationhouse-collector`.
public struct CollectorAPI: Sendable {
    public let snapshotProvider: @Sendable () -> SiteSnapshot
    public let historyProvider: @Sendable () -> [TrafficSample]
    public let bearerToken: String?

    public init(
        snapshotProvider: @escaping @Sendable () -> SiteSnapshot,
        historyProvider: @escaping @Sendable () -> [TrafficSample] = { [] },
        bearerToken: String? = nil
    ) {
        self.snapshotProvider = snapshotProvider
        self.historyProvider = historyProvider
        let trimmed = bearerToken?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.bearerToken = (trimmed?.isEmpty == false) ? trimmed : nil
    }

    public func handle(method: String, path: String, authorizationHeader: String? = nil) -> HTTPResponse {
        guard method.uppercased() == "GET" else {
            return HTTPResponse(statusCode: 405, body: Data(#"{"error":"read-only collector: GET only"}"#.utf8))
        }

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]

        let route = path.split(separator: "?", maxSplits: 1).first.map(String.init) ?? path
        if route == "/health" {
            return HTTPResponse(statusCode: 200, body: Data(#"{"status":"ok"}"#.utf8))
        }

        if let expected = bearerToken {
            let supplied = authorizationHeader?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard constantTimeEquals(supplied, "Bearer \(expected)") else {
                return HTTPResponse(statusCode: 401, body: Data(#"{"error":"unauthorized"}"#.utf8))
            }
        }

        switch route {
        case "/snapshot":
            let data = (try? encoder.encode(snapshotProvider())) ?? Data(#"{}"#.utf8)
            return HTTPResponse(statusCode: 200, body: data)
        case "/history":
            let data = (try? encoder.encode(historyProvider())) ?? Data(#"[]"#.utf8)
            return HTTPResponse(statusCode: 200, body: data)
        default:
            return HTTPResponse(statusCode: 404, body: Data(#"{"error":"not found"}"#.utf8))
        }
    }

    private func constantTimeEquals(_ lhs: String, _ rhs: String) -> Bool {
        let a = Array(lhs.utf8)
        let b = Array(rhs.utf8)
        guard a.count == b.count else { return false }
        var diff: UInt8 = 0
        for i in 0..<a.count { diff |= a[i] ^ b[i] }
        return diff == 0
    }
}
