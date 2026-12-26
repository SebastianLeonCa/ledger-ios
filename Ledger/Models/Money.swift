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

    /// For VoiceOver, which can't read "S/" well: `2,354.50 Peruvian soles`.
    var spoken: String {
        let amount = Decimal(minorUnits) / 100
        return amount.formatted(
            .currency(code: currency.rawValue).presentation(.fullName).locale(Locale(identifier: "en_US"))
        )
    }
}

extension Money {
    /// Parses what the user types: `10`, `10.5` or `10,50` → `1050`. Returns nil for anything
    /// else, zero included, instead of guessing.
    init?(userInput: String, currency: Currency) {
        let text = userInput.trimmingCharacters(in: .whitespaces)
        guard let match = text.wholeMatch(of: /([0-9]{1,12})(?:[.,]([0-9]{1,2}))?/),
              let units = Int(match.1) else { return nil }
        let cents = Int((match.2 ?? "").padding(toLength: 2, withPad: "0", startingAt: 0)) ?? 0
        let minorUnits = units * 100 + cents
        guard minorUnits > 0 else { return nil }
        self.init(minorUnits: minorUnits, currency: currency)
    }
}
