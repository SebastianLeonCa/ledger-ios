import Testing
@testable import Ledger

@MainActor
struct LoginModelTests {
    private nonisolated static let challenge = MockServer.Response(body: #"{"mfaRequired":true,"mfaToken":"mfa","expiresIn":300}"#)

    private func makeModel(_ handler: @escaping MockServer.Handler) -> LoginModel {
        LoginModel(session: Session(client: MockServer(handler: handler).client, store: InMemoryTokenStore()))
    }

    @Test func demoAccountLogsIn() async {
        let model = makeModel { _ in .tokens(access: "a", refresh: "r") }
        #expect(!model.canSubmit)

        model.useDemoAccount()

        #expect(await model.submit())
        #expect(model.password.isEmpty)
    }

    @Test func wrongCredentialsShowAMessage() async {
        let model = makeModel { _ in .problem("INVALID_CREDENTIALS", status: 401) }
        model.useDemoAccount()

        #expect(await model.submit() == false)
        #expect(model.errorMessage == "Email or password is incorrect.")
    }

    @Test func asksForTheCodeWhenTheUserHasTwoFactor() async {
        let model = makeModel { request in
            request.path.hasSuffix("/login") ? Self.challenge : .tokens(access: "a", refresh: "r")
        }
        model.useDemoAccount()

        #expect(await model.submit() == false)
        #expect(model.needsCode)
        model.code = "123456"
        #expect(await model.submit())
    }

    @Test func goesBackToThePasswordAfterFiveWrongCodes() async {
        let model = makeModel { request in
            request.path.hasSuffix("/login") ? Self.challenge : .problem("MFA_VERIFICATION_FAILED", status: 401)
        }
        model.useDemoAccount()
        _ = await model.submit()

        for attempt in 1...5 {
            #expect(model.needsCode, "attempt \(attempt)")
            model.code = "000000"
            _ = await model.submit()
        }

        #expect(!model.needsCode)
        #expect(model.errorMessage == "Too many incorrect codes. Please log in again.")
    }
}
