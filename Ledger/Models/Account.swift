import Foundation

struct Account: Decodable, Identifiable, Hashable, Sendable {
    let id: UUID
    let currency: Currency
    let balance: Int
    let status: String
    let createdAt: Date

    var money: Money { Money(minorUnits: balance, currency: currency) }
}

struct DepositRequest: Encodable, Sendable {
    let amount: Int
    let currency: Currency
    var description: String?
}

struct Deposit: Decodable, Sendable {
    let journalEntryId: UUID
    let accountId: UUID
    let amount: Int
    let currency: Currency
    let balanceAfter: Int
    let createdAt: Date
}
