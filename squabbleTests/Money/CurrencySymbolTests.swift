import Foundation
import Testing
@testable import squabble

struct CurrencySymbolTests {
    @Test func narrowSymbolNotTheCode() {
        #expect(CurrencySymbol.narrow(for: "EUR", locale: Locale(identifier: "en_US")) == "€")
        #expect(CurrencySymbol.narrow(for: "HUF", locale: Locale(identifier: "en_US")) == "Ft")
        #expect(CurrencySymbol.narrow(for: "USD", locale: Locale(identifier: "hu_HU")) == "$")
    }

    @Test func symbolAlwaysFollowsTheNumber() {
        let euro = Money(minorUnits: 1200, currencyCode: "EUR")
        #expect(euro.formatted(locale: Locale(identifier: "en_US")) == "12.00\u{00A0}€")
        #expect(euro.formattedWithSign(locale: Locale(identifier: "en_US")) == "+12.00\u{00A0}€")
        let forint = Money(minorUnits: 1500, currencyCode: "HUF")
        #expect(forint.formatted(locale: Locale(identifier: "en_US")) == "1,500\u{00A0}Ft")
    }
}
