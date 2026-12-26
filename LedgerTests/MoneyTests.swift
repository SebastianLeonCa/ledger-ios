import Testing
@testable import Ledger

struct MoneyTests {
    @Test(arguments: [
        (235_450, Currency.pen, "S/ 2,354.50"),
        (1_050, .pen, "S/ 10.50"),
        (5, .pen, "S/ 0.05"),
        (0, .pen, "S/ 0.00"),
        (-12_000, .pen, "-S/ 120.00"),
        (50_000, .usd, "$500.00"),
        (100_000_000, .usd, "$1,000,000.00"),
    ])
    func formatsMinorUnits(minorUnits: Int, currency: Currency, expected: String) {
        #expect(Money(minorUnits: minorUnits, currency: currency).formatted == expected)
    }

    @Test func spellsTheCurrencyForVoiceOver() {
        #expect(Money(minorUnits: 235_450, currency: .pen).spoken == "2,354.50 Peruvian soles")
        #expect(Money(minorUnits: -100, currency: .usd).spoken == "-1.00 US dollars")
    }

    @Test(arguments: [("10", 1_000), ("10.5", 1_050), ("10,50", 1_050), (" 0.05 ", 5), ("2354.50", 235_450)])
    func parsesUserInput(text: String, expected: Int) {
        #expect(Money(userInput: text, currency: .pen)?.minorUnits == expected)
    }

    @Test(arguments: ["", "0", "0.00", "abc", "-5", "1.234", "1,000", "1.2.3", ".50", "9999999999999", "١٠"])
    func rejectsAmbiguousOrInvalidInput(text: String) {
        #expect(Money(userInput: text, currency: .pen) == nil)
    }
}
