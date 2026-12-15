import Foundation

/// Mapping to and from `groups/{gid}/bills/{id}`, free of Firebase types; the adapter converts
/// timestamps and adds server ones.
nonisolated extension Bill {
    enum Field {
        static let title = "title"
        static let date = "date"
        static let currency = "currency"
        static let totalMinor = "totalMinor"
        static let paidBy = "paidBy"
        static let split = "split"
        static let weights = "weights"
        static let items = "items"
        static let frozen = "frozen"
        static let shares = "shares"
        static let createdBy = "createdBy"
        static let createdAt = "createdAt"
        static let updatedBy = "updatedBy"
        static let updatedAt = "updatedAt"
        static let deletedAt = "deletedAt"
        /// Never written with the rest: each member sets only their own, on its own.
        static let reactions = "reactions"
        /// Written only by the server.
        static let chapter = "chapter"
    }

    init?(id: String, firestoreData data: [String: Any], isPending: Bool = false) {
        guard let title = data[Field.title] as? String,
              let date = (data[Field.date] as? String).flatMap(CalendarDay.init(rawValue:)),
              let currency = data[Field.currency] as? String,
              let total = data[Field.totalMinor] as? Int64,
              let paidBy = data[Field.paidBy] as? String,
              let shares = data[Field.shares] as? [String: Int64],
              let createdBy = data[Field.createdBy] as? String
        else { return nil }
        self.init(
            id: id,
            title: title,
            date: date,
            currencyCode: currency,
            totalMinor: total,
            paidBy: paidBy,
            // A split from a newer version still has its shares, so it edits as amounts.
            split: (data[Field.split] as? String).flatMap(Split.init(rawValue:)) ?? .exactly,
            weights: data[Field.weights] as? [String: Int64],
            items: Self.items(from: data[Field.items]),
            shares: shares,
            conversion: Self.conversion(from: data[Field.frozen]),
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

    private static func items(from value: Any?) -> [BillItem] {
        guard let list = value as? [[String: Any]] else { return [] }
        return list.compactMap { item in
            guard let id = item["id"] as? String,
                  let name = item["name"] as? String,
                  let amount = item["amountMinor"] as? Int64,
                  let sharedBy = item["sharedBy"] as? [String]
            else { return nil }
            return BillItem(
                id: id,
                name: name,
                amountMinor: amount,
                sharedBy: Set(sharedBy),
                line: item["line"] as? String,
                translations: (item["translations"] as? [String: Any] ?? [:]).compactMapValues { $0 as? String },
                language: item["language"] as? String,
                category: (item["category"] as? String).flatMap(ItemCategory.init(rawValue:))
            )
        }
    }

    private static func conversion(from value: Any?) -> Conversion? {
        guard let frozen = value as? [String: Any],
              let currency = frozen["currency"] as? String,
              let total = frozen["totalMinor"] as? Int64,
              let shares = frozen["shares"] as? [String: Int64]
        else { return nil }
        return Conversion(currencyCode: currency, totalMinor: total, shares: shares)
    }

    /// What an edit may change; who added it and when stay. Without `weights` or `items`,
    /// the adapter removes any stored ones.
    var editableFirestoreData: [String: Any] {
        var data: [String: Any] = [
            Field.title: title,
            Field.date: date.rawValue,
            Field.currency: currencyCode,
            Field.totalMinor: totalMinor,
            Field.paidBy: paidBy,
            Field.split: split.rawValue,
            Field.shares: shares,
            Field.updatedBy: updatedBy,
        ]
        if let weights { data[Field.weights] = weights }
        if !items.isEmpty {
            data[Field.items] = items.map { item in
                var entry: [String: Any] = [
                    "id": item.id,
                    "name": item.name,
                    "amountMinor": item.amountMinor,
                    "sharedBy": item.sharedBy.sorted(),
                ]
                if let line = item.line { entry["line"] = line }
                if !item.translations.isEmpty { entry["translations"] = item.translations }
                if let language = item.language { entry["language"] = language }
                if let category = item.category { entry["category"] = category.rawValue }
                return entry
            }
        }
        return data
    }

    var firestoreData: [String: Any] {
        editableFirestoreData.merging([Field.createdBy: createdBy]) { $1 }
    }
}
