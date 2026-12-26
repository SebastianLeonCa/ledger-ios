import Foundation

/// Owns the user's tokens. Being an actor, only one caller at a time touches them.
///
/// The API rotates the refresh token on every use and revokes the whole session if an old one is
/// reused, so two parallel refreshes with the same token would log the user out.
actor Session {
    private let client: APIClient
    private let store: any TokenStore
    private var accessToken: String?
    private var refreshTask: Task<String, any Error>?

    /// Emits when the server ends the session, so the app can go back to the login from any screen.
    nonisolated let expirations: AsyncStream<Void>
    private let expirationsContinuation: AsyncStream<Void>.Continuation

    init(client: APIClient = APIClient(), store: any TokenStore = KeychainTokenStore()) {
        self.client = client
        self.store = store
        (expirations, expirationsContinuation) = AsyncStream.makeStream()
    }

    /// Whether there is a saved session. The server may still reject it.
    var hasSavedSession: Bool {
        (try? store.load()) != nil
    }

    // MARK: - Login and logout

    /// Returns a challenge if the user has 2FA; otherwise the session is ready to use.
    func login(email: String, password: String) async throws -> MFAChallenge? {
        switch try await client.send(.login(email: email, password: password)) {
        case .tokens(let tokens):
            try save(tokens)
            return nil
        case .mfaRequired(let challenge):
            return challenge
        }
    }

    func verify(_ challenge: MFAChallenge, code: String) async throws {
        try save(await client.send(.verifyMFA(token: challenge.mfaToken, code: code)))
    }

    /// Ends the local session right away and revokes the token in the background, so a slow server
    /// doesn't hold up the user. The returned task ends when the server has been told.
    @discardableResult
    func logout() async throws -> Task<Void, Never> {
        // A refresh in flight would save a new token after we delete the current one.
        _ = try? await refreshTask?.value
        let token = try? store.load()
        accessToken = nil
        try store.delete()
        return Task { [client] in
            if let token {
                _ = try? await client.send(.logout(token: token))
            }
        }
    }

    // MARK: - Authenticated requests

    /// Sends the request with the access token. If the API rejects the token, refreshes it and
    /// tries once more.
    func send<Response>(_ endpoint: Endpoint<Response>) async throws -> Response {
        let token = try await validToken(rejected: nil)
        do {
            return try await client.send(endpoint, accessToken: token)
        } catch let error as APIError where error.code == .unauthorized {
            let newToken = try await validToken(rejected: token)
            return try await client.send(endpoint, accessToken: newToken)
        }
    }

    /// Returns the current access token, refreshing it if there is none or it was just rejected.
    private func validToken(rejected: String?) async throws -> String {
        // Someone else may have refreshed while our request was in flight.
        if let accessToken, accessToken != rejected {
            return accessToken
        }
        if let refreshTask {
            return try await refreshTask.value
        }
        // An unstructured task: if the screen that started it goes away, the refresh still finishes
        // and the rotated token is saved.
        let task = Task {
            defer { refreshTask = nil }
            return try await refresh()
        }
        refreshTask = task
        return try await task.value
    }

    /// Never retried automatically: if the response was lost, the token may already be rotated.
    private func refresh() async throws -> String {
        accessToken = nil
        guard let refreshToken = try store.load() else {
            throw APIError.sessionExpired
        }
        do {
            let tokens = try await client.send(.refresh(token: refreshToken))
            try save(tokens)
            return tokens.accessToken
        } catch let error as APIError where error.code == .invalidRefreshToken {
            try store.delete()
            expirationsContinuation.yield()
            throw APIError.sessionExpired
        }
    }

    private func save(_ tokens: Tokens) throws {
        try store.save(tokens.refreshToken)
        accessToken = tokens.accessToken
    }
}
