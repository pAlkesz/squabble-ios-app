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
}
