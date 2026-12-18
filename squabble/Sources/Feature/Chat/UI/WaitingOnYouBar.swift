import SwiftUI

/// The strip above the composer pointing at what waits on the reader (`WaitingOnYou`): the
/// first thing, "+2" for the rest as a menu, and a ✕ only for a verdict.
struct WaitingOnYouBar: View {
    let items: [WaitingOnYou.Item]
    let group: SquabbleGroup
    let uid: String
    let onOpen: (WaitingOnYou.Item) -> Void
    let onDismiss: (WaitingOnYou.Item) -> Void

    var body: some View {
        if let first = items.first {
            HStack(spacing: 10) {
                Button {
                    onOpen(first)
                } label: {
                    HStack(spacing: 10) {
                        Self.image(for: first)
                            .font(.footnote.weight(.bold))
                            .foregroundStyle(Color.nudge)
                        Text(verbatim: Self.title(for: first, in: group, me: uid))
                            .font(.footnote.weight(.semibold))
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                if items.count > 1 {
                    Menu {
                        ForEach(items) { item in
                            Button {
                                onOpen(item)
                            } label: {
                                Label { Text(verbatim: Self.title(for: item, in: group, me: uid)) } icon: { Self.image(for: item) }
                            }
                        }
                    } label: {
                        Text(verbatim: "+\(items.count - 1)")
                            .font(.footnote.weight(.bold).monospacedDigit())
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(.white.opacity(0.15), in: .capsule)
                    }
                    .accessibilityLabel(Text("\(items.count - 1) more waiting on you", comment: "Chat: VoiceOver label of the count beside the waiting-on-you bar; how many more things there are."))
                }
                if first.isDismissable {
                    Button {
                        onDismiss(first)
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.white.opacity(0.6))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("Dismiss", comment: "Chat: VoiceOver label of the ✕ on the waiting-on-you bar."))
                }
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .glassEffect(.regular, in: .rect(cornerRadius: SquabbleMetrics.bubbleCornerRadius))
        }
    }

    static func image(for item: WaitingOnYou.Item) -> Image {
        switch item {
        case .duelMove, .verdict: Image(.crossedSwords)
        case .claims: Image(systemName: "hand.point.up.left.fill")
        }
    }

    static func title(for item: WaitingOnYou.Item, in group: SquabbleGroup, me: String) -> String {
        switch item {
        case .duelMove(let duel):
            if duel.challengerID == me {
                return String(localized: "Finish your challenge on “\(duel.billTitle)”", comment: "Chat: waiting-on-you bar, the user challenged and has questions left; the bill's title.")
            }
            if duel.hasStarted(me) {
                return String(localized: "Finish your defence on “\(duel.billTitle)”", comment: "Chat: waiting-on-you bar, the payer started their quiz and has questions left; the bill's title.")
            }
            return String(
                localized: "\(BillText.name(of: duel.challengerID, in: group)) challenges “\(duel.billTitle)” · Your move",
                comment: "Chat: waiting-on-you bar, someone challenged the user's bill; their name, then the bill's title."
            )
        case .verdict(let duel):
            return String(localized: "The duel over “\(duel.billTitle)” is over", comment: "Chat: waiting-on-you bar, a duel the user played was decided; the bill's title.")
        case .claims(let bill):
            return String(localized: "Pick what you had in “\(bill.title)”", comment: "Chat: waiting-on-you bar, an open bill the user hasn't claimed from; its title.")
        }
    }
}
