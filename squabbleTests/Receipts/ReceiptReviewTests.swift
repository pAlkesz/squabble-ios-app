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
    }

    @Test func discountsComeOffWithOrWithoutAMinus() {
        var scan = dinner
        scan.extras = [.init(kind: .discount, label: "Kedvezmény", amount: "300"), .init(kind: .rounding, label: "Kerekítés", amount: "-2")]
        scan.total = nil
        let review = review(scan)
        #expect(review.sum == Money(minorUnits: 3990 - 302, currencyCode: "HUF"))
        #expect(review.readTotal == nil)
        #expect(review.billTotal == review.sum)
    }

    @Test func anUnreadableAmountBlocksUntilFixed() throws {
        var scan = dinner
        scan.lines[0].amount = "??"
        var review = review(scan)
        #expect(review.problem == .unreadable(1))
        #expect(review.makeReceipt() == nil)
        let id = try #require(review.lines.first?.id)
        "2990".forEach { review.press(.digit($0.wholeNumberValue ?? 0), on: id) }
        #expect(review.problem == nil)
        #expect(review.editedRowCount == 1)
    }

    @Test func anUnknownCurrencyFallsBack() {
        var scan = dinner
        scan.currency = "XYZ"
        #expect(review(scan, fallback: "EUR").currencyCode == "EUR")
    }
}
