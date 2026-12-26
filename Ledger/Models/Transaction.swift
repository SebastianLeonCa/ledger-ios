import Foundation

struct Transaction: Decodable, Identifiable, Hashable, Sendable {
    let postingId: UUID
    let journalEntryId: UUID
    let type: String
    /// Signed: negative means money left the account.
    let amount: Int
    let currency: Currency
    let description: String?
    let createdAt: Date

    var id: UUID { postingId }
    var money: Money { Money(minorUnits: amount, currency: currency) }
}

struct TransactionPage: Decodable, Sendable {
    let items: [Transaction]
    /// `nil` on the last page.
    let nextCursor: String?
}
