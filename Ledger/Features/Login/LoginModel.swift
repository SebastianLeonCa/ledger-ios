import Foundation
import Observation

@MainActor
@Observable
final class LoginModel {
    /// The server discards the challenge after this many wrong codes.
    private static let maxCodeAttempts = 5

    var email = ""
    var password = ""
    var code = ""
    private(set) var isLoading = false
    private(set) var errorMessage: String?

    private var challenge: MFAChallenge?
    private var failedCodes = 0
    private let session: Session

    init(session: Session) {
        self.session = session
    }

    var needsCode: Bool { challenge != nil }

    var canSubmit: Bool {
        guard !isLoading else { return false }
        return needsCode ? code.count == 6 : !email.isEmpty && !password.isEmpty
    }

    func useDemoAccount() {
        email = "demo@ledger-api.dev"
        password = "demo-password-2027"
        errorMessage = nil
    }

    /// Returns true when the user is logged in.
    func submit() async -> Bool {
        guard canSubmit else { return false }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            if let challenge {
                try await session.verify(challenge, code: code)
            } else {
                challenge = try await session.login(
                    email: email.trimmingCharacters(in: .whitespaces),
                    password: password
                )
                password = ""
                return challenge == nil
            }
            return true
        } catch {
            errorMessage = error.userMessage
            if (error as? APIError)?.code == .mfaVerificationFailed {
                rejectCode()
            }
            return false
        }
    }

    func startOver() {
        challenge = nil
        failedCodes = 0
        code = ""
        errorMessage = nil
    }

    private func rejectCode() {
        code = ""
        failedCodes += 1
        if failedCodes == Self.maxCodeAttempts {
            startOver()
            errorMessage = "Too many incorrect codes. Please log in again."
        }
    }
}
