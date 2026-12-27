import Foundation
import os
import Testing
@testable import Ledger

private let accountID = UUID(uuidString: "cc7a1916-20d6-4922-b6ce-2144606a71ef")!
private let destinationID = "d7706c7a-a01a-4217-817b-51aff0da973f"

private let accountJSON = """
    {"id":"\(accountID.apiString)","currency":"PEN","balance":235450,"status":"ACTIVE",\
    "createdAt":"2026-12-23T02:21:51.019086Z"}
    """

/// Answers each request to a path that ends in `suffix` with the next response.
/// Any other path gets tokens, or the accounts list.
private func makeServer(_ suffix: String, _ responses: [MockServer.Response]) -> MockServer {
    let pending = OSAllocatedUnfairLock(initialState: responses)
    return MockServer { request in
        if request.path.hasSuffix(suffix) {
            return pending.withLock { $0.removeFirst() }
        }
        if request.path.hasSuffix("/accounts") {
            return .init(body: "[\(accountJSON)]")
        }
        return .tokens(access: "access", refresh: "refresh")
    }
}

private func makeService(_ server: MockServer) -> LedgerService {
    // No automatic retries: these tests check what the screens do with each answer.
    LedgerService(session: Session(client: server.client, store: InMemoryTokenStore("refresh-0")), retryDelays: [])
}

private extension MockServer {
    func keys(_ suffix: String) -> [String] {
        requests.filter { $0.path.hasSuffix(suffix) }.compactMap { $0.headers["Idempotency-Key"] }
    }
}

@MainActor
struct TransferModelTests {
    private static let created = MockServer.Response(status: 201, body: """
        {"journalEntryId":"1e10e52c-a8a5-4507-b0c2-67fdc0c2c965","fromAccountId":"\(accountID.apiString)",\
        "toAccountId":"\(destinationID)","amount":1050,"currency":"PEN","fromBalanceAfter":234400,\
        "createdAt":"2026-12-23T22:55:42.436430Z"}
        """)

    private func makeModel(_ server: MockServer) throws -> TransferModel {
        let source = try JSONDecoder.api.decode(Account.self, from: Data(accountJSON.utf8))
        let model = TransferModel(service: makeService(server), source: source)
        model.destination = " \(destinationID)\n"
        model.amount = "10.50"
        return model
    }

    @Test func sendsTheAmountInMinorUnits() async throws {
        let server = makeServer("/transfers", [Self.created])
        let model = try makeModel(server)

        await model.send()

        #expect(model.completed?.fromBalanceAfter == 234_400)
        let body = try #require(server.requests.last?.body)
        let json = try #require(try JSONSerialization.jsonObject(with: body) as? [String: Any])
        #expect(json["amount"] as? Int == 1_050)
        #expect((json["toAccountId"] as? String)?.lowercased() == destinationID)
    }

    @Test func stepUpAsksForTheCodeAndKeepsTheKey() async throws {
        let stepUp = MockServer.Response.problem("STEP_UP_REQUIRED", status: 403)
        let server = makeServer("/transfers", [stepUp, stepUp, Self.created])
        let model = try makeModel(server)

        await model.send()
        #expect(model.needsCode)
        #expect(model.errorMessage == nil)
        #expect(!model.canSend)

        model.code = "000000"
        await model.send()
        #expect(model.errorMessage != nil)

        model.code = "123456"
        await model.send()
        #expect(model.completed != nil)
        #expect(server.keys("/transfers").count == 3)
        #expect(Set(server.keys("/transfers")).count == 1)
        #expect(server.requests.last?.headers["X-TOTP-Code"] == "123456")
    }

    @Test(arguments: [
        MockServer.Response(status: 502, body: "<html></html>"),
        .problem("RATE_LIMITED", status: 429),
    ])
    func keepsTheKeyWhileThereIsNoFinalAnswer(response: MockServer.Response) async throws {
        let server = makeServer("/transfers", [response, Self.created])
        let model = try makeModel(server)

        await model.send()
        #expect(model.errorMessage != nil)
        await model.send()

        #expect(model.completed != nil)
        #expect(server.keys("/transfers").count == 2)
        #expect(Set(server.keys("/transfers")).count == 1)
    }

    @Test func usesANewKeyAfterABusinessError() async throws {
        let server = makeServer("/transfers", [.problem("INSUFFICIENT_FUNDS", status: 422), Self.created])
        let model = try makeModel(server)

        await model.send()
        #expect(model.errorMessage == "Insufficient funds.")
        await model.send()

        #expect(Set(server.keys("/transfers")).count == 2)
    }

    @Test func usesANewKeyForADifferentAmount() async throws {
        let server = makeServer("/transfers", [.init(status: 502), Self.created])
        let model = try makeModel(server)

        await model.send()
        model.amount = "20"
        await model.send()

        #expect(Set(server.keys("/transfers")).count == 2)
    }

