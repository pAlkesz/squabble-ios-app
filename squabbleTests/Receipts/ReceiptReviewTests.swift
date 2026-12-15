import Foundation
import Testing
@testable import squabble

struct ReceiptReviewTests {
    private static let currencies: Set<String> = ["HUF", "EUR"]

    private func review(_ scan: ReceiptScan, fallback: String = "EUR") -> ReceiptReview {
        var next = 0
        return ReceiptReview(scan: scan, fallbackCurrency: fallback, currencies: Self.currencies) {
            next += 1
            return "row\(next)"
        }
    }

    private let dinner = ReceiptScan(
        merchant: "Kisvendéglő",
        currency: "HUF",
        lines: [
            .init(name: "Gulyás", quantity: 1, amount: "2 990"),
            .init(name: "Sör", quantity: 3, amount: "1 000"),
        ],
        extras: [.init(kind: .serviceCharge, label: "Szervizdíj", amount: "520")],
        total: "4 510"
    )

    @Test func itAddsUpInMinorUnits() {
        let review = review(dinner)
        #expect(review.currencyCode == "HUF")
        #expect(review.sum == Money(minorUnits: 4510, currencyCode: "HUF"))
        #expect(review.addsUp)
        #expect(review.problem == nil)
    }

    @Test func aQuantityBecomesOneItemPerUnitByTheLeftoverRule() throws {
        let receipt = try #require(review(dinner).makeReceipt { UUID().uuidString })
        #expect(receipt.title == "Kisvendéglő")
        #expect(receipt.total == Money(minorUnits: 4510, currencyCode: "HUF"))
        let beers = receipt.items.filter { $0.name == "Sör" }
        #expect(beers.map(\.amountMinor) == [334, 333, 333])
        #expect(Set(beers.compactMap(\.line)).count == 1)
        #expect(receipt.items.first?.line == nil)
        // The service charge isn't an item: the split spreads it.
        #expect(receipt.items.map(\.amountMinor).reduce(0, +) == 3990)
    }

    @Test func aDifferenceIsReportedNotHidden() {
        var scan = dinner
        scan.total = "4 610"
        let review = review(scan)
        #expect(review.difference == Money(minorUnits: 100, currencyCode: "HUF"))
        #expect(!review.addsUp)
        #expect(review.problem == nil)
        // The bill is what the lines come to, never the printed total.
        #expect(review.billTotal == Money(minorUnits: 4510, currencyCode: "HUF"))
    }

    @Test func discountsComeOffWithOrWithoutAMinus() {
        var scan = dinner
        scan.extras = [.init(kind: .discount, label: "Kedvezmény", amount: "300"), .init(kind: .rounding, label: "Kerekítés", amount: "-2")]
        scan.total = nil
        let review = review(scan)
        #expect(review.sum == Money(minorUnits: 3990 - 302, currencyCode: "HUF"))
        #expect(review.printedTotal == nil)
        #expect(review.billTotal == review.sum)
    }

    @Test func anUnreadableAmountIsZeroAndShowsAsTheGap() throws {
        var scan = dinner
        scan.lines[0].amount = "??"
        var review = review(scan)
        #expect(review.problem == nil)
        #expect(review.unreadableCount == 0)
        #expect(review.addsUp == false)
        let id = try #require(review.lines.first?.id)
        "2990".forEach { review.press(.digit($0.wholeNumberValue ?? 0), on: id) }
        #expect(review.addsUp)
        #expect(review.editedRowCount == 1)
    }

    @Test func anAmountLeftBlankOrImpossibleIsZero() throws {
        var review = review(dinner)
        let id = try #require(review.lines.first?.id)
        for _ in 0..<10 { review.press(.delete, on: id) }
        review.settleAmount(of: id)
        #expect(review.lines.first?.amount.value == 0)
        review.press(.digit(5), on: id)
        review.press(.operation(.dividedBy), on: id)
        review.press(.digit(0), on: id)
        review.settleAmount(of: id)
        #expect(review.lines.first?.amount.value == 0)
    }

    @Test func aNewLineStartsAtZeroAndGoesIfLeftBlank() {
        var review = review(dinner)
        let id = review.addLine()
        #expect(review.row(id)?.amount.value == 0)
        review.settleName(of: id, before: review.row(id))
        #expect(review.row(id) == nil)
    }

    @Test func aBlankNameWithAnAmountIsNumbered() {
        var review = review(dinner)
        let id = review.addLine()
        let before = review.row(id)
        review.press(.digit(7), on: id)
        review.settleName(of: id, before: before)
        #expect(review.row(id)?.name == "Item 3")
    }

    @Test func aNameClearedGetsItsOldNameBack() throws {
        var review = review(dinner)
        let row = try #require(review.lines.first)
        review.setName("", of: row.id)
        review.settleName(of: row.id, before: row)
        #expect(review.row(row.id)?.name == row.name)
    }

    @Test func anUnknownCurrencyFallsBack() {
        var scan = dinner
        scan.currency = "XYZ"
        #expect(review(scan, fallback: "EUR").currencyCode == "EUR")
    }

