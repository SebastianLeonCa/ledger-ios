import Foundation

struct TransferRequest: Encodable, Equatable, Sendable {
    let fromAccountId: UUID
    let toAccountId: UUID
    let amount: Int
    let currency: Currency
    var description: String?
}

struct Transfer: Decodable, Sendable {
    let journalEntryId: UUID
    let fromAccountId: UUID
    let toAccountId: UUID
    let amount: Int
    let currency: Currency
    let fromBalanceAfter: Int
    let createdAt: Date
}
