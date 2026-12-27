import Foundation
import Observation

@MainActor
@Observable
final class HistoryModel {
    struct Day: Identifiable {
        let date: Date
        var transactions: [Transaction]

        var id: Date { date }
    }

    /// nil until the first page loads.
    private(set) var transactions: [Transaction]?
    /// nil when there are no more pages.
    private(set) var nextCursor: String?
    private(set) var errorMessage: String?

    /// The transactions by day, in the order the API sends them: newest first.
    var days: [Day] {
        let calendar = Calendar.current
        var days: [Day] = []
        for transaction in transactions ?? [] {
            let date = calendar.startOfDay(for: transaction.createdAt)
            if days.last?.date == date {
                days[days.count - 1].transactions.append(transaction)
            } else {
                days.append(Day(date: date, transactions: [transaction]))
            }
        }
        return days
    }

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
