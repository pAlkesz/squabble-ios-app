import Foundation
import Testing
@testable import squabble

struct ReceiptScanUsageTests {
    private let noon = Date(timeIntervalSince1970: 1_796_990_400) // 2026-12-11 12:00 UTC
    private let today = "2026-12-11"

    @Test func countsOnlyToday() {
        #expect(ReceiptScanUsage(day: today, count: 4).scansLeft(on: noon) == 6)
        #expect(ReceiptScanUsage(day: "2020-01-01", count: 10).scansLeft(on: noon) == 10)
        #expect(ReceiptScanUsage.none.scansLeft(on: noon) == 10)
        #expect(ReceiptScanUsage(day: today, count: 12).scansLeft(on: noon) == 0)
    }

    @Test func warnsOnlyWhenFewAreLeft() {
        #expect(ReceiptScanUsage(day: today, count: 6).warning(on: noon) == nil)
        #expect(ReceiptScanUsage(day: today, count: 7).warning(on: noon) == 3)
        #expect(ReceiptScanUsage(day: today, count: 9).warning(on: noon) == 1)
        #expect(ReceiptScanUsage(day: today, count: 10).warning(on: noon) == nil)
    }

    @Test func addingAScanStartsANewDayFresh() {
        #expect(ReceiptScanUsage(day: "2020-01-01", count: 10).addingScan(on: noon) == ReceiptScanUsage(day: today, count: 1))
        #expect(ReceiptScanUsage(day: today, count: 2).addingScan(on: noon).count == 3)
        #expect(ReceiptScanUsage.exhausted(on: noon).scansLeft(on: noon) == 0)
    }

    @Test func daysAreUTC() {
        #expect(ReceiptScanUsage.utcDay(noon) == "2026-12-11")
        #expect(ReceiptScanUsage.utcDay(noon.addingTimeInterval(12 * 3600 - 1)) == "2026-12-11")
        #expect(ReceiptScanUsage.utcDay(noon.addingTimeInterval(12 * 3600)) == "2026-12-12")
    }
}
