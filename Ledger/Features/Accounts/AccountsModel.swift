import Foundation
import Observation

@MainActor
@Observable
final class AccountsModel {
    /// 100.00 in the account's currency.
    private static let testDeposit = 10_000

    /// nil until the first load ends well.
    private(set) var accounts: [Account]?
    /// The first load failed, so there is nothing to show.
    private(set) var loadError: String?
    /// An action failed while the accounts are on screen.
    var actionError: String?
    private(set) var depositingAccountID: UUID?

    /// Deposits whose outcome is unknown, kept to retry them with the same key.
    private var pendingDeposits: [UUID: IdempotentRequest<DepositRequest>] = [:]
    private let service: LedgerService

    init(service: LedgerService) {
        self.service = service
    }

    func load() async {
        loadError = nil
        do {
            accounts = try await service.accounts()
        } catch {
            if accounts == nil {
                loadError = error.userMessage
            } else {
                actionError = error.userMessage
            }
        }
    }

    func addTestMoney(to account: Account) async {
        guard depositingAccountID == nil else { return }
        depositingAccountID = account.id
        defer { depositingAccountID = nil }

        let request = pendingDeposits[account.id] ?? IdempotentRequest(
            body: DepositRequest(amount: Self.testDeposit, currency: account.currency, description: "Test money")
        )
        pendingDeposits[account.id] = request
        do {
            _ = try await service.deposit(request, accountID: account.id)
            pendingDeposits[account.id] = nil
            await load()
        } catch {
            if error.isFinalRejection {
                pendingDeposits[account.id] = nil
            }
            actionError = error.userMessage
        }
    }
}
