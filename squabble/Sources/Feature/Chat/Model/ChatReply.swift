import Foundation

/// The message a reply quotes, copied into the reply so showing it never needs a read.
nonisolated struct ChatReply: Equatable, Sendable {
    static let maxPreviewLength = 120

    let messageID: String
    let authorID: String
    let preview: String

    init(messageID: String, authorID: String, preview: String) {
        self.messageID = messageID
        self.authorID = authorID
        self.preview = String(preview.prefix(Self.maxPreviewLength))
    }

    init(quoting message: ChatMessage) {
        self.init(messageID: message.id, authorID: message.authorID, preview: message.text)
    }

    /// A bill quoted by whoever added it, as what it was for and its total ("Dinner · 25,00 €").
    /// `messageID` is then the bill's id: the chat scrolls to either.
    init(quoting bill: Bill) {
        self.init(messageID: bill.id, authorID: bill.createdBy, preview: "\(bill.title) · \(bill.total.formatted())")
    }

    /// A payment quoted by whoever recorded it, as its pill and amount ("Marked as paid · 62,50 €").
    init(quoting settlement: Settlement) {
        let label = String(localized: "Marked as paid", comment: "Payment in the chat: the pill on a recorded payment.")
        self.init(messageID: settlement.id, authorID: settlement.createdBy, preview: "\(label) · \(settlement.amount.formatted())")
    }

    /// A reminder quoted by whoever sent it, as its pill and amount ("Friendly reminder · 30,00 €").
    init(quoting reminder: Reminder) {
        if reminder.claimNudge != nil {
            self.init(messageID: reminder.id, authorID: reminder.createdBy, preview: ReminderText.claimsPill)
            return
        }
        self.init(messageID: reminder.id, authorID: reminder.createdBy, preview: "\(ReminderText.pill(reminder)) · \(reminder.amount.formatted())")
    }
}
