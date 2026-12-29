import Foundation

/// Read-only GET-only HTTP request router for `stationhouse-collector`.
public struct CollectorAPI: Sendable {
    public let snapshotProvider: @Sendable () -> SiteSnapshot
    public let historyProvider: @Sendable () -> [TrafficSample]

    public init(
        snapshotProvider: @escaping @Sendable () -> SiteSnapshot,
        historyProvider: @escaping @Sendable () -> [TrafficSample] = { [] }
    ) {
        self.snapshotProvider = snapshotProvider
        self.historyProvider = historyProvider
    }

    public func handle(method: String, path: String) -> HTTPResponse {
        guard method.uppercased() == "GET" else {
            return HTTPResponse(statusCode: 405, body: Data(#"{"error":"read-only collector: GET only"}"#.utf8))
        }

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]

        let route = path.split(separator: "?", maxSplits: 1).first.map(String.init) ?? path
        switch route {
        case "/health":
            return HTTPResponse(statusCode: 200, body: Data(#"{"status":"ok"}"#.utf8))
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
}
