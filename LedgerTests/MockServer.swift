import Foundation
import os
@testable import Ledger

/// A fake backend for one test. Each instance has its own handler, so tests can run in parallel.
final class MockServer: Sendable {
    struct Request: Sendable {
        let method: String
        let path: String
        let query: String?
        let headers: [String: String]
        let body: Data

        var bearerToken: String? {
            headers["Authorization"]?.replacingOccurrences(of: "Bearer ", with: "")
        }

        func json(_ field: String) -> String? {
            (try? JSONSerialization.jsonObject(with: body) as? [String: Any])?[field] as? String
        }
    }

    struct Response: Sendable {
        var status = 200
        var headers: [String: String] = [:]
        var body = ""

        static func problem(_ code: String, status: Int, headers: [String: String] = [:]) -> Response {
            Response(
                status: status,
                headers: headers,
                body: #"{"type":"t","title":"t","status":\#(status),"detail":"d","code":"\#(code)"}"#
            )
        }

        static func tokens(access: String, refresh: String) -> Response {
            Response(body: """
                {"accessToken":"\(access)","tokenType":"Bearer","expiresIn":900,\
                "refreshToken":"\(refresh)","refreshExpiresIn":604800}
                """)
        }
    }

    typealias Handler = @Sendable (Request) async throws -> Response

    private static let idHeader = "X-Mock-Server"
    private static let servers = OSAllocatedUnfairLock<[String: MockServer]>(initialState: [:])

    private let id = UUID().uuidString
    private let handler: Handler
    private let log = OSAllocatedUnfairLock<[Request]>(initialState: [])

    init(handler: @escaping Handler) {
        self.handler = handler
        Self.servers.withLock { $0[id] = self }
    }

    var requests: [Request] { log.withLock { $0 } }

    func requests(to path: String) -> [Request] {
        requests.filter { $0.path == path }
    }

    var client: APIClient {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [MockURLProtocol.self]
        configuration.httpAdditionalHeaders = [Self.idHeader: id]
        return APIClient(baseURL: URL(string: "https://mock.test")!, urlSession: URLSession(configuration: configuration))
    }

    fileprivate static func respond(to urlRequest: URLRequest) async throws -> Response {
        let headers = urlRequest.allHTTPHeaderFields ?? [:]
        guard let id = headers[idHeader], let server = servers.withLock({ $0[id] }) else {
            throw URLError(.cannotFindHost)
        }
        let request = Request(
            method: urlRequest.httpMethod ?? "",
            path: urlRequest.url?.path() ?? "",
            query: urlRequest.url?.query(),
            headers: headers,
            body: urlRequest.bodyData
        )
        server.log.withLock { $0.append(request) }
        return try await server.handler(request)
    }
}

private final class MockURLProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        // `URLProtocol` isn't Sendable, but only this task uses the instance from here on.
        nonisolated(unsafe) let loader = self
        Task {
            do {
                let mock = try await MockServer.respond(to: loader.request)
                let response = HTTPURLResponse(
                    url: loader.request.url!, statusCode: mock.status, httpVersion: nil, headerFields: mock.headers
                )!
                loader.client?.urlProtocol(loader, didReceive: response, cacheStoragePolicy: .notAllowed)
                loader.client?.urlProtocol(loader, didLoad: Data(mock.body.utf8))
                loader.client?.urlProtocolDidFinishLoading(loader)
            } catch {
                loader.client?.urlProtocol(loader, didFailWithError: error)
            }
        }
    }
}

private extension URLRequest {
    /// URLSession hands the body to a `URLProtocol` as a stream, not as `httpBody`.
    var bodyData: Data {
        guard let stream = httpBodyStream else { return httpBody ?? Data() }
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while case let count = stream.read(&buffer, maxLength: buffer.count), count > 0 {
            data.append(contentsOf: buffer[..<count])
        }
        return data
    }
}

final class InMemoryTokenStore: TokenStore {
    private let token: OSAllocatedUnfairLock<String?>

    init(_ token: String? = nil) {
        self.token = OSAllocatedUnfairLock(initialState: token)
    }

    func load() -> String? { token.withLock { $0 } }
    func save(_ token: String) { self.token.withLock { $0 = token } }
    func delete() { token.withLock { $0 = nil } }
}
