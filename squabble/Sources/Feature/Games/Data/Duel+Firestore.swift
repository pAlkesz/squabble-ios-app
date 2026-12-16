import Foundation

/// Mapping from `groups/{gid}/duels/{id}`, free of Firebase types; the adapter converts timestamps.
nonisolated extension Duel {
    enum Field {
        static let billID = "billId"
        static let billTitle = "billTitle"
        static let challengerID = "challengerId"
        static let defenderID = "defenderId"
        static let status = "status"
        static let round = "round"
        static let moved = "moved"
        static let result = "result"
        static let lapsed = "lapsed"
        static let cancelReason = "cancelReason"
        static let revealed = "revealed"
        static let createdAt = "createdAt"
        static let decidedAt = "decidedAt"
        static let expiresAt = "expiresAt"
        static let reactions = "reactions"
    }

    /// Nil for a kind or status this app doesn't know, which the chat then skips.
    init?(id: String, firestoreData data: [String: Any]) {
        guard data["kind"] as? String == "objection",
              let billID = data[Field.billID] as? String,
              let challenger = data[Field.challengerID] as? String,
              let defender = data[Field.defenderID] as? String,
              let status = (data[Field.status] as? String).flatMap(Status.init(rawValue:))
        else { return nil }
        let revealed = (data[Field.revealed] as? [[String: Any]] ?? []).compactMap { entry -> Round? in
            guard let round = entry["round"] as? Int,
                  let challenger = (entry["challenger"] as? String).flatMap(DuelMove.init(rawValue:)),
                  let defender = (entry["defender"] as? String).flatMap(DuelMove.init(rawValue:))
            else { return nil }
            return Round(round: round, challenger: challenger, defender: defender)
        }
        self.init(
            id: id,
            billID: billID,
            billTitle: data[Field.billTitle] as? String ?? "",
            challengerID: challenger,
            defenderID: defender,
            status: status,
            round: min(max(data[Field.round] as? Int ?? 1, 1), Self.maxRounds),
            moved: data[Field.moved] as? [String] ?? [],
            result: (data[Field.result] as? String).flatMap(Result.init(rawValue:)),
            lapsed: data[Field.lapsed] as? Bool ?? false,
            cancelReason: (data[Field.cancelReason] as? String).flatMap(CancelReason.init(rawValue:)),
            revealed: revealed,
            createdAt: data[Field.createdAt] as? Date,
            decidedAt: data[Field.decidedAt] as? Date,
            expiresAt: data[Field.expiresAt] as? Date,
            reactions: (data[Field.reactions] as? [String: Any] ?? [:]).compactMapValues { $0 as? String }
        )
    }
}
