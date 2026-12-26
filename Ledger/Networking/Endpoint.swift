import Foundation

/// Describes a request and the type of its response.
struct Endpoint<Response: Decodable & Sendable>: Sendable {
    enum Method: String {
        case get = "GET"
        case post = "POST"
    }

    let method: Method
    let path: String
    var query: [URLQueryItem] = []
    var headers: [String: String] = [:]
    var body: (any Encodable & Sendable)?
}

/// The response of endpoints that answer 204 No Content.
struct NoContent: Decodable, Sendable {}

extension Endpoint where Response == LoginResponse {
    static func login(email: String, password: String) -> Self {
        Endpoint(method: .post, path: "api/v1/auth/login", body: ["email": email, "password": password])
    }
}

extension Endpoint where Response == Tokens {
    static func verifyMFA(token: String, code: String) -> Self {
        Endpoint(method: .post, path: "api/v1/auth/2fa/verify", body: ["mfaToken": token, "code": code])
    }

    static func refresh(token: String) -> Self {
        Endpoint(method: .post, path: "api/v1/auth/refresh", body: ["refreshToken": token])
    }
}

extension Endpoint where Response == NoContent {
    static var health: Self {
        Endpoint(method: .get, path: "health")
    }

    static func logout(token: String) -> Self {
        Endpoint(method: .post, path: "api/v1/auth/logout", body: ["refreshToken": token])
    }
}

extension Endpoint where Response == [Account] {
    static var accounts: Self {
        Endpoint(method: .get, path: "api/v1/accounts")
    }
}

extension Endpoint where Response == TransactionPage {
    static func transactions(accountID: UUID, cursor: String?, limit: Int) -> Self {
        var query = [URLQueryItem(name: "limit", value: String(limit))]
        if let cursor {
            query.append(URLQueryItem(name: "cursor", value: cursor))
        }
        return Endpoint(method: .get, path: "api/v1/accounts/\(accountID.apiString)/transactions", query: query)
    }
}

extension Endpoint where Response == Deposit {
    static func deposit(_ request: IdempotentRequest<DepositRequest>, accountID: UUID) -> Self {
        Endpoint(
            method: .post,
            path: "api/v1/accounts/\(accountID.apiString)/deposits",
            headers: ["Idempotency-Key": request.key.apiString],
            body: request.body
        )
    }
}

extension Endpoint where Response == Transfer {
    static func transfer(_ request: IdempotentRequest<TransferRequest>, totpCode: String?) -> Self {
        var headers = ["Idempotency-Key": request.key.apiString]
        headers["X-TOTP-Code"] = totpCode
        return Endpoint(method: .post, path: "api/v1/transfers", headers: headers, body: request.body)
    }
}

extension UUID {
    /// Swift prints UUIDs in uppercase; the API prints them in lowercase.
    var apiString: String { uuidString.lowercased() }
}
