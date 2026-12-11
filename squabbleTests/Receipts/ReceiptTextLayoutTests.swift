import CoreGraphics
import Testing
@testable import squabble

struct ReceiptTextLayoutTests {
    private func piece(_ text: String, x: CGFloat, y: CGFloat) -> ReceiptTextLayout.Piece {
        ReceiptTextLayout.Piece(text: text, box: CGRect(x: x, y: y, width: 0.2, height: 0.02))
    }

    @Test func pricesStayOnTheirItemsRows() {
        let lines = ReceiptTextLayout.lines(from: [
            piece("1 490", x: 0.7, y: 0.795),
            piece("Sör", x: 0.1, y: 0.8),
            piece("Gulyás", x: 0.1, y: 0.9),
            piece("2 990", x: 0.7, y: 0.905),
        ])
        #expect(lines == ["Gulyás   2 990", "Sör   1 490"])
    }

    /// A photo tilted a couple of degrees lifts each price above its name; short pieces report
    /// no slope at all, so the long ones have to set it.
    @Test func aTiltedPhotoKeepsPricesOnTheirRows() {
        let slope: CGFloat = 0.026
        func tilted(_ text: String, x: CGFloat, y: CGFloat, width: CGFloat, reportsSlope: Bool) -> ReceiptTextLayout.Piece {
            ReceiptTextLayout.Piece(
                text: text,
                box: CGRect(x: x, y: y + slope * (x + width / 2), width: width, height: 0.022),
                slope: reportsSlope ? slope : 0
            )
        }
        let lines = ReceiptTextLayout.lines(from: [
            tilted("Rántott sajt", x: 0.17, y: 0.51, width: 0.25, reportsSlope: true),
            tilted("3 290 C", x: 0.7, y: 0.51, width: 0.12, reportsSlope: false),
            tilted("Limonádé", x: 0.17, y: 0.478, width: 0.2, reportsSlope: true),
            tilted("890 C", x: 0.74, y: 0.478, width: 0.08, reportsSlope: false),
            tilted("Köszönjük a látogatást!", x: 0.3, y: 0.15, width: 0.45, reportsSlope: true),
        ])
        #expect(lines == ["Rántott sajt   3 290 C", "Limonádé   890 C", "Köszönjük a látogatást!"])
    }
}
