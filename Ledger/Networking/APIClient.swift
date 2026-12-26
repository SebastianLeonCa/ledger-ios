import Foundation

/// Sends one request and turns the response into a value or an `APIError`.
/// It knows nothing about sessions or retries.
struct APIClient: Sendable {
    let baseURL: URL
    let urlSession: URLSession

    init(baseURL: URL = AppConfig.apiBaseURL, urlSession: URLSession = .api) {
        self.baseURL = baseURL
        self.urlSession = urlSession
    }

    func send<Response>(_ endpoint: Endpoint<Response>, accessToken: String? = nil) async throws -> Response {
        let request = try makeRequest(endpoint, accessToken: accessToken)
        let (data, response) = try await load(request)

        guard let response = response as? HTTPURLResponse else {
            throw APIError.unexpectedResponse(status: 0)
        }
        guard (200..<300).contains(response.statusCode) else {
            throw Self.error(from: data, response: response)
        }
        if let noContent = NoContent() as? Response {
            return noContent
        }
        return try JSONDecoder.api.decode(Response.self, from: data)
    }

    private func makeRequest<Response>(_ endpoint: Endpoint<Response>, accessToken: String?) throws -> URLRequest {
        var url = baseURL.appending(path: endpoint.path)
        if !endpoint.query.isEmpty {
            url.append(queryItems: endpoint.query)
        }
        var request = URLRequest(url: url)
        request.httpMethod = endpoint.method.rawValue
        for (name, value) in endpoint.headers {
            request.setValue(value, forHTTPHeaderField: name)
        }
        if let accessToken {
            request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        }
        if let body = endpoint.body {
            request.httpBody = try JSONEncoder().encode(body)
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        return request
    }

    private func load(_ request: URLRequest) async throws -> (Data, URLResponse) {
        do {
            return try await urlSession.data(for: request)
        } catch let error as URLError where error.code == .cancelled {
            // The caller went away (e.g. the screen was closed): not a network failure.
            throw CancellationError()
        } catch let error as URLError {
            throw APIError.network(error)
        }
    }

    private static func error(from data: Data, response: HTTPURLResponse) -> APIError {
        guard let problem = try? JSONDecoder.api.decode(ProblemDetail.self, from: data) else {
            return .unexpectedResponse(status: response.statusCode)
        }
        let retryAfter = response.value(forHTTPHeaderField: "Retry-After").flatMap(Int.init)
        return .problem(problem, retryAfter: retryAfter.map { .seconds($0) })
    }
}

extension URLSession {
    /// Ephemeral, so responses with balances are never cached on disk. The long timeout covers the
    /// free server's cold start, which usually takes about a minute but can exceed 90 seconds.
    static let api: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 180
        return URLSession(configuration: configuration)
    }()
}
