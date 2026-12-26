import Foundation

/// The operations the screens use.
struct LedgerService: Sendable {
    let session: Session
    /// Waits before each automatic retry of a deposit or transfer.
    var retryDelays: [Duration] = [.seconds(1), .seconds(3)]

    func accounts() async throws -> [Account] {
        try await session.send(.accounts)
    }

    func transactions(accountID: UUID, cursor: String? = nil, limit: Int = 30) async throws -> TransactionPage {
        try await session.send(.transactions(accountID: accountID, cursor: cursor, limit: limit))
    }

    func deposit(_ request: IdempotentRequest<DepositRequest>, accountID: UUID) async throws -> Deposit {
        try await sendRetrying(.deposit(request, accountID: accountID))
    }

    /// On `STEP_UP_REQUIRED`, call it again with the same `request` and the user's TOTP code.
    func transfer(_ request: IdempotentRequest<TransferRequest>, totpCode: String? = nil) async throws -> Transfer {
        try await sendRetrying(.transfer(request, totpCode: totpCode))
    }

    /// Resends the same endpoint, and so the same Idempotency-Key: if the first attempt did go
    /// through, the server answers with the stored response instead of moving money twice.
    private func sendRetrying<Response>(_ endpoint: Endpoint<Response>) async throws -> Response {
        for delay in retryDelays {
            do {
                return try await session.send(endpoint)
            } catch let error as APIError where error.isWorthRetrying {
                try await Task.sleep(for: delay)
            }
        }
        return try await session.send(endpoint)
    }
}

extension APIError {
    /// Failures where the outcome is unknown or temporary. Business errors (4xx) are final: the
    /// server stores them with the key and would repeat the same answer.
    var isWorthRetrying: Bool {
        switch self {
        case .network: true
        case .problem(let problem, _): problem.code == .requestInProgress || problem.status >= 500
        case .unexpectedResponse(let status): status >= 500
        case .sessionExpired: false
        }
    }
}

extension Error {
    /// Whether the server definitely rejected the operation, so trying again needs a new
    /// Idempotency-Key. In any other case the money may have moved: keep the key.
    var isFinalRejection: Bool {
        guard let error = self as? APIError, case .problem(let problem, _) = error else { return false }
        switch problem.code {
        case .stepUpRequired, .rateLimited, .unauthorized: return false
        default: return !error.isWorthRetrying
        }
    }
}
