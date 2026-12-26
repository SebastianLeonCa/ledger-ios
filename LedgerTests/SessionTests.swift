import Foundation
import os
import Testing
@testable import Ledger

struct SessionTests {
    /// Behaves like the real API: each refresh rotates both tokens, and reusing an old refresh
    /// token revokes the session.
    private final class RotatingBackend: Sendable {
        private struct State {
            var generation = 1
            var revoked = false
        }

        private let state = OSAllocatedUnfairLock(initialState: State())

        func respond(to request: MockServer.Request) async throws -> MockServer.Response {
            switch request.path {
            case "/api/v1/auth/login":
                return .tokens(access: "access-1", refresh: "refresh-1")
            case "/api/v1/auth/refresh":
                // Long enough for the other requests to get their 401 meanwhile.
                try await Task.sleep(for: .milliseconds(100))
                return state.withLock { state in
                    guard !state.revoked, request.json("refreshToken") == "refresh-\(state.generation)" else {
                        state.revoked = true
                        return .problem("INVALID_REFRESH_TOKEN", status: 401)
                    }
                    state.generation += 1
                    return .tokens(access: "access-\(state.generation)", refresh: "refresh-\(state.generation)")
                }
            case "/api/v1/auth/logout":
                return .init(status: 204)
            default:
                // "access-1" is the expired token.
                let current = state.withLock { $0.generation }
                let valid = current > 1 && request.bearerToken == "access-\(current)"
                return valid ? .init(body: "[]") : .problem("UNAUTHORIZED", status: 401)
            }
        }
    }

    private static let refreshPath = "/api/v1/auth/refresh"

    @Test func fiveConcurrent401sCauseASingleRefresh() async throws {
        let backend = RotatingBackend()
        let server = MockServer { try await backend.respond(to: $0) }
        let store = InMemoryTokenStore()
        let session = Session(client: server.client, store: store)
        _ = try await session.login(email: "a@b.c", password: "secret")

        try await withThrowingTaskGroup(of: Void.self) { group in
            for _ in 1...5 {
                group.addTask { _ = try await session.send(.accounts) }
            }
            try await group.waitForAll()
        }

        let accountRequests = server.requests(to: "/api/v1/accounts")
        #expect(accountRequests.filter { $0.bearerToken == "access-1" }.count == 5)
        #expect(accountRequests.filter { $0.bearerToken == "access-2" }.count == 5)
        #expect(server.requests(to: Self.refreshPath).count == 1)
        #expect(store.load() == "refresh-2")
    }

    @Test func aLate401ReusesTheTokenThatWasAlreadyRefreshed() async throws {
        let backend = RotatingBackend()
        let slowRequestCount = OSAllocatedUnfairLock(initialState: 0)
        let server = MockServer { request in
            // The first history request is rejected long after the accounts request has refreshed.
            if request.path.hasSuffix("/transactions") {
                let isFirst = slowRequestCount.withLock { $0 += 1; return $0 == 1 }
                if isFirst {
                    try await Task.sleep(for: .milliseconds(500))
                    return .problem("UNAUTHORIZED", status: 401)
                }
                return .init(body: #"{"items":[],"nextCursor":null}"#)
            }
            return try await backend.respond(to: request)
        }
        let session = Session(client: server.client, store: InMemoryTokenStore())
        _ = try await session.login(email: "a@b.c", password: "secret")

        async let late = session.send(.transactions(accountID: UUID(), cursor: nil, limit: 30))
        async let fast = session.send(.accounts)
        _ = try await (late, fast)

        #expect(server.requests(to: Self.refreshPath).count == 1)
    }

    @Test func restoresTheSessionFromTheSavedToken() async throws {
        let backend = RotatingBackend()
        let server = MockServer { try await backend.respond(to: $0) }
        let session = Session(client: server.client, store: InMemoryTokenStore("refresh-1"))

        _ = try await session.send(.accounts)

        #expect(server.requests.map(\.path) == [Self.refreshPath, "/api/v1/accounts"])
    }

    @Test func aRejectedRefreshTokenEndsTheSession() async {
        let server = MockServer { _ in .problem("INVALID_REFRESH_TOKEN", status: 401) }
        let store = InMemoryTokenStore("stolen")
        let session = Session(client: server.client, store: store)

        let error = await #expect(throws: APIError.self) { try await session.send(.accounts) }

        guard case .sessionExpired = error else {
            Issue.record("Expected sessionExpired, got \(String(describing: error))")
            return
        }
        #expect(store.load() == nil)
        var expirations = session.expirations.makeAsyncIterator()
        #expect(await expirations.next() != nil)
    }

    @Test func aNetworkFailureDuringRefreshKeepsTheSession() async {
        let server = MockServer { _ in throw URLError(.notConnectedToInternet) }
        let store = InMemoryTokenStore("refresh-1")
        let session = Session(client: server.client, store: store)

        await #expect(throws: APIError.self) { try await session.send(.accounts) }

        #expect(store.load() == "refresh-1")
        #expect(server.requests(to: Self.refreshPath).count == 1)
    }

    @Test func loginWithTwoFactorNeedsTheCode() async throws {
        let server = MockServer { request in
            request.path == "/api/v1/auth/login"
                ? .init(body: #"{"mfaRequired":true,"mfaToken":"mfa","expiresIn":300}"#)
                : .tokens(access: "access", refresh: "refresh")
        }
        let store = InMemoryTokenStore()
        let session = Session(client: server.client, store: store)

        let challenge = try #require(try await session.login(email: "a@b.c", password: "secret"))
        #expect(store.load() == nil)
        try await session.verify(challenge, code: "123456")

        #expect(server.requests.last?.json("mfaToken") == "mfa")
        #expect(server.requests.last?.json("code") == "123456")
        #expect(store.load() == "refresh")
    }

    @Test func logoutDuringARefreshRevokesTheNewToken() async throws {
        let backend = RotatingBackend()
        let server = MockServer { try await backend.respond(to: $0) }
        let store = InMemoryTokenStore("refresh-1")
        let session = Session(client: server.client, store: store)

        async let accounts = session.send(.accounts)
        while server.requests(to: Self.refreshPath).isEmpty {
            try await Task.sleep(for: .milliseconds(5))
        }
        try await session.logout().value
        _ = try? await accounts

        #expect(store.load() == nil)
        #expect(server.requests(to: "/api/v1/auth/logout").first?.json("refreshToken") == "refresh-2")
    }

    @Test func logoutOfflineStillEndsTheLocalSession() async throws {
        let server = MockServer { _ in throw URLError(.notConnectedToInternet) }
        let store = InMemoryTokenStore("refresh-1")

        try await Session(client: server.client, store: store).logout()

        #expect(store.load() == nil)
    }
}
