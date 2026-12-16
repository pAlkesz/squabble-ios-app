import SwiftUI

/// An Objection! duel as a chat card, laid out like a reminder's: the pill, who objects to which
/// bill, the two players face to face, where it stands, and once decided the hands played and
/// the verdict's stamp. Shared by the chat's `ChatCardRow` and the copy the long-press menu lifts.
struct DuelBubble: View {
    let duel: Duel
    let group: SquabbleGroup
    let myUID: String?
    let hasTail: Bool
    /// The bill, while it's loaded: a deleted one cancels the duel.
    var bill: Bill?

    /// It was seen open, so a verdict now arrives while the chat is open and the stamp lands.
    @State private var wasOpen = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            pill
            Text(verbatim: DuelText.headline(duel, in: group, me: myUID))
                .font(.headline)
                .multilineTextAlignment(.leading)
            players
            if let last = duel.revealed.last, status == .decided {
                hands(last)
            }
            if status == .decided {
                DuelVerdictStamp(duel: duel, animatesIn: wasOpen)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
            }
            HStack(alignment: .bottom) {
                Text(verbatim: DuelText.state(duel, bill: bill, in: group, me: myUID))
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.75))
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 16)
                Text(verbatim: (duel.createdAt ?? .now).formatted(date: .omitted, time: .shortened))
                    .font(ChatBubble.timeFont)
                    .foregroundStyle(.white.opacity(0.6))
            }
        }
        .foregroundStyle(.white)
        .padding(ChatBubble.contentInsets)
        .frame(minWidth: 220, alignment: .leading)
        .background(.white.opacity(ChatBubble.fill(isMine: isMine)), in: shape)
        .contentShape(shape)
        .accessibilityElement(children: .combine)
        .onAppear { if status == .open { wasOpen = true } }
    }

    private var status: Duel.Status { duel.status(bill: bill, in: group) }

    private var pill: some View {
        HStack(spacing: 6) {
            Image(systemName: "hammer.fill")
                .foregroundStyle(Color.onboardingAmber)
                .accessibilityHidden(true)
            Text(verbatim: DuelText.pill)
        }
        .font(.footnote.weight(.semibold))
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(.white.opacity(0.12), in: .capsule)
        // Like the bill's chip: closer to the corner than the text.
        .padding(.leading, -4)
    }

    private var players: some View {
        HStack(spacing: 10) {
            AvatarView(BillText.avatar(of: duel.challengerID, in: group), size: 28)
            Text("vs", comment: "Objection! duel: between the two players' avatars.")
                .font(.caption.weight(.heavy))
                .foregroundStyle(.white.opacity(0.6))
            AvatarView(BillText.avatar(of: duel.defenderID, in: group), size: 28)
        }
        .accessibilityElement()
        .accessibilityLabel(Text(verbatim: DuelText.players(duel, in: group, me: myUID)))
    }

    /// The deciding round's hands, challenger first.
    private func hands(_ round: Duel.Round) -> some View {
        HStack(spacing: 8) {
            Text(verbatim: round.challenger.emoji)
            Text("vs", comment: "Objection! duel: between the two players' avatars.")
                .font(.caption.weight(.heavy))
                .foregroundStyle(.white.opacity(0.6))
            Text(verbatim: round.defender.emoji)
        }
        .font(.title)
        .accessibilityElement()
        .accessibilityLabel(Text(
            "\(round.challenger.name) against \(round.defender.name)",
            comment: "Objection! duel: VoiceOver label of the deciding round's hands; the challenger's, then the payer's."
        ))
    }

    var shape: ChatBubbleShape {
        ChatBubbleShape(tail: hasTail ? (isMine ? .trailing : .leading) : .none)
    }

    private var isMine: Bool { duel.challengerID == myUID }
}
