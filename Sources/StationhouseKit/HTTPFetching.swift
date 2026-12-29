import Foundation

/// Minimal HTTP response value for injectable networking.
public struct HTTPResponse: Sendable, Equatable {
    public var statusCode: Int
    public var body: Data

    public init(statusCode: Int, body: Data) {
        self.statusCode = statusCode
        self.body = body
    }
}

/// Injectable HTTP transport so probes and collectors can be tested with fakes.
public protocol HTTPFetching: Sendable {
    func fetch(_ request: URLRequest) async throws -> HTTPResponse
}

/// Default URLSession-backed read-only HTTP transport.
public struct URLSessionHTTPFetcher: HTTPFetching {
    public let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    public func fetch(_ request: URLRequest) async throws -> HTTPResponse {
        let (data, response) = try await session.data(for: request)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        return HTTPResponse(statusCode: code, body: data)
    }
}
