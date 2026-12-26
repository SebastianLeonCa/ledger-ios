import Foundation
import Observation

/// Decides whether the app shows the login or the accounts.
@MainActor
@Observable
final class AppModel {
    enum Phase {
        case launching, loggedOut, loggedIn
    }

    private(set) var phase = Phase.launching
    /// Why the user is back at the login, if it wasn't their choice.
    private(set) var notice: String?

    let session: Session
    let service: LedgerService
    private let client: APIClient

    init(client: APIClient = APIClient(), store: any TokenStore = KeychainTokenStore()) {
        self.client = client
        session = Session(client: client, store: store)
        service = LedgerService(session: session)
    }

    /// Runs while the app is open.
    func run() async {
        if await session.hasSavedSession {
            phase = .loggedIn
        } else {
            phase = .loggedOut
            // The free server sleeps when idle: start waking it up while the user logs in.
            Task { [client] in _ = try? await client.send(.health) }
        }
        for await _ in session.expirations where phase == .loggedIn {
            notice = APIError.sessionExpired.userMessage
            phase = .loggedOut
        }
    }

    func didLogIn() {
        notice = nil
        phase = .loggedIn
    }

    func logOut() async {
        do {
            try await session.logout()
            phase = .loggedOut
        } catch {
            // The token couldn't be deleted from the Keychain: don't pretend the user is out.
            logOutFailed = true
        }
    }

    var logOutFailed = false
}
