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
}
