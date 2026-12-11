import Foundation
import Testing
@testable import squabble

struct ReceiptAmountTests {
    @Test func forintsHaveNoDecimals() {
        #expect(ReceiptAmount.parse("1 490", fractionDigits: 0) == 1490)
        #expect(ReceiptAmount.parse("1.490 Ft", fractionDigits: 0) == 1490)
        #expect(ReceiptAmount.parse("4 470 B", fractionDigits: 0) == 4470)
        #expect(ReceiptAmount.parse("12.345.678", fractionDigits: 0) == 12_345_678)
    }

    @Test func eitherMarkCanBeTheDecimalOne() {
        #expect(ReceiptAmount.parse("12,50", fractionDigits: 2) == Decimal(string: "12.5"))
        #expect(ReceiptAmount.parse("12.50 €", fractionDigits: 2) == Decimal(string: "12.5"))
        #expect(ReceiptAmount.parse("1,234.56", fractionDigits: 2) == Decimal(string: "1234.56"))
        #expect(ReceiptAmount.parse("1.234,56", fractionDigits: 2) == Decimal(string: "1234.56"))
        #expect(ReceiptAmount.parse("1.234", fractionDigits: 2) == 1234)
        #expect(ReceiptAmount.parse("3,5", fractionDigits: 2) == Decimal(string: "3.5"))
    }

    @Test func signsAndNonsense() {
        #expect(ReceiptAmount.parse("-300", fractionDigits: 0) == -300)
        #expect(ReceiptAmount.parse("−2,00", fractionDigits: 2) == -2)
        #expect(ReceiptAmount.parse("Ft", fractionDigits: 0) == nil)
        #expect(ReceiptAmount.parse("", fractionDigits: 2) == nil)
        #expect(ReceiptAmount.parse("1.2345", fractionDigits: 2) == nil)
    }
}
