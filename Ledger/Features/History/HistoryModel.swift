import Foundation
import Observation

@MainActor
@Observable
final class HistoryModel {
    /// nil until the first page loads.
    private(set) var transactions: [Transaction]?
    /// nil when there are no more pages.
    private(set) var nextCursor: String?
    private(set) var errorMessage: String?

    private let service: LedgerService
    private let accountID: UUID

    init(service: LedgerService, accountID: UUID) {
        self.service = service
        self.accountID = accountID
    }

    func loadFirstPage() async {
        errorMessage = nil
        do {
            let page = try await service.transactions(accountID: accountID)
            transactions = page.items
            nextCursor = page.nextCursor
        } catch {
            errorMessage = error.userMessage
        }
    }

    func loadNextPage() async {
        guard let cursor = nextCursor else { return }
        errorMessage = nil
        do {
            let page = try await service.transactions(accountID: accountID, cursor: cursor)
            // The list was refreshed, or this page was already added, while we waited.
            guard cursor == nextCursor else { return }
            transactions?.append(contentsOf: page.items)
            nextCursor = page.nextCursor
        } catch {
            errorMessage = error.userMessage
        }
    }
}
