import Foundation
import os
import Testing
@testable import Ledger

struct LedgerServiceTests {
    private static let transfersPath = "/api/v1/transfers"
    private static let transferJSON = """
        {"journalEntryId":"1e10e52c-a8a5-4507-b0c2-67fdc0c2c965",\
        "fromAccountId":"cc7a1916-20d6-4922-b6ce-2144606a71ef",\
        "toAccountId":"d7706c7a-a01a-4217-817b-51aff0da973f","amount":100,"currency":"PEN",\
        "fromBalanceAfter":900,"createdAt":"2026-12-23T22:55:42.436430Z"}
        """

    private let request = IdempotentRequest(
        body: TransferRequest(fromAccountId: UUID(), toAccountId: UUID(), amount: 100, currency: .pen)
    )

    /// Answers each transfer attempt with the next result; other paths get fresh tokens.
    private func makeServer(_ results: [Result<MockServer.Response, URLError>]) -> MockServer {
        let pending = OSAllocatedUnfairLock(initialState: results)
        return MockServer { request in
            guard request.path == Self.transfersPath else {
                return .tokens(access: "access", refresh: "refresh")
            }
            return try pending.withLock { $0.removeFirst() }.get()
        }
    }

    private func makeService(_ server: MockServer) -> LedgerService {
        let session = Session(client: server.client, store: InMemoryTokenStore("refresh-0"))
        return LedgerService(session: session, retryDelays: [.zero, .zero])
    }

    private func keys(_ server: MockServer) -> [String?] {
        server.requests(to: Self.transfersPath).map { $0.headers["Idempotency-Key"] }
    }

    @Test(arguments: [
        Result<MockServer.Response, URLError>.failure(URLError(.timedOut)),
        .failure(URLError(.networkConnectionLost)),
        .success(.problem("REQUEST_IN_PROGRESS", status: 409)),
        .success(.problem("INTERNAL_ERROR", status: 500)),
        .success(.init(status: 502, body: "<html></html>")),
        .success(.problem("UNAUTHORIZED", status: 401)),
    ])
    func retriesWithTheSameKey(firstResult: Result<MockServer.Response, URLError>) async throws {
        let server = makeServer([firstResult, .success(.init(status: 201, body: Self.transferJSON))])

        let transfer = try await makeService(server).transfer(request)

        #expect(transfer.fromBalanceAfter == 900)
        #expect(keys(server) == [request.key.apiString, request.key.apiString])
    }

    @Test func aManualRetryAfterGivingUpAlsoUsesTheSameKey() async throws {
        let timeout = Result<MockServer.Response, URLError>.failure(URLError(.timedOut))
        let server = makeServer([timeout, timeout, timeout, .success(.init(status: 201, body: Self.transferJSON))])
        let service = makeService(server)

        await #expect(throws: APIError.self) { try await service.transfer(request) }
        _ = try await service.transfer(request)

        #expect(keys(server) == Array(repeating: request.key.apiString, count: 4))
    }

    @Test func stepUpUsesTheSameKeyAndAddsTheCode() async throws {
        let server = makeServer([
            .success(.problem("STEP_UP_REQUIRED", status: 403)),
            .success(.init(status: 201, body: Self.transferJSON)),
        ])
        let service = makeService(server)

        let error = await #expect(throws: APIError.self) { try await service.transfer(request) }
        #expect(error?.code == .stepUpRequired)
        _ = try await service.transfer(request, totpCode: "123456")

        #expect(keys(server) == [request.key.apiString, request.key.apiString])
        #expect(server.requests(to: Self.transfersPath).map { $0.headers["X-TOTP-Code"] } == [nil, "123456"])
    }

    @Test func businessErrorsAreNotRetried() async {
        let server = makeServer([.success(.problem("INSUFFICIENT_FUNDS", status: 422))])

        let error = await #expect(throws: APIError.self) { try await makeService(server).transfer(request) }

        #expect(error?.code == .insufficientFunds)
        #expect(keys(server).count == 1)
    }

    @Test func eachOperationHasItsOwnKey() {
        #expect(IdempotentRequest(body: request.body).key != request.key)
    }
}
