import Foundation

extension Error {
    /// Text for the user, or nil if there is nothing to tell (the screen was closed).
    var userMessage: String? {
        if self is CancellationError { return nil }
        guard let error = self as? APIError else { return "Something went wrong. Please try again." }

        switch error {
        case .network(let error) where error.code == .notConnectedToInternet:
            return "You're offline. Check your connection and try again."
        case .network:
            return "Couldn't reach the server. Please try again."
        case .unexpectedResponse:
            return "The server isn't available right now. Please try again in a moment."
        case .sessionExpired:
            return "Your session has ended. Please log in again."
        case .problem(let problem, let retryAfter):
            return problem.code.userMessage(retryAfter: retryAfter)
        }
    }
}

private extension ErrorCode {
    func userMessage(retryAfter: Duration?) -> String {
        switch self {
        case .invalidCredentials: "Email or password is incorrect."
        case .mfaVerificationFailed: "That code is incorrect."
        case .stepUpRequired: "This transfer needs a valid 6-digit code."
        case .insufficientFunds: "Insufficient funds."
        case .accountNotFound: "That account doesn't exist."
        case .sameAccount: "Choose a different destination account."
        case .currencyMismatch: "The destination account uses another currency."
        case .accountInactive: "This account is inactive."
        case .depositLimitExceeded: "That deposit is over the limit."
        case .requestInProgress: "This operation is still in progress. Try again in a few seconds."
        case .validationFailed: "Check the information and try again."
        case .rateLimited:
            if let seconds = retryAfter?.components.seconds {
                "Too many attempts. Try again in \(seconds) seconds."
            } else {
                "Too many attempts. Try again later."
            }
        default: "Something went wrong. Please try again."
        }
    }
}
