import CoreGraphics

/// Puts recognised text back into the receipt's rows. Vision returns pieces (a name, a price
/// further right); a row is whatever overlaps vertically, read left to right, so a price stays
/// on its item's line. A photo is never quite straight: a slight tilt lifts every price above
/// its name, so positions are straightened first, by the slope of the text's baselines. Short
/// pieces (prices) report a rounded slope, often 0, so each counts by its width.
nonisolated enum ReceiptTextLayout {
    struct Piece: Equatable, Sendable {
        let text: String
        /// Normalised, origin at the bottom left, as Vision gives it.
        let box: CGRect
        /// The baseline's rise over its run, in normalised coordinates.
        var slope: CGFloat = 0
    }

    static func lines(from pieces: [Piece]) -> [String] {
        let slope = weightedMedian(pieces.map { ($0.slope, $0.box.width) })
        // A shear rather than a rotation: in normalised coordinates it straightens exactly.
        let straightened = pieces.map { piece in
            (piece, piece.box.offsetBy(dx: 0, dy: -slope * piece.box.midX))
        }
        var rows: [[(Piece, CGRect)]] = []
        for item in straightened.sorted(by: { $0.1.midY > $1.1.midY }) {
            if let index = rows.firstIndex(where: { row in row.contains { overlaps($0.1, item.1) } }) {
                rows[index].append(item)
            } else {
                rows.append([item])
            }
        }
        return rows
            .sorted { top(of: $0) > top(of: $1) }
            .map { row in row.sorted { $0.1.minX < $1.1.minX }.map(\.0.text).joined(separator: "   ") }
    }

    /// At least half of the shorter piece's height in common.
    private static func overlaps(_ a: CGRect, _ b: CGRect) -> Bool {
        let shared = min(a.maxY, b.maxY) - max(a.minY, b.minY)
        return shared >= min(a.height, b.height) / 2
    }

    private static func top(of row: [(Piece, CGRect)]) -> CGFloat {
        row.map(\.1.midY).max() ?? 0
    }

    private static func weightedMedian(_ values: [(value: CGFloat, weight: CGFloat)]) -> CGFloat {
        let sorted = values.filter { $0.weight > 0 }.sorted { $0.value < $1.value }
        let half = sorted.reduce(0) { $0 + $1.weight } / 2
        var running: CGFloat = 0
        for item in sorted {
            running += item.weight
            if running >= half { return item.value }
        }
        return 0
    }
}
