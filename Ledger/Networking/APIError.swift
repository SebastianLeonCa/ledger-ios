import Foundation

/// Stable error codes of the API. The app decides by code, never by the text of `detail`.
enum ErrorCode: String, Decodable, Sendable, CaseIterable {
    case validationFailed = "VALIDATION_FAILED"
    case malformedRequest = "MALFORMED_REQUEST"
    case resourceNotFound = "RESOURCE_NOT_FOUND"
    case unauthorized = "UNAUTHORIZED"
    case forbidden = "FORBIDDEN"
    case invalidCredentials = "INVALID_CREDENTIALS"
    case invalidRefreshToken = "INVALID_REFRESH_TOKEN"
    case mfaVerificationFailed = "MFA_VERIFICATION_FAILED"
    case stepUpRequired = "STEP_UP_REQUIRED"
    case emailAlreadyRegistered = "EMAIL_ALREADY_REGISTERED"
    case accountNotFound = "ACCOUNT_NOT_FOUND"
    case accountAlreadyExists = "ACCOUNT_ALREADY_EXISTS"
    case accountInactive = "ACCOUNT_INACTIVE"
    case unsupportedCurrency = "UNSUPPORTED_CURRENCY"
    case currencyMismatch = "CURRENCY_MISMATCH"
    case insufficientFunds = "INSUFFICIENT_FUNDS"
    case sameAccount = "SAME_ACCOUNT"
    case depositLimitExceeded = "DEPOSIT_LIMIT_EXCEEDED"
    case idempotencyKeyRequired = "IDEMPOTENCY_KEY_REQUIRED"
    case idempotencyKeyReused = "IDEMPOTENCY_KEY_REUSED"
    case requestInProgress = "REQUEST_IN_PROGRESS"
    case invalidCursor = "INVALID_CURSOR"
    case rateLimited = "RATE_LIMITED"
    case internalError = "INTERNAL_ERROR"
    /// A code this version of the app doesn't know, so new server codes don't break decoding.
    case unknown

    init(from decoder: any Decoder) throws {
        let value = try decoder.singleValueContainer().decode(String.self)
        self = ErrorCode(rawValue: value) ?? .unknown
    }
}

/// The API's `application/problem+json` body.
struct ProblemDetail: Decodable, Sendable {
    struct FieldError: Decodable, Sendable {
        let field: String
        let message: String
    }

    let code: ErrorCode
    let status: Int
    let detail: String?
    let errors: [FieldError]?
}

enum APIError: Error, Sendable {
    /// The API answered with a typed error. `retryAfter` comes from the `Retry-After` header.
    case problem(ProblemDetail, retryAfter: Duration?)
    /// No response: offline, timeout, connection lost... The server may have processed the request.
    case network(URLError)
    /// Not the API's format, e.g. an HTML 502 from the hosting proxy.
    case unexpectedResponse(status: Int)
    /// There is no valid session: the user has to log in again.
    case sessionExpired

    var code: ErrorCode? {
        if case .problem(let problem, _) = self { problem.code } else { nil }
    }
}
