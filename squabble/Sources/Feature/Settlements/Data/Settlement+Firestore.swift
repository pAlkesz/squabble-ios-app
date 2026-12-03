import Foundation

/// Mapping to and from `groups/{gid}/settlements/{id}`, free of Firebase types; the adapter
/// converts timestamps and adds server ones.
nonisolated extension Settlement {
    enum Field {
        static let from = "from"
        static let to = "to"
        static let amountMinor = "amountMinor"
        static let currency = "currency"
        static let date = "date"
        static let createdBy = "createdBy"
        static let createdAt = "createdAt"
        static let updatedBy = "updatedBy"
        static let updatedAt = "updatedAt"
        static let deletedAt = "deletedAt"
        static let reactions = "reactions"
        /// Written only by the server.
        static let chapter = "chapter"
    }

    init?(id: String, firestoreData data: [String: Any], isPending: Bool = false) {
        guard let from = data[Field.from] as? String,
              let to = data[Field.to] as? String,
              let amount = data[Field.amountMinor] as? Int64,
              let currency = data[Field.currency] as? String,
              let date = (data[Field.date] as? String).flatMap(CalendarDay.init(rawValue:)),
              let createdBy = data[Field.createdBy] as? String
        else { return nil }
        self.init(
            id: id,
            from: from,
            to: to,
            amountMinor: amount,
            currencyCode: currency,
            date: date,
            createdBy: createdBy,
            createdAt: data[Field.createdAt] as? Date,
            updatedBy: data[Field.updatedBy] as? String ?? createdBy,
            updatedAt: data[Field.updatedAt] as? Date,
            deletedAt: data[Field.deletedAt] as? Date,
            reactions: (data[Field.reactions] as? [String: Any] ?? [:]).compactMapValues { $0 as? String },
            chapter: data[Field.chapter] as? Int,
            isPending: isPending
        )
    }

    /// Everything but the server's timestamps, which the adapter adds.
    var firestoreData: [String: Any] {
        [
            Field.from: from,
            Field.to: to,
            Field.amountMinor: amountMinor,
            Field.currency: currencyCode,
            Field.date: date.rawValue,
            Field.createdBy: createdBy,
            Field.updatedBy: updatedBy,
        ]
    }
}
