import Foundation
import Testing
@testable import squabble

struct CurrencyAffixesTests {
    @Test func symbolGoesWhereTheLocaleWritesIt() {
        let euroInUS = CurrencyAffixes(code: "EUR", locale: Locale(identifier: "en_US"))
        #expect(euroInUS.prefix == "€")
        #expect(euroInUS.suffix.isEmpty)

        let forintInHungary = CurrencyAffixes(code: "HUF", locale: Locale(identifier: "hu_HU"))
        #expect(forintInHungary.prefix.isEmpty)
        #expect(forintInHungary.suffix.trimmingCharacters(in: .whitespaces) == "Ft")
    }

    @Test func symbolIsTheAffixAlone() {
        #expect(CurrencyAffixes(code: "EUR", locale: Locale(identifier: "en_US")).symbol == "€")
        #expect(CurrencyAffixes(code: "HUF", locale: Locale(identifier: "hu_HU")).symbol == "Ft")
    }

    @Test func showsTheNarrowSymbolNotTheCode() {
        let forint = Money(minorUnits: 1234, currencyCode: "HUF").formatted(locale: Locale(identifier: "en_US"))
        #expect(forint.contains("Ft"))
        #expect(!forint.contains("HUF"))
    }
}
