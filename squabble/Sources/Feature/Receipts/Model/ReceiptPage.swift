import Foundation

/// A photographed receipt, ready for a reader: the pages as small JPEGs, and the text the phone
/// recognised on them, line by line.
nonisolated struct ReceiptPage: Sendable {
    let jpegs: [Data]
    let text: String
}