    @Test(arguments: [("nope", "10"), (accountID.apiString, "10"), (destinationID, "1,000")])
    func invalidInputIsNotSent(destination: String, amount: String) async throws {
        let server = makeServer("/transfers", [])
        let model = try makeModel(server)
        model.destination = destination
        model.amount = amount

        await model.send()

        #expect(model.errorMessage != nil)
        #expect(server.requests.isEmpty)
    }
}

@MainActor
struct HistoryModelTests {
    private func page(_ amounts: [Int], next: String?, createdAt: String = "2026-12-23T22:55:42Z") -> MockServer.Response {
        let items = amounts.map {
            """
            {"postingId":"\(UUID().uuidString)","journalEntryId":"\(UUID().uuidString)","type":"DEPOSIT",\
            "amount":\($0),"currency":"PEN","description":null,"createdAt":"\(createdAt)"}
            """
        }
        let cursor = next.map { "\"\($0)\"" } ?? "null"
        return .init(body: #"{"items":[\#(items.joined(separator: ","))],"nextCursor":\#(cursor)}"#)
    }

    @Test func appendsPagesUntilThereAreNoMore() async {
        let server = makeServer("/transactions", [page([1, 2], next: "c1"), page([3], next: nil)])
        let model = HistoryModel(service: makeService(server), accountID: accountID)

        await model.loadFirstPage()
        #expect(model.nextCursor == "c1")
        await model.loadNextPage()
        await model.loadNextPage()

        #expect(model.transactions?.map(\.amount) == [1, 2, 3])
        #expect(model.nextCursor == nil)
        #expect(server.requests.filter { $0.path.hasSuffix("/transactions") }.count == 2)
    }

    @Test func groupsByDayAcrossPages() async {
        let server = makeServer("/transactions", [
            page([1, 2], next: "c1"),
            page([3], next: "c2"),
            page([4], next: nil, createdAt: "2026-12-20T22:55:42Z"),
        ])
        let model = HistoryModel(service: makeService(server), accountID: accountID)

        await model.loadFirstPage()
        await model.loadNextPage()
        await model.loadNextPage()

        #expect(model.days.map { $0.transactions.map(\.amount) } == [[1, 2, 3], [4]])
    }

    @Test func aFailedPageKeepsTheListAndCanBeRetried() async {
        let server = makeServer("/transactions", [page([1], next: "c1"), .init(status: 502), page([2], next: nil)])
        let model = HistoryModel(service: makeService(server), accountID: accountID)

        await model.loadFirstPage()
        await model.loadNextPage()
        #expect(model.transactions?.count == 1)
        #expect(model.errorMessage != nil)
        await model.loadNextPage()

        #expect(model.transactions?.map(\.amount) == [1, 2])
        #expect(model.errorMessage == nil)
    }
}

@MainActor
struct AccountsModelTests {
    @Test func aRepeatedDepositKeepsItsKeyUntilItIsConfirmed() async throws {
        let created = MockServer.Response(status: 201, body: """
            {"journalEntryId":"1e10e52c-a8a5-4507-b0c2-67fdc0c2c965","accountId":"\(accountID.apiString)",\
            "amount":10000,"currency":"PEN","balanceAfter":245450,"createdAt":"2026-12-23T22:55:42.436430Z"}
            """)
        let server = makeServer("/deposits", [.init(status: 502), created, created])
        let model = AccountsModel(service: makeService(server))
        await model.load()
        let account = try #require(model.accounts?.first)

        await model.addTestMoney(to: account)
        #expect(model.actionError != nil)
        await model.addTestMoney(to: account)
        await model.addTestMoney(to: account)

        let keys = server.keys("/deposits")
        #expect(keys.count == 3)
        #expect(keys[0] == keys[1])
        #expect(keys[1] != keys[2])
    }

    @Test func aFailedRefreshKeepsTheAccountsOnScreen() async {
        let responses = OSAllocatedUnfairLock(initialState: 0)
        let server = MockServer { request in
            guard request.path.hasSuffix("/accounts") else { return .tokens(access: "a", refresh: "r") }
            let isFirst = responses.withLock { $0 += 1; return $0 == 1 }
            return isFirst ? .init(body: "[\(accountJSON)]") : .init(status: 502)
        }
        let model = AccountsModel(service: makeService(server))

        await model.load()
        await model.load()

        #expect(model.accounts?.count == 1)
        #expect(model.loadError == nil)
        #expect(model.actionError != nil)
    }
}

@MainActor
struct AppModelTests {
    @Test func aRejectedSessionGoesBackToTheLogin() async throws {
        let server = MockServer { _ in .problem("INVALID_REFRESH_TOKEN", status: 401) }
        let app = AppModel(client: server.client, store: InMemoryTokenStore("old"))
        let running = Task { await app.run() }
        defer { running.cancel() }
        while app.phase != .loggedIn { try await Task.sleep(for: .milliseconds(5)) }

        _ = try? await app.service.accounts()
        while app.phase != .loggedOut { try await Task.sleep(for: .milliseconds(5)) }

        #expect(app.notice == "Your session has ended. Please log in again.")
    }
}
