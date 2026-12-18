import SwiftUI

/// Objecting to a bill and playing the quiz that follows (docs/specs/games.md): a briefing,
/// then three questions one at a time against the server's clock, then the wait and the
/// verdict. Read by id from the chat, so the other player's progress and the verdict show while
/// it's open. Nothing exists until the first question is asked, so closing the briefing costs
/// nothing.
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
    /// The duel once there is one: the target's, or the one objecting just made.
    @State private var madeDuelID: String?
    @State private var question: DuelQuestion?
    @State private var feedback: DuelQuizView.Feedback?
    @State private var isBusy = false
    @State private var failure: DuelError?

    var body: some View {
        NavigationStack {
            Group {
                if let question {
                    DuelQuizView(question: question, feedback: feedback, isBusy: isBusy) { choice in
                        answer(choice)
                    }
                } else {
                    overview
                }
            }
            .foregroundStyle(.white)
            .navigationTitle(Text(verbatim: DuelText.title))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                // Mid-question the clock is running: no way out but answering.
                if question == nil {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(role: .close) { dismiss() }
                    }
                }
            }
        }
        .tint(.white)
        .presentationDetents([.large])
        .interactiveDismissDisabled(question != nil)
        .alert(
            Text(verbatim: DuelText.title),
            isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } }),
            presenting: failure
        ) { _ in
            Button(role: .cancel) {} label: { Text("OK", comment: "Alert dismiss button.") }
        } message: { failure in
            Text(verbatim: failure.errorDescription ?? "")
        }
        .task(id: duel?.status == .decided) { markSeen() }
    }

    private var duelID: String? {
        if case .duel(let id) = target { return id }
        return madeDuelID
    }

    private var duel: Duel? {
        duelID.flatMap(chat.duel(id:))
    }

    private var bill: Bill? {
        switch target {
        case .object(let billID): chat.bill(id: billID)
        case .duel: duel.flatMap { chat.bill(id: $0.billID) }
        }
    }

    private static var language: String {
        AppLanguage.current == "hu" ? "hu" : "en"
    }

    // MARK: - Overview

    private var overview: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header
                if let duel {
                    duelContent(duel)
                } else if madeDuelID == nil, let bill {
                    briefing(bill)
                }
            }
            .padding(16)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollEdgeEffectStyle(.soft, for: .top)
    }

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

    @ViewBuilder
    private func briefing(_ bill: Bill) -> some View {
        Text(
            "Make your case against \(BillText.nameInPhrase(of: bill.paidBy, in: group, me: uid)): three questions, 20 seconds each. They get the same three. Win or lose, the bill stays exactly as it is. This is about pride.",
            comment: "Objection! sheet: what objecting means; the bill's payer."
        )
        .foregroundStyle(.white.opacity(0.8))
        Text("The clock starts as soon as you do, and doesn't stop if you leave.", comment: "Objection! sheet: warning under the briefing.")
            .font(.footnote)
            .foregroundStyle(.white.opacity(0.6))
        primaryButton(Text("Make your case", comment: "Objection! sheet: starts the challenger's quiz.")) {
            object(to: bill)
        }
    }

    @ViewBuilder
    private func duelContent(_ duel: Duel) -> some View {
        HStack(spacing: 12) {
            player(duel.challengerID, in: duel)
            Text("vs", comment: "Objection! duel: between the two players' avatars.")
                .font(.headline.weight(.heavy))
                .foregroundStyle(.white.opacity(0.6))
            player(duel.defenderID, in: duel)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)

        let status = duel.status(bill: bill, in: group)
        if status == .decided {
            DuelVerdictStamp(duel: duel, animatesIn: false)
                .frame(maxWidth: .infinity)
        }
        Text(verbatim: DuelText.state(duel, bill: bill, in: group, me: uid))
            .foregroundStyle(.white.opacity(0.8))
        if status == .open, duel.awaitsPlay(from: uid) {
            primaryButton(
                duel.defenderID == uid && !duel.hasStarted(uid)
                    ? Text("Take the stand", comment: "Objection! sheet: the payer starts their quiz.")
                    : Text("Carry on", comment: "Objection! sheet: back to a quiz the user left halfway.")
            ) {
                resume(duel)
            }
        }
        if status == .open, duel.canDecline(uid) {
            SquabbleGlassButton(
                title: LocalizedStringResource("Decline to testify", comment: "Objection! sheet: the payer refuses the duel."),
                systemImage: "hand.raised.slash",
                isLoading: isBusy
            ) {
                end { () async throws(DuelError) in try await chat.decline(duel) }
            }
        }
        if status == .open, duel.canWithdraw(uid) {
            SquabbleGlassButton(
                title: LocalizedStringResource("Withdraw the objection", comment: "Objection! sheet: the challenger takes the objection back."),
                systemImage: "arrow.uturn.backward",
                isLoading: isBusy
            ) {
                end { () async throws(DuelError) in try await chat.withdraw(duel) }
            }
        }
        if status == .decided, let reveal = duel.reveal {
            DuelReviewView(duel: duel, reveal: reveal, group: group, uid: uid, language: Self.language)
        }
    }

    /// The white capsule, with a spinner in place of its title while a call is out.
    private func primaryButton(_ title: Text, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            ZStack {
                title.opacity(isBusy ? 0 : 1)
                if isBusy { ProgressView().tint(Color.backdropDeep) }
            }
        }
        .buttonStyle(.squabblePrimary)
        .disabled(isBusy)
    }

    private func player(_ player: String, in duel: Duel) -> some View {
        VStack(spacing: 6) {
            AvatarView(BillText.avatar(of: player, in: group), size: 56)
            Text(verbatim: BillText.name(of: player, in: group, me: uid))
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
            Group {
                if let score = duel.reveal?.scores[player] {
                    Text(verbatim: DuelText.score(score))
                } else if duel.status == .open {
                    Text("\(min(duel.asked(player), Duel.questionCount)) of \(Duel.questionCount) asked", comment: "Objection! sheet: under a player during the duel; how many of their questions they've been asked, never how they did.")
                }
            }
            .font(.caption.monospacedDigit())
            .foregroundStyle(.white.opacity(0.6))
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Playing

    private func object(to bill: Bill) {
        run { () async throws(DuelError) in
            let (duelID, first) = try await chat.object(to: bill, language: Self.language)
            madeDuelID = duelID
            show(first)
        }
    }

    private func resume(_ duel: Duel) {
        run { () async throws(DuelError) in
            if let next = try await chat.nextQuestion(inDuel: duel.id, language: Self.language) {
                show(next)
            } else {
                question = nil
            }
        }
    }

    private func show(_ next: DuelQuestion) {
        feedback = nil
        question = next
    }

    private func answer(_ choice: Int?) {
        guard let duelID, feedback == nil, !isBusy else { return }
        run { () async throws(DuelError) in
            let result = try await chat.answer(choice, in: duelID)
            feedback = DuelQuizView.Feedback(choice: choice, result: result)
            try? await Task.sleep(for: .seconds(1.6))
            if result.isFinished {
                question = nil
                feedback = nil
            } else if let next = try await chat.nextQuestion(inDuel: duelID, language: Self.language) {
                show(next)
            } else {
                question = nil
            }
        }
    }

    private func run(_ call: @escaping () async throws(DuelError) -> Void) {
        isBusy = true
        Task {
            defer { isBusy = false }
            do throws(DuelError) {
                try await call()
            } catch {
                question = nil
                feedback = nil
                failure = error
            }
        }
    }

    private func end(_ call: @escaping () async throws(DuelError) -> Void) {
        run(call)
    }

    private func markSeen() {
        guard let duel, duel.hasUnseenVerdict(for: uid) else { return }
        chat.markVerdictSeen(duel, by: uid)
    }
}
