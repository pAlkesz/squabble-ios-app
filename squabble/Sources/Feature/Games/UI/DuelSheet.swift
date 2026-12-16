import SwiftUI

/// Objecting to a bill, and playing the duel that follows (docs/specs/games.md): pick a hand to
/// object, then each round's hand, decline or withdraw while that's still allowed. Read by id from
/// the chat, so the other player's move and the verdict show while it's open.
struct DuelSheet: View {
    enum Target: Identifiable, Hashable {
        /// Objecting to this bill: no duel yet.
        case object(billID: String)
        case duel(id: String)

        var id: String {
            switch self {
            case .object(let billID): "object-\(billID)"
            case .duel(let id): id
            }
        }
    }

    let target: Target
    let chat: ChatStore
    let group: SquabbleGroup
    let uid: String

    @Environment(\.dismiss) private var dismiss
    @State private var sending: DuelMove?
    @State private var isEnding = false
    @State private var failure: DuelError?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    header
                    content
                }
                .padding(16)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollEdgeEffectStyle(.soft, for: .top)
            .foregroundStyle(.white)
            .navigationTitle(Text(verbatim: DuelText.pill))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { dismiss() }
                }
            }
        }
        .tint(.white)
        .presentationDetents([.medium, .large])
        .alert(
            Text("Objection!", comment: "Objection! duel: the pill on a duel in the chat, and the duel sheet's title."),
            isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } }),
            presenting: failure
        ) { _ in
            Button(role: .cancel) {} label: { Text("OK", comment: "Alert dismiss button.") }
        } message: { failure in
            Text(verbatim: failure.errorDescription ?? "")
        }
    }

    private var duel: Duel? {
        if case .duel(let id) = target { chat.duel(id: id) } else { nil }
    }

    private var bill: Bill? {
        switch target {
        case .object(let billID): chat.bill(id: billID)
        case .duel: duel.flatMap { chat.bill(id: $0.billID) }
        }
    }

    // MARK: - Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let duel {
                Text(verbatim: DuelText.headline(duel, in: group, me: uid))
                    .font(.title2.bold())
            } else if let bill {
                Text("Object to “\(bill.title)”?", comment: "Objection! sheet: title before objecting to a bill; its title.")
                    .font(.title2.bold())
            }
            if let bill {
                Text(verbatim: bill.total.formatted() + " · " + BillText.name(of: bill.paidBy, in: group, me: uid))
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.6))
            }
        }
    }

    // MARK: - Content

    @ViewBuilder
    private var content: some View {
        if let duel {
            duelContent(duel)
        } else if let bill {
            Text(
                "Challenge \(BillText.nameInPhrase(of: bill.paidBy, in: group, me: uid)) to rock-paper-scissors. Win or lose, the bill stays exactly as it is: this is about pride.",
                comment: "Objection! sheet: what objecting means; the bill's payer."
            )
            .foregroundStyle(.white.opacity(0.8))
            handPicker { (move: DuelMove) async throws(DuelError) in
                try await chat.object(to: bill, with: move)
                dismiss()
            }
        }
    }

    @ViewBuilder
    private func duelContent(_ duel: Duel) -> some View {
        HStack(spacing: 12) {
            player(duel.challengerID)
            Text("vs", comment: "Objection! duel: between the two players' avatars.")
                .font(.headline.weight(.heavy))
                .foregroundStyle(.white.opacity(0.6))
            player(duel.defenderID)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)

        if !duel.revealed.isEmpty {
            rounds(duel)
        }
        let status = duel.status(bill: bill, in: group)
        if status == .decided {
            DuelVerdictStamp(duel: duel, animatesIn: false)
                .frame(maxWidth: .infinity)
        }
        Text(verbatim: DuelText.state(duel, bill: bill, in: group, me: uid))
            .foregroundStyle(.white.opacity(0.8))
        if status == .open, duel.awaitsMove(from: uid) {
            handPicker { (move: DuelMove) async throws(DuelError) in
                try await chat.play(move, in: duel)
            }
        }
        if status == .open, duel.canDecline(uid) {
            SquabbleGlassButton(
                title: LocalizedStringResource("Decline to testify", comment: "Objection! sheet: the payer refuses the duel."),
                systemImage: "hand.raised.slash",
                isLoading: isEnding
            ) {
                end { () async throws(DuelError) in try await chat.decline(duel) }
            }
        }
        if status == .open, duel.canWithdraw(uid) {
            SquabbleGlassButton(
                title: LocalizedStringResource("Withdraw the objection", comment: "Objection! sheet: the challenger takes the objection back."),
                systemImage: "arrow.uturn.backward",
                isLoading: isEnding
            ) {
                end { () async throws(DuelError) in try await chat.withdraw(duel) }
            }
        }
    }

    private func player(_ uid: String) -> some View {
        VStack(spacing: 6) {
            AvatarView(BillText.avatar(of: uid, in: group), size: 56)
            Text(verbatim: BillText.name(of: uid, in: group, me: self.uid))
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
    }

    private func rounds(_ duel: Duel) -> some View {
        VStack(spacing: 0) {
            ForEach(duel.revealed, id: \.round) { round in
                HStack {
                    Text("Round \(round.round)", comment: "Objection! sheet: a round played; its number.")
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                    Text(verbatim: round.challenger.emoji + "  " + round.defender.emoji)
                        .font(.title2)
                        .accessibilityLabel(Text(
                            "\(round.challenger.name) against \(round.defender.name)",
                            comment: "Objection! duel: VoiceOver label of the deciding round's hands; the challenger's, then the payer's."
                        ))
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
            }
        }
        .background(.white.opacity(0.08), in: .rect(cornerRadius: SquabbleMetrics.cornerRadius))
    }

    /// Three big hands; tapping one sends it.
    private func handPicker(_ send: @escaping (DuelMove) async throws(DuelError) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SquabbleSectionHeader(Text("Pick your hand", comment: "Objection! sheet: heading over rock, paper and scissors."))
            HStack(spacing: 10) {
                ForEach(DuelMove.allCases, id: \.self) { move in
                    Button {
                        play(move, send)
                    } label: {
                        VStack(spacing: 6) {
                            if sending == move {
                                ProgressView().tint(.white).frame(height: 44)
                            } else {
                                Text(verbatim: move.emoji).font(.system(size: 40))
                            }
                            Text(verbatim: move.name)
                                .font(.subheadline.weight(.semibold))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(.white.opacity(0.1), in: .rect(cornerRadius: SquabbleMetrics.cornerRadius))
                        .contentShape(.rect(cornerRadius: SquabbleMetrics.cornerRadius))
                    }
                    .buttonStyle(.plain)
                    .disabled(sending != nil || isEnding)
                }
            }
            Text("Sealed until both hands are in. No peeking.", comment: "Objection! sheet: under the hands; the other player can't see the move.")
                .font(.footnote)
                .foregroundStyle(.white.opacity(0.6))
        }
        .sensoryFeedback(.selection, trigger: sending) { _, new in new != nil }
    }

    private func play(_ move: DuelMove, _ send: @escaping (DuelMove) async throws(DuelError) -> Void) {
        sending = move
        Task {
            defer { sending = nil }
            do throws(DuelError) {
                try await send(move)
            } catch {
                failure = error
            }
        }
    }

    private func end(_ call: @escaping () async throws(DuelError) -> Void) {
        isEnding = true
        Task {
            defer { isEnding = false }
            do throws(DuelError) {
                try await call()
            } catch {
                failure = error
            }
        }
    }
}