    // MARK: - Translation

    private let trattoria = ReceiptScan(
        merchant: "Trattoria",
        currency: "EUR",
        language: "it",
        lines: [
            .init(name: "BIRRA MEDIA", quantity: 2, amount: "11,00", translations: ["en": "Medium beer", "hu": "Közepes sör"]),
            .init(name: "Tiramisù", quantity: 1, amount: "6,50"),
        ],
        extras: [],
        total: "17,50"
    )

    @Test func aForeignReceiptShowsItsTranslationUntilAskedForTheOriginal() {
        let review = review(trattoria)
        #expect(review.isTranslatable(into: "hu"))
        let beer = review.lines[0]
        #expect(review.shownName(of: beer, in: "hu", translated: true) == "Közepes sör")
        #expect(review.shownName(of: beer, in: "hu", translated: false) == "BIRRA MEDIA")
        // No translation of its own: the printed name either way.
        #expect(review.shownName(of: review.lines[1], in: "en", translated: true) == "Tiramisù")
    }

    @Test func aReceiptInTheReadersLanguageOffersNoSwitch() {
        var scan = trattoria
        scan.language = "en"
        scan.lines = [.init(name: "Beer", quantity: 1, amount: "5,00", translations: ["hu": "Sör"])]
        #expect(!review(scan).isTranslatable(into: "en"))
        #expect(review(scan).isTranslatable(into: "hu"))
        #expect(!review(dinner).isTranslatable(into: "en"))
    }

    @Test func theBillKeepsThePrintedNameAndEveryTranslation() throws {
        let receipt = try #require(review(trattoria).makeReceipt { UUID().uuidString })
        let beers = receipt.items.filter { $0.name == "BIRRA MEDIA" }
        #expect(beers.count == 2)
        #expect(beers.allSatisfy { $0.translations == ["en": "Medium beer", "hu": "Közepes sör"] && $0.language == "it" })
        #expect(beers[0].name(in: "en", translated: true) == "Medium beer")
        let tiramisu = try #require(receipt.items.last)
        #expect(tiramisu.translations.isEmpty && tiramisu.language == nil)
    }

    @Test func aRenamedLineIsTheUsersWordsForEveryone() throws {
        var review = review(trattoria)
        review.setName("Peroni", of: review.lines[0].id)
        #expect(review.lines[0].translations.isEmpty)
        #expect(review.shownName(of: review.lines[0], in: "hu", translated: true) == "Peroni")
        let receipt = try #require(review.makeReceipt { UUID().uuidString })
        #expect(receipt.items.allSatisfy { $0.translations.isEmpty && $0.language == nil })
    }

    // MARK: - Ticks and categories

    @Test func anUntickedLineIsLeftOffTheBillButStillChecksTheReading() throws {
        var review = review(dinner)
        let goulash = review.lines[0].id
        review.toggleIncluded(of: goulash)
        // The reading still adds up against the printed total.
        #expect(review.addsUp)
        #expect(review.billTotal == Money(minorUnits: 1520, currencyCode: "HUF"))
        let receipt = try #require(review.makeReceipt { UUID().uuidString })
        #expect(receipt.total == Money(minorUnits: 1520, currencyCode: "HUF"))
        #expect(receipt.items.allSatisfy { $0.name == "Sör" })
        review.toggleIncluded(of: goulash)
        #expect(review.billTotal == Money(minorUnits: 4510, currencyCode: "HUF"))
    }

    @Test func anUntickedExtraComesOffToo() {
        var review = review(dinner)
        review.toggleIncluded(of: review.extras[0].id)
        #expect(review.billTotal == Money(minorUnits: 3990, currencyCode: "HUF"))
    }

    @Test func nothingTickedIsNothingToSplit() {
        var review = review(dinner)
        for line in review.lines { review.toggleIncluded(of: line.id) }
        #expect(review.problem == .nothingToSplit)
    }

    @Test func categoriesGoOnTheItemsAndUnknownOnesReadAsOther() throws {
        var scan = dinner
        scan.lines[0].category = "food"
        scan.lines[1].category = "spaceship"
        let receipt = try #require(review(scan).makeReceipt { UUID().uuidString })
        #expect(receipt.items.first?.category == .food)
        #expect(receipt.items.last?.category == .other)
        #expect(review(dinner).lines.allSatisfy { $0.category == nil })
    }

    @Test func withoutANameTheTitleSaysWhatThePlaceIs() {
        var scan = dinner
        scan.merchant = nil
        scan.place = ["en": "Greek restaurant", "hu": "Görög étterem"]
        #expect(ReceiptReview(scan: scan, fallbackCurrency: "HUF", currencies: ["HUF"], appLanguage: "hu").title == "Görög étterem")
        scan.merchant = "Taverna Ela"
        #expect(ReceiptReview(scan: scan, fallbackCurrency: "HUF", currencies: ["HUF"], appLanguage: "hu").title == "Taverna Ela")
    }
}
