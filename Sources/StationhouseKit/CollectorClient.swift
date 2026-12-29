import Foundation

/// Read-only HTTP client for polling per-site `stationhouse-collector` instances.
public struct CollectorClient: Sendable {
    public let http: any HTTPFetching
    public let timeoutSeconds: TimeInterval

    public init(http: any HTTPFetching, timeoutSeconds: TimeInterval = 3.0) {
        self.http = http
        self.timeoutSeconds = max(0.5, timeoutSeconds)
    }

    public func fetchSnapshot(from baseURL: URL, bearerToken: String? = nil) async throws -> SiteSnapshot {
        let url = baseURL.appendingPathComponent("snapshot")
        var request = URLRequest(url: url, timeoutInterval: timeoutSeconds)
        request.httpMethod = "GET"
        if let token = bearerToken?.trimmingCharacters(in: .whitespacesAndNewlines), !token.isEmpty {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        let response = try await http.fetch(request)
        guard response.statusCode == 200 else {
            throw URLError(.badServerResponse)
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(SiteSnapshot.self, from: response.body)
    }
}
