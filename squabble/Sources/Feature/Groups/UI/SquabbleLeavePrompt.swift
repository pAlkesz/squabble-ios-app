import SwiftUI

/// What the leave confirmation says, from the info page and the members page alike.
enum SquabbleLeavePrompt {
    static func title(_ group: SquabbleGroup, me: String?) -> Text {
        group.memberIds == [me]
            ? Text("Leave and delete “\(group.name)”?", comment: "Leave prompt when the user is the last member; the squabble's name.")
            : Text("Leave “\(group.name)”?", comment: "Leave prompt: title; the squabble's name.")
    }

    static var buttonLabel: Text {
        Text("Leave", comment: "Leave prompt: the button that leaves.")
    }

    static func message(_ group: SquabbleGroup, me: String?) -> String {
        if group.memberIds == [me] {
            return String(localized: "You're the last one here, so the squabble and everything in it goes with you.", comment: "Leave prompt when the user is the last member.")
        }
        let base = String(localized: "It disappears from your list. Its bills stay as they are.", comment: "Leave prompt: what leaving does.")
        if group.createdBy == me, let me, let successor = group.successor(to: me) {
            let name = BillText.name(of: successor, in: group)
            return base + "\n\n" + String(localized: "\(name) takes over running it.", comment: "Leave prompt, for the creator: who becomes the creator; their name.")
        }
        return base
    }
}
