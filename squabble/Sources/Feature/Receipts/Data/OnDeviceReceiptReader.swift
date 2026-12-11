import Foundation
import FoundationModels

/// Apple's on-device model, reading the text the phone recognised: free, private and offline,
/// but only with Apple Intelligence, and with a small context (docs/specs/receipt-scanning.md,
/// "On this phone").
nonisolated struct OnDeviceReceiptReader: ReceiptReader {
    /// Why it can't run right now; nil when it can.
    static var unavailability: ReceiptReadError.Unavailable? {
        switch SystemLanguageModel.default.availability {
        case .available: nil
        case .unavailable(.deviceNotEligible): .deviceNotEligible
        case .unavailable(.appleIntelligenceNotEnabled): .appleIntelligenceOff
        case .unavailable(.modelNotReady): .modelDownloading
        case .unavailable: .deviceNotEligible
        }
    }

    func read(_ page: ReceiptPage) async throws(ReceiptReadError) -> ReceiptScan {
        if let reason = Self.unavailability { throw .unavailable(reason) }
        guard !page.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw .notAReceipt }
        let session = LanguageModelSession(instructions: Self.instructions)
        do {
            let response = try await session.respond(
                to: "Receipt text:\n\n\(page.text)",
                generating: GeneratedReceipt.self,
                options: GenerationOptions(sampling: .greedy)
            )
            let scan = response.content.scan
            guard !scan.lines.isEmpty else { throw ReceiptReadError.notAReceipt }
            return scan
        } catch let error as ReceiptReadError {
            throw error
        } catch LanguageModelSession.GenerationError.exceededContextWindowSize {
            throw .tooLong
        } catch {
            AppLog.error(error, "On-device receipt reading failed")
            throw .failed
        }
    }

    private static let instructions = """
        You read shop and restaurant receipts, often Hungarian, from text recognised in a photo. \
        Each line of the text is one row of the receipt; a price is usually at the right of its row.
        Copy amounts exactly as printed, digits and separators included; never calculate.
        - lines: what was bought, one per item, each with the price on its own row. For \
        "2 db x 1 490" or "3 x Beer", the quantity is the count and the amount is the whole line's \
        price. An item can take two rows: its name, then a row like "3 db x 1 490   4 470" with its \
        price; that is one line, named after the first row. A weighed item has quantity 1. A \
        discount printed right under an item is taken off that item's amount.
        - A subtotal (részösszeg) is neither a line nor an extra.
        - extras: service charge (szervizdíj), tip, a discount on the whole bill, rounding \
        (kerekítés), each with its printed amount; a discount or rounding down starts with "-".
        - total: the amount to pay (összesen, fizetendő, total).
        Leave out VAT summaries, payment method lines, change, and the letters after prices (A, B, C).
        """
}

@Generable
private struct GeneratedReceipt {
    @Guide(description: "The shop or restaurant's name, or an empty string")
    var merchant: String
    @Guide(description: "The ISO 4217 currency code, like HUF or EUR, or an empty string")
    var currency: String
    var lines: [GeneratedLine]
    var extras: [GeneratedExtra]
    @Guide(description: "The total to pay as printed, or an empty string")
    var total: String

    var scan: ReceiptScan {
        ReceiptScan(
            merchant: merchant.isEmpty ? nil : merchant,
            currency: currency.isEmpty ? nil : currency,
            lines: lines.map { ReceiptScan.Line(name: $0.name, quantity: $0.quantity, amount: $0.amount) },
            extras: extras.map { ReceiptScan.Extra(kind: ReceiptScan.Extra.Kind(rawValue: $0.kind) ?? .other, label: $0.label, amount: $0.amount) },
            total: total.isEmpty ? nil : total
        )
    }
}

@Generable
private struct GeneratedLine {
    // Price straight after the name: the model writes properties in order.
    @Guide(description: "The item's name as printed")
    var name: String
    @Guide(description: "The price at the right of this item's row, as printed")
    var amount: String
    @Guide(description: "How many, at least 1", .range(1...99))
    var quantity: Int
}

@Generable
private struct GeneratedExtra {
    @Guide(description: "What it is", .anyOf(["serviceCharge", "tip", "discount", "rounding", "other"]))
    var kind: String
    @Guide(description: "Its label as printed")
    var label: String
    @Guide(description: "Its amount as printed, starting with - when it comes off")
    var amount: String
}
