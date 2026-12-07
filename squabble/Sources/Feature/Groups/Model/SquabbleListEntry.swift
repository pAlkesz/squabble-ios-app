import Foundation

/// A row in the full squabbles list: a squabble, or an invitation to one, ordered together in
/// time like a chat app's inbox (docs/specs/groups.md, "Where invitations show").
nonisolated enum SquabbleListEntry: Identifiable, Equatable, Sendable {
    case group(SquabbleGroup)
    case invitation(SquabbleInvitation)

    var id: String {
        switch self {
        case .group(let group): "group-\(group.id)"
        case .invitation(let invitation): "invitation-\(invitation.id)"
        }
    }

    /// A squabble's last activity, an invitation's arrival; none yet means only just now.
    var date: Date {
        switch self {
        case .group(let group): group.updatedAt ?? .distantFuture
        case .invitation(let invitation): invitation.invitedAt ?? .distantFuture
        }
    }

    private var name: String {
        switch self {
        case .group(let group): group.name
        case .invitation(let invitation): invitation.name
        }
    }

    /// Newest first. An invitation to a squabble the user is already in (joined, its
    /// invitation not yet gone) is left out.
    static func merging(_ groups: [SquabbleGroup], _ invitations: [SquabbleInvitation]) -> [SquabbleListEntry] {
        let joined = Set(groups.map(\.id))
        let entries = groups.map(Self.group) + invitations.filter { !joined.contains($0.id) }.map(Self.invitation)
        return entries.sorted { lhs, rhs in
            if lhs.date != rhs.date { return lhs.date > rhs.date }
            return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
        }
    }
}
