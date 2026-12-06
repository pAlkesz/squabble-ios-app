import Foundation

/// A squabble: the people who share bills, and the currency their balances are shown in.
/// Called a group in code and in Firestore (`groups/{id}`), a squabble in the UI.
/// See docs/specs/groups.md.
nonisolated struct SquabbleGroup: Identifiable, Equatable, Sendable {
    static let maxNameLength = 50
    /// Every member lives in the group document, which keeps it small and the rules cheap.
    static let maxMembers = 50

    let id: String
    var name: String
    /// ISO 4217. The currency balances are shown and settled in; bills keep their own.
    var currencyCode: String
    /// Squabbles saved before pictures existed read as `SquabbleImage.default(for:)`.
    var image: SquabbleImage = .artwork(.trio, .mint)
    /// Holds the creator's powers (archive, delete, remove members). Passes to the
    /// earliest-joined member when the creator goes.
    var createdBy: String
    var createdAt: Date?
    var updatedAt: Date?
    var archivedAt: Date?
    /// Current members, in the order they joined; drives the rules and the home query.
    var memberIds: [String]
    /// Current, former and deleted members, by uid.
    var members: [String: GroupMember]
    /// Open invitations, by uid; written only by the server (`addMember`).
    var invited: [String: InvitedPerson] = [:]
    /// Minted by the server when the squabble reaches it; see `InviteLink`.
    var inviteCode: String?
    /// Minor units of `currencyCode` by uid, kept by the server; zeros are left out. Nil until
    /// the squabble's first bill.
    var balances: [String: Int64]?
    /// Who paid or shares a bill that counts, kept by the server with the balances. Nil for
    /// squabbles whose balances predate it.
    var involvedIDs: Set<String>?
    /// Nil until the first message or bill, and for squabbles from before it was kept.
    var lastActivity: SquabbleActivity?
    /// Kept by the server with the balances; nil for squabbles it hasn't recounted since.
    var totals: SquabbleTotals?
    /// Moves on when a currency change closes the books; bills and payments of earlier
    /// chapters are read-only history.
    var chapter = 0
    /// Only just created here: until the server has it, its chat and bills are refused.
    var isAwaitingServer = false

    func balance(of uid: String) -> Money {
        Money(minorUnits: balances?[uid] ?? 0, currencyCode: currencyCode)
    }

    /// Whether the user has a balance to speak of, so that zero means settled up rather than
    /// not in any bill. Squabbles from before the server kept track count everyone once there
    /// are bills.
    func isInvolved(_ uid: String) -> Bool {
        guard balances != nil else { return false }
        return involvedIDs?.contains(uid) ?? true
    }

    var isArchived: Bool { archivedAt != nil }

    /// An entry stamped with an earlier chapter; unstamped ones are in the current one.
    func isClosed(chapter entryChapter: Int?) -> Bool {
        (entryChapter ?? chapter) < chapter
    }

    func isMember(_ uid: String) -> Bool {
        memberIds.contains(uid)
    }

    /// Open invitations, oldest first.
    var invitedPeople: [InvitedPerson] {
        invited.values.sorted { ($0.invitedAt ?? .distantFuture) < ($1.invitedAt ?? .distantFuture) }
    }

    /// Members and open invitations alike take a place (`addMember` counts both).
    var isFull: Bool {
        memberIds.count + invited.count >= Self.maxMembers
    }

    /// Who takes over when `uid`, the creator, goes: the earliest to join of those who stay,
    /// in `memberIds` order on a tie (as `deleteUserData` picks). Nil if nobody stays.
    func successor(to uid: String) -> String? {
        let remaining = memberIds.filter { $0 != uid }
        let joined = { (id: String) in members[id]?.joinedAt ?? .distantFuture }
        return remaining.enumerated()
            .min { lhs, rhs in
                joined(lhs.element) != joined(rhs.element)
                    ? joined(lhs.element) < joined(rhs.element)
                    : lhs.offset < rhs.offset
            }?
            .element
    }

    /// Whether everyone's balance is exactly zero, as a currency change with payments needs.
    var isEveryoneSettled: Bool {
        (balances ?? [:]).values.allSatisfy { $0 == 0 }
    }

    /// Current members in the order they joined. A member whose entry is missing or
    /// unreadable is left out rather than shown blank.
    var currentMembers: [GroupMember] {
        memberIds.compactMap { members[$0] }
    }

    /// Trims the name and rejects anything empty or too long for a row on home.
    static func validName(_ input: String) -> String? {
        let name = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, name.count <= maxNameLength else { return nil }
        return name
    }
}
