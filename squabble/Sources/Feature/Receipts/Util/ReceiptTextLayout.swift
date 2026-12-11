import CoreGraphics

/// Puts recognised text back into the receipt's rows. Vision returns pieces (a name, a price
/// further right); a row is whatever overlaps vertically, read left to right, so a price stays
/// on its item's line.
nonisolated enum ReceiptTextLayout {
    struct Piece: Equatable, Sendable {
        let text: String
        /// Normalised, origin at the bottom left, as Vision gives it.
        let box: CGRect
    }

    static func lines(from pieces: [Piece]) -> [String] {
        var rows: [[Piece]] = []
        for piece in pieces.sorted(by: { $0.box.midY > $1.box.midY }) {
            if let index = rows.firstIndex(where: { row in row.contains { overlaps($0.box, piece.box) } }) {
                rows[index].append(piece)
            } else {
                rows.append([piece])
            }
        }
        return rows
            .sorted { top(of: $0) > top(of: $1) }
            .map { row in row.sorted { $0.box.minX < $1.box.minX }.map(\.text).joined(separator: "   ") }
    }

    /// At least half of the shorter piece's height in common.
    private static func overlaps(_ a: CGRect, _ b: CGRect) -> Bool {
        let shared = min(a.maxY, b.maxY) - max(a.minY, b.minY)
        return shared >= min(a.height, b.height) / 2
    }

    private static func top(of row: [Piece]) -> CGFloat {
        row.map(\.box.midY).max() ?? 0
    }
}
