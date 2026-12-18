import Foundation

/// The latest thing that happened in a squabble, copied onto the group document by whoever
/// did it, so the squabble lists can say it without reading the chat. Stored as what
/// happened, not as a sentence, so each reader sees it in their own language.
nonisolated struct SquabbleActivity: Equatable, Sendable {
    enum Kind: String, Sendable {
        case message
        case messageDeleted
        case billAdded
        case billEdited
        case billDeleted
        case settlementAdded
        case settlementDeleted
        case reminderSent
        /// Asked who had what on an open bill; `text` is the bill's title.
        case claimsNudged
        /// A challenge (docs/specs/games.md), written by the functions under Objection!-era raw
        /// values; `text` is the bill's title. Raised by the challenger; defended by the payer, who
        /// won; won by the challenger; drawn by the challenger.
        case challengeRaised = "objectionRaised"
        case challengeDefended = "objectionOverruled"
        case challengeWon = "objectionSustained"
        case challengeDrawn = "objectionHung"
    }

    static let maxTextLength = 120

    let kind: Kind
    /// The uid of whoever did it.
    let by: String
    /// The message's, the bill's or the settlement's id.
    let id: String
    /// The message's text or the bill's title; for a reminder, the uid of who it nudges. Nil for a
    /// deleted message and for settlements.
    let text: String?
    /// The money in it, as numbers each reader formats: a bill's total, payer (`from`) and shares,
    /// so the row can say what the reader lent or owes; a payment's amount, payer and receiver.
    /// Nil on activity from before these were stored, and on anything without money.
    var money: Amount?

    nonisolated struct Amount: Equatable, Sendable {
        let amountMinor: Int64
        let currencyCode: String
        let from: String
        var to: String?
        var shares: [String: Int64]?

        var amount: Money { Money(minorUnits: amountMinor, currencyCode: currencyCode) }
    }

    init(kind: Kind, by: String, id: String, text: String? = nil, money: Amount? = nil) {
        self.kind = kind
        self.by = by
        self.id = id
        self.text = text.map { String($0.prefix(Self.maxTextLength)) }
        self.money = money
    }

    static func message(_ message: ChatMessage) -> SquabbleActivity {
        SquabbleActivity(kind: .message, by: message.authorID, id: message.id, text: message.text)
    }

    static func bill(_ kind: Kind, _ bill: Bill, by uid: String) -> SquabbleActivity {
        SquabbleActivity(
            kind: kind, by: uid, id: bill.id, text: bill.title,
            money: Amount(amountMinor: bill.totalMinor, currencyCode: bill.currencyCode, from: bill.paidBy, shares: bill.shares)
        )
    }

    static func settlement(_ kind: Kind, _ settlement: Settlement, by uid: String) -> SquabbleActivity {
        SquabbleActivity(
            kind: kind, by: uid, id: settlement.id,
            money: Amount(amountMinor: settlement.amountMinor, currencyCode: settlement.currencyCode, from: settlement.from, to: settlement.to)
        )
    }

    static func reminder(_ reminder: Reminder, billTitle: String? = nil) -> SquabbleActivity {
        if reminder.claimNudge != nil {
            return SquabbleActivity(kind: .claimsNudged, by: reminder.createdBy, id: reminder.id, text: billTitle)
        }
        return SquabbleActivity(kind: .reminderSent, by: reminder.createdBy, id: reminder.id, text: reminder.to)
    }
}

nonisolated extension SquabbleActivity {
    enum Field {
        static let kind = "kind"
        static let by = "by"
        static let id = "id"
        static let text = "text"
        static let amountMinor = "amountMinor"
        static let currency = "currency"
        static let from = "from"
        static let to = "to"
        static let shares = "shares"
    }

    /// A kind this app doesn't know yet reads as nothing, so the row falls back to its
    /// placeholder rather than guessing.
    init?(firestoreData data: [String: Any]) {
        guard let kind = (data[Field.kind] as? String).flatMap(Kind.init(rawValue:)),
              let by = data[Field.by] as? String,
              let id = data[Field.id] as? String
        else { return nil }
        var money: Amount?
        if let amount = data[Field.amountMinor] as? Int64, let currency = data[Field.currency] as? String,
           let from = data[Field.from] as? String {
            money = Amount(
                amountMinor: amount, currencyCode: currency, from: from,
                to: data[Field.to] as? String, shares: data[Field.shares] as? [String: Int64]
            )
        }
        self.init(kind: kind, by: by, id: id, text: data[Field.text] as? String, money: money)
    }

    var firestoreData: [String: Any] {
        var data: [String: Any] = [Field.kind: kind.rawValue, Field.by: by, Field.id: id]
        if let text { data[Field.text] = text }
        if let money {
            data[Field.amountMinor] = money.amountMinor
            data[Field.currency] = money.currencyCode
            data[Field.from] = money.from
            if let to = money.to { data[Field.to] = to }
            if let shares = money.shares { data[Field.shares] = shares }
        }
        return data
    }
}
