import Foundation

/// What a membership line says, from the reader's side: "You" when it's about them.
nonisolated enum ChatEventText {
    static func text(for event: ChatEvent, by authorID: String, in group: SquabbleGroup, me: String?) -> String {
        let actor = name(of: authorID, in: group, stored: "")
        let subject = name(of: event.subjectID, in: group, stored: event.subjectName)
        let byMe = authorID == me, aboutMe = event.subjectID == me
        switch event.kind {
        case .started:
            if byMe { return String(localized: "You started the squabble. Someone had to.", comment: "Chat line: the first line of a squabble the reader created.") }
            return String(localized: "\(actor) started the squabble. Someone had to.", comment: "Chat line: the first line of a squabble; its creator's name.")
        case .invited:
            if byMe { return String(localized: "You invited \(subject)", comment: "Chat line: the reader invited someone; their name.") }
            if aboutMe { return String(localized: "\(actor) invited you", comment: "Chat line: someone invited the reader; the inviter's name.") }
            return String(localized: "\(actor) invited \(subject)", comment: "Chat line: someone invited someone; the inviter's name, then the invited person's.")
        case .added:
            if byMe { return String(localized: "You added \(subject)", comment: "Chat line: the reader added someone from their People list; their name.") }
            if aboutMe { return String(localized: "\(actor) added you", comment: "Chat line: someone added the reader; their name.") }
            return String(localized: "\(actor) added \(subject)", comment: "Chat line: someone added someone; the adder's name, then the added person's.")
        case .joined:
            if aboutMe { return String(localized: "You joined. Welcome to the mess.", comment: "Chat line: the reader joined the squabble.") }
            return String(localized: "\(subject) joined. Hide your wallets.", comment: "Chat line: someone joined the squabble; their name.")
        case .declined:
            if aboutMe { return String(localized: "You passed on this one", comment: "Chat line: the reader declined the invitation.") }
            return String(localized: "\(subject) passed. Their loss.", comment: "Chat line: someone declined their invitation; their name.")
        case .withdrawn:
            if byMe { return String(localized: "You took back \(subject)'s invitation", comment: "Chat line: the reader withdrew someone's invitation; their name.") }
            if aboutMe { return String(localized: "\(actor) took back your invitation", comment: "Chat line: someone withdrew the reader's invitation; their name.") }
            return String(localized: "\(actor) took back \(subject)'s invitation", comment: "Chat line: someone withdrew someone's invitation; the withdrawer's name, then the invited person's.")
        case .removed:
            if byMe { return String(localized: "You showed \(subject) the door", comment: "Chat line: the reader removed someone from the squabble; their name.") }
            if aboutMe { return String(localized: "\(actor) showed you the door", comment: "Chat line: someone removed the reader from the squabble; their name.") }
            return String(localized: "\(actor) showed \(subject) the door", comment: "Chat line: someone removed someone from the squabble; the remover's name, then the removed person's.")
        case .left:
            if aboutMe { return String(localized: "You left", comment: "Chat line: the reader left the squabble.") }
            return String(localized: "\(subject) left. Right before the bill, probably.", comment: "Chat line: someone left the squabble on their own; their name.")
        case .challenge:
            // What the line says once its duel is loaded is DuelText.line.
            if byMe { return String(localized: "You challenged a bill", comment: "Chat line: the reader started a challenge duel, before the duel itself has loaded.") }
            return String(localized: "\(actor) challenged a bill", comment: "Chat line: someone started a challenge duel, before the duel itself has loaded; their name.")
        }
    }

    /// A challenge draws the app's own crossed swords instead (`ChatEventLine`).
    static func systemImage(for kind: ChatEvent.Kind) -> String {
        switch kind {
        case .started: "flag.fill"
        case .invited: "envelope.fill"
        case .added: "person.badge.plus"
        case .joined: "person.fill.checkmark"
        case .declined: "hand.raised.fill"
        case .withdrawn: "arrow.uturn.backward"
        case .removed: "door.left.hand.open"
        case .left: "figure.walk.departure"
        case .challenge: "figure.fencing"
        }
    }

    /// Their name now if they're in the squabble or invited, else as it was when it happened.
    private static func name(of uid: String, in group: SquabbleGroup, stored: String) -> String {
        let current = group.members[uid].flatMap { $0.isDeleted ? nil : $0.displayName } ?? group.invited[uid]?.displayName
        let name = current ?? stored
        return name.isEmpty
            ? String(localized: "Someone", comment: "Chat line: name of someone no longer around, whose account is gone.")
            : name
    }
}
