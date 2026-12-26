import Foundation

enum Currency: String, Codable, Sendable, CaseIterable {
    case pen = "PEN"
    case usd = "USD"

    var symbol: String {
        switch self {
        case .pen: "S/ "
        case .usd: "$"
        }
    }
}

/// An amount in minor units (cents), exactly as the API sends it. Never a `Double`: binary
/// floating point can't represent most decimal amounts.
struct Money: Hashable, Sendable {
    let minorUnits: Int
    let currency: Currency

    /// `235450` PEN → `S/ 2,354.50`. The locale is fixed because the app is English only.
    var formatted: String {
        let amount = Decimal(minorUnits) / 100
        let digits = abs(amount).formatted(
            .number.precision(.fractionLength(2)).locale(Locale(identifier: "en_US"))
        )
        return (minorUnits < 0 ? "-" : "") + currency.symbol + digits
    }
}
