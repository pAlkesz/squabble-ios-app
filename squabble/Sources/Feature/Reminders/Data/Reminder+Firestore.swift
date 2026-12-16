import Foundation

/// Mapping to and from `groups/{gid}/reminders/{id}`, free of Firebase types; the adapter
/// converts timestamps and adds server ones.
nonisolated extension Reminder {
    enum Field {
        static let to = "to"
        static let amountMinor = "amountMinor"
        static let currency = "currency"
        static let level = "level"
        static let createdBy = "createdBy"
        static let createdAt = "createdAt"
        static let reactions = "reactions"
        static let kind = "kind"
        static let billID = "billId"
        static let toIDs = "toIds"
    }

    init?(id: String, firestoreData data: [String: Any], isPending: Bool = false) {
        if data[Field.kind] as? String == "claims" {
            guard let billID = data[Field.billID] as? String,
                  let people = data[Field.toIDs] as? [String],
                  let createdBy = data[Field.createdBy] as? String
            else { return nil }
            self = .claims(id: id, billID: billID, people: people, by: createdBy)
            createdAt = data[Field.createdAt] as? Date
            reactions = (data[Field.reactions] as? [String: Any] ?? [:]).compactMapValues { $0 as? String }
            self.isPending = isPending
            return
        }
        guard let to = data[Field.to] as? String,
              let amount = data[Field.amountMinor] as? Int64,
              let currency = data[Field.currency] as? String,
              let level = data[Field.level] as? Int,
              let createdBy = data[Field.createdBy] as? String
        else { return nil }
        self.init(
            id: id,
            to: to,
            amountMinor: amount,
            currencyCode: currency,
            level: min(max(level, 0), Self.maxLevel),
            createdBy: createdBy,
            createdAt: data[Field.createdAt] as? Date,
            reactions: (data[Field.reactions] as? [String: Any] ?? [:]).compactMapValues { $0 as? String },
            isPending: isPending
        )
    }

    /// Everything but the server's timestamp, which the adapter adds.
    var firestoreData: [String: Any] {
        if let claimNudge {
            return [
                Field.kind: "claims",
                Field.billID: claimNudge.billID,
                Field.toIDs: claimNudge.people,
                Field.createdBy: createdBy,
            ]
        }
        return [
            Field.to: to,
            Field.amountMinor: amountMinor,
            Field.currency: currencyCode,
            Field.level: level,
            Field.createdBy: createdBy,
        ]
    }
}
