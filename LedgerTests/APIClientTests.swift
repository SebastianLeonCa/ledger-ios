import Foundation
import Testing
@testable import Ledger

struct APIClientTests {
    // MARK: - Dates

    @Test(arguments: [
        ("2026-12-23T20:02:26.123456Z", 0.123456),
        ("2026-12-23T20:02:26.500Z", 0.5),
        ("2026-12-23T20:02:26Z", 0),
    ])
    func decodesDatesWithAndWithoutFraction(text: String, fraction: Double) throws {
        let date = try JSONDecoder.api.decode(Date.self, from: Data("\"\(text)\"".utf8))

        #expect(abs(date.timeIntervalSince1970 - (1_798_056_146 + fraction)) < 0.001)
    }

    @Test func rejectsInvalidDates() {
        #expect(throws: DecodingError.self) {
            try JSONDecoder.api.decode(Date.self, from: Data(#""yesterday""#.utf8))
        }
    }

    // MARK: - Errors

    @Test(arguments: ErrorCode.allCases.filter { $0 != .unknown })
    func mapsEveryErrorCode(code: ErrorCode) async {
        let server = MockServer { _ in .problem(code.rawValue, status: 422) }

        let error = await #expect(throws: APIError.self) {
            try await server.client.send(.accounts)
        }
        #expect(error?.code == code)
    }

    @Test func mapsNewServerCodesToUnknown() async {
        let server = MockServer { _ in .problem("SOMETHING_NEW", status: 418) }

        let error = await #expect(throws: APIError.self) {
            try await server.client.send(.accounts)
        }
        #expect(error?.code == .unknown)
    }

    @Test func readsRetryAfterWhenRateLimited() async {
        let server = MockServer { _ in .problem("RATE_LIMITED", status: 429, headers: ["Retry-After": "30"]) }

        let error = await #expect(throws: APIError.self) {
            try await server.client.send(.accounts)
        }
        guard case .problem(_, let retryAfter) = error else {
            Issue.record("Expected a problem, got \(String(describing: error))")
            return
        }
        #expect(retryAfter == .seconds(30))
    }

    @Test func decodesFieldErrors() throws {
        let json = #"{"status":400,"code":"VALIDATION_FAILED","errors":[{"field":"password","message":"must not be blank"}]}"#

        let problem = try JSONDecoder.api.decode(ProblemDetail.self, from: Data(json.utf8))

        #expect(problem.errors?.first?.field == "password")
    }

    @Test func reportsNonAPIErrors() async {
        let server = MockServer { _ in .init(status: 502, body: "<html>Bad Gateway</html>") }

        let error = await #expect(throws: APIError.self) {
            try await server.client.send(.accounts)
        }
        guard case .unexpectedResponse(status: 502) = error else {
            Issue.record("Expected a 502, got \(String(describing: error))")
            return
        }
    }

    // MARK: - Requests and responses

    @Test func decodesATransactionPage() async throws {
        let server = MockServer { _ in
            .init(body: """
                {"items":[{"postingId":"e8569673-e8d7-4598-a46e-6f4138d44c66",\
                "journalEntryId":"1e10e52c-a8a5-4507-b0c2-67fdc0c2c965","type":"TRANSFER","amount":-100,\
                "currency":"PEN","description":null,"createdAt":"2026-12-23T22:55:42.436430Z"}],"nextCursor":"abc"}
                """)
        }
        let accountID = UUID()

        let page = try await server.client.send(.transactions(accountID: accountID, cursor: "xyz", limit: 30))

        #expect(page.items.first?.money == Money(minorUnits: -100, currency: .pen))
        #expect(page.nextCursor == "abc")
        #expect(server.requests.first?.path == "/api/v1/accounts/\(accountID.apiString)/transactions")
        #expect(server.requests.first?.query == "limit=30&cursor=xyz")
    }
}
