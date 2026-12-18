import SwiftUI

/// A squabble, laid out like Revolut's group page: the name and the user's standing in the
/// bar with the picture beside it (which opens the info page), the chat in the middle, and
/// the composer with Add a bill and Settle up at the bottom (docs/specs/chat.md,
/// docs/specs/settlements.md). Before anyone says
/// anything the middle is a "ready" state.
///
/// Opened from an invitation, it's a read-only look inside until the user answers
/// (docs/specs/groups.md, "Opening an invitation"): nothing in the chat responds, the picture
/// opens nothing, and Decline and Join stand in for the composer. Joining turns the same page live.
struct SquabbleView: View {
    let groupID: String
    private let isInvitation: Bool

    @Environment(GroupsStore.self) private var groups
    @Environment(AuthSession.self) private var session
    @Environment(NewSquabbleHandoff.self) private var newSquabble
    @Environment(\.dismiss) private var dismiss
    @State private var chat: ChatStore
    @State private var preview: SquabblePreview?
    @State private var isJoining = false
    /// The invitation being answered: accepting or declining deletes it before the squabble
    /// arrives or the page has gone, and the page keeps showing the squabble in between.
    @State private var answering: SquabbleInvitation?
    @State private var answerFailure: String?
    /// "Zoli wants you in", kept past joining so it can fade out of the bar.
    @State private var invitedByLine: String?
    @State private var isNearTop = false
    @State private var isSettled = true
    @State private var draft = ""
    /// A message or a bill.
    @State private var replyingTo: ChatReply?
    @State private var deleting: ChatMessage?
    /// Bumped to listen to the chat again after it failed.
    @State private var loadAttempt = 0
    @State private var billForm: BillDraft?
    @Namespace private var billFormTransition
    @State private var openBill: OpenBill?
    @State private var openSettlement: OpenMessage?
    @State private var duelSheet: DuelSheet.Target?
    /// A duel to open once the bill's details have gone: two sheets can't swap in one go.
    @State private var pendingDuel: DuelSheet.Target?
    /// "EN GARDE!" is on screen; the quiz opens for this bill when it's gone.
    @State private var slammingChallenge: String?
    @State private var isSettlingUp = false
    @State private var isAddingMembers = false
    /// A payment just brought the user to zero.
    @State private var isShowingSettledStamp = false
    @State private var reactionsOf: OpenMessage?
    @State private var menu: MessageMenu?
    /// Hidden in the list while the menu shows its copy, so only one is ever visible.
    @State private var liftedMessageID: String?
    /// Opened once the details sheet is gone; two sheets can't swap in one go.
    @State private var toast: SquabbleToast?
    /// The loading view was on screen, so the timeline fades in instead of popping up.
    @State private var timelineFadesIn = false
    @State private var isTimelineShown = false
    @State private var scrollPosition = ScrollPosition()
    /// What the timeline held the last time the scroll view laid out, to tell what made its
    /// content grow or shrink.
    @State private var laidOut: TimelineLayout?
    /// When the last older page landed, for `keepReadingPosition`.
    @State private var olderPageLandedAt: Date?
    @FocusState private var isComposing: Bool
    /// The page's bottom safe area: the home indicator, plus the keyboard when it's up.
    @State private var bottomInset: CGFloat = 0
    /// The bottom safe area without the keyboard, as last seen while not typing. A view that
    /// ignores the keyboard still reports it in its insets, so it can't be measured directly.
    @State private var restingBottomInset: CGFloat = 0
    /// While the long-press menu is up over an open keyboard: the bottom safe area as it was.
    /// Opening the menu puts the keyboard away, and following it down moved the pressed message
    /// out from under the menu; the page holds its bottom as it was instead, until the keyboard
    /// is back or the menu has gone.
    @State private var heldBottomInset: CGFloat?
    /// The keyboard was up when the menu opened, so cancelling brings it back.
    @State private var refocusesAfterMenu = false
    /// The bottom safe area at the last tap that put the keyboard away. A tap on a refused
    /// message opens its menu only once it's sure it isn't a long press, by which time that tap
    /// has already sent the keyboard off; the menu holds the bottom as it was at the tap.
    @State private var keyboardAtLastTap: (inset: CGFloat, at: Date)?
    /// While the bill form is up: the bottom safe area as it was when it opened. iOS hands the
    /// sheet's keyboard to the page behind it too, and following it moved the whole chat up and
    /// down behind the sheet; the page holds its bottom instead until the sheet has gone.
    @State private var billFormBottomInset: CGFloat?
    /// The composer had the keyboard when the bill form opened, so it gets it back after.
    @State private var refocusesAfterBillForm = false
    #if DEBUG
    @Environment(DebugBalances.self) private var debugBalances: DebugBalances?
    #endif

    init(groupID: String, isInvitation: Bool = false) {
        self.groupID = groupID
        self.isInvitation = isInvitation
        _chat = State(initialValue: ChatStore(groupID: groupID))
        _preview = State(initialValue: isInvitation ? SquabblePreview(groupID: groupID) : nil)
    }

    var body: some View {
        // A ZStack, not a Group: a Group hands its modifiers to each branch, so the bar would
        // still be the branch's own and be replaced when an invitation's squabble arrives.
        ZStack {
            if let group = currentGroup {
                content(group)
                    // Only the keyboard: ignoring the whole bottom took the composer bar with it.
                    .ignoresSafeArea(.keyboard, edges: heldBottom == nil ? [] : .bottom)
                    .safeAreaPadding(.bottom, heldBottom.map { max($0 - restingBottomInset, 0) } ?? 0)
            } else if isInvitation {
                if groups.hasLoaded, invitation == nil || preview?.hasLoaded == true {
                    invitationGone
                } else if let invitation {
                    invitationLoading(invitation)
                }
            } else if groups.hasLoaded {
                SquabbleUnavailableView()
            }
        }
        .foregroundStyle(.white)
        .navigationTitle(Text(verbatim: barName ?? ""))
        .navigationBarTitleDisplayMode(.inline)
        // One toolbar for the whole page, whichever branch is up: an invitation goes from its
        // loading view to the chat mid-push, and bar items given by each branch were dropped on
        // the swap and faded in only after the push, so the name and picture showed late.
        .toolbar { toolbar }
        .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.bottom } action: { inset in
            bottomInset = inset
            // Well short of any keyboard, so one still sliding away doesn't count.
            if !isComposing, inset < Self.keyboardThreshold { restingBottomInset = inset }
        }
        .onChange(of: bottomInset) {
            // The keyboard is back where it was: the held bottom hands over to it unseen.
            guard let held = heldBottomInset, bottomInset >= held - 1 else { return }
            heldBottomInset = nil
        }
        .background { SquabbleMoodBackdrop(groupID: groupID) }
        .task(id: ChatListening(isAwaitingServer: isAwaitingServer, attempt: loadAttempt)) {
            await chat.observe(isAwaitingServer: isAwaitingServer, expectsContent: currentGroup?.lastActivity != nil)
        }
        .task { await preview?.observe() }
        .onChange(of: invitation, initial: true) {
            if let invitation { invitedByLine = SquabbleInvitationRow.invitedBy(invitation) }
        }
        .alert(
            Text("Couldn't join", comment: "Home: title of the alert when accepting an invitation failed."),
            isPresented: Binding(get: { answerFailure != nil }, set: { if !$0 { answerFailure = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(verbatim: answerFailure ?? "")
        }
    }

    /// A member's squabble, or, while the invitation stands, the one being looked into.
    private var currentGroup: SquabbleGroup? {
        groups.group(id: groupID) ?? (isPreviewing ? preview?.group : nil)
    }

    /// Invited and not in yet: everything is read-only.
    private var isPreviewing: Bool {
        isInvitation && groups.group(id: groupID) == nil && (invitation ?? answering) != nil
    }

    private var invitation: SquabbleInvitation? {
        groups.invitations.first { $0.id == groupID }
    }

    /// Until the squabble arrives: the chat's loading bird under what the invitation itself
    /// says, so the page is never blank, and it can be answered already. Offline it waits, owning
    /// up that the server is out of reach, rather than calling the invitation gone.
    private func invitationLoading(_ invitation: SquabbleInvitation) -> some View {
        ChatLoadingView(isTakingLong: preview?.isTakingLong ?? false, seemsUnreachable: preview?.seemsUnreachable ?? false) {}
            .safeAreaBar(edge: .bottom) { answerButtons(invitation) }
    }

    private func barTitle(_ name: String, @ViewBuilder subtitle: () -> some View) -> some View {
        VStack(spacing: 0) {
            Text(verbatim: name)
                .font(.headline)
                .lineLimit(1)
            subtitle()
                .font(.subheadline)
                .lineLimit(1)
        }
        .foregroundStyle(.white)
    }

    private var invitationGone: some View {
        SquabblePlaceholder(
            systemImage: "envelope.open",
            title: Text("This invitation is gone", comment: "Invitation page: the invitation was withdrawn or answered elsewhere."),
            message: Text("They took it back, or you already answered it.", comment: "Invitation page: why the invitation is gone.")
        )
    }

    private var heldBottom: CGFloat? {
        billFormBottomInset ?? heldBottomInset
    }

    /// Each message's number of reactions, for animating the room their pills take.
    private var reactionCounts: ReactionCounts {
        ReactionCounts(Dictionary(
            chat.messages.map { ($0.id, $0.reactions.count) }
                + chat.bills.map { ($0.id, $0.reactions.count) }
                + chat.settlements.map { ($0.id, $0.reactions.count) }
                + chat.reminders.map { ($0.id, $0.reactions.count) },
            uniquingKeysWith: { first, _ in first }
        ))
    }

    /// Equal unless a message on both sides has a different number of reactions: messages coming
    /// or going (an older page, a new message) aren't a pill changing, so they aren't animated.
    /// Animated, an older page swung the whole list down and back.
    private struct ReactionCounts: Equatable {
        let counts: [String: Int]

        init(_ counts: [String: Int]) { self.counts = counts }

        static func == (lhs: Self, rhs: Self) -> Bool {
            lhs.counts.allSatisfy { id, count in rhs.counts[id].map { $0 == count } ?? true }
        }
    }

    private struct ChatListening: Equatable {
        let isAwaitingServer: Bool
        let attempt: Int
    }

    private var isAwaitingServer: Bool {
        currentGroup?.isAwaitingServer ?? false
    }

    private var isAwaitingMessages: Bool {
        !chat.hasLoaded || chat.isWaitingForServer
    }

    private var timelineEntries: [ChatEntry] {
        ChatEntry.timeline(chat.entries)
    }

    private func content(_ group: SquabbleGroup) -> some View {
        ScrollViewReader { proxy in
            // Mounted with its content, so it opens at the bottom rather than scrolling there.
            if isAwaitingMessages {
                // The bird is in the overlay below, so it can stay while the timeline comes in.
                Color.clear
                    .safeAreaBar(edge: .bottom) { composer(group) }
            } else {
                ScrollView {
                    LazyVStack(spacing: 4) {
                        // Older pages load on their own near the top; this says more are coming.
                        // Held while there are any, so the list doesn't jump as it comes and goes.
                        if chat.canLoadOlder {
                            ProgressView()
                                .tint(.white)
                                .frame(maxWidth: .infinity, minHeight: Self.olderPageRowHeight)
                                .accessibilityLabel(Text("Loading older messages", comment: "Chat: VoiceOver label of the spinner at the top of the chat while older messages load."))
                        }
                        ForEach(ChatTimeline.rows(for: timelineEntries)) { row in
                            switch row {
                            case .day(let day):
                                ChatDayHeader(day: day)
                            case .message(let message, let startsRun, let endsRun, let showsName):
                                messageRow(message, startsRun: startsRun, endsRun: endsRun, showsName: showsName, in: group, proxy: proxy)
                                    .id(message.id)
                            case .bill(let bill, let startsRun, let endsRun):
                                billRow(bill, startsRun: startsRun, endsRun: endsRun, in: group)
                                    .id(bill.id)
                            case .settlement(let settlement, let startsRun, let endsRun):
                                settlementRow(settlement, startsRun: startsRun, endsRun: endsRun, in: group)
                                    .id(settlement.id)
                            case .reminder(let reminder, let startsRun, let endsRun):
                                reminderRow(reminder, startsRun: startsRun, endsRun: endsRun, in: group)
                                    .id(reminder.id)
                            case .event(let message, let event):
                                eventLine(message, event, in: group)
                                    .id(message.id)
                            }
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .frame(maxWidth: 720)
                    .frame(maxWidth: .infinity)
                    // Just watching: no taps, long presses or swipes. The scroll view still scrolls.
                    .allowsHitTesting(!isPreviewing)
                }
                .scrollPosition($scrollPosition)
                // On the scroll view: on its content, the change landed in one frame.
                .opacity(timelineFadesIn && !isTimelineShown ? 0 : 1)
                .onAppear {
                    guard timelineFadesIn else { return }
                    // A turn later: animated in onAppear itself, it was already at full opacity
                    // in the first frame drawn.
                    Task { withAnimation(.easeOut(duration: 0.3)) { isTimelineShown = true } }
                }
                .defaultScrollAnchor(.bottom)
                // A pill coming or going changes a row's height, and the list, pinned to the
                // bottom, moves what's above it. On the scroll view, not the rows, so that move is
                // animated too instead of jumping.
                .animation(.snappy, value: reactionCounts)
                // Something new at the end (a message, the line saying you joined) fades in and
                // the rows above make way, rather than appearing in one frame. Only once live:
                // catching up from the cache isn't news. Older pages land at the top, which
                // doesn't change this.
                .animation(.snappy, value: chat.isLive ? chat.entries.last?.id : nil)
                .onScrollPhaseChange { _, phase in
                    isSettled = phase == .idle
                }
                .onScrollGeometryChange(for: Bool.self) { geometry in
                    geometry.contentOffset.y + geometry.contentInsets.top < Self.olderPageDistance
                } action: { _, isNearTop in
                    self.isNearTop = isNearTop
                }
                .onScrollGeometryChange(for: ScrollGeometry.self) { $0 } action: { old, new in
                    keepReadingPosition(from: old, to: new)
                }
                // Also once the connection comes back.
                .task(id: OlderPageTrigger(isAtTop: isNearTop && isSettled, isLive: chat.isLive)) {
                    if isNearTop, isSettled { await chat.loadOlder() }
                }
                .scrollDismissesKeyboard(.interactively)
                // iOS 26's soft fade under the bar; iOS 27 no longer defaults to it.
                .scrollEdgeEffectStyle(.soft, for: [.top, .bottom])
                .overlay {
                    if timelineEntries.isEmpty {
                        emptyState(group)
                    }
                }
                .overlay(alignment: .top) {
                    if chat.failed, !timelineEntries.isEmpty {
                        ChatStoppedNotice(onRetry: retryLoading)
                            .padding(.top, 8)
                            .transition(.move(edge: .top).combined(with: .opacity))
                    }
                }
                .animation(.snappy, value: chat.failed)
                .onChange(of: ChatEnd(id: chat.entries.last?.id, isLive: chat.isLive, isFailed: chat.entries.last?.isFailed == true)) { old, new in
                    // A refused last message grows its "Not sent" line in place: bring that into view too.
                    guard let id = new.id, id != old.id || new.isFailed != old.isFailed else { return }
                    // Catching up from the cache to the server isn't news, so it doesn't move.
                    let isNews = old.isLive || new.isFailed || chat.entries.last?.isPending == true
                    withAnimation(isNews ? .snappy : nil) { proxy.scrollTo(id, anchor: .bottom) }
                }
                .squabbleToast($toast)
                // Tapping anywhere above the composer puts the keyboard away. Simultaneous, so
                // bubbles and bill cards still get their own taps. Deferred out of the tap's update:
                // changed inside it, the layout snapped down instead of following the keyboard.
                // Before the bar, so taps on the composer itself don't count.
                .simultaneousGesture(TapGesture().onEnded {
                    if isComposing { keyboardAtLastTap = (bottomInset, .now) }
                    Task { isComposing = false }
                })
                // On the scroll view itself: attached around the loading switch, the bar was
                // there before the scroll view and never got its fade underneath. Last, so the
                // empty state and toasts above are laid out above the composer.
                .safeAreaBar(edge: .bottom) { composer(group) }
            }
        }
        // Over the swap rather than one side of it: the same bird fades out, from however far it
        // had faded in, as the timeline fades in. Cut off with the loading view instead, a load
        // just past the bird's delay blinked it away mid-fade, then faded the messages in: one
        // quick flash too fast to read.
        .overlay {
            if isAwaitingMessages {
                // Fading out, it would still show itself once its delay ran out, and ask a
                // timeline that had already appeared to fade in: the messages vanished.
                ChatLoadingView(
                    isTakingLong: chat.isTakingLong,
                    seemsUnreachable: chat.seemsUnreachable,
                    isStillLoading: { [chat] in !chat.hasLoaded || chat.isWaitingForServer }
                ) { timelineFadesIn = true }
                    .allowsHitTesting(false)
                    .transition(.opacity.animation(.easeOut(duration: 0.3)))
            }
        }
        #if DEBUG
        .safeAreaBar(edge: .top) {
            DebugBalanceSlider(groupID: group.id, currencyCode: group.currencyCode)
        }
        #endif
        .task {
            // Just created: the add members sheet, to get people in from the start.
            guard newSquabble.take(groupID) else { return }
            // After the create sheet has gone and the push has landed: one sheet can't open
            // while another is still leaving.
            try? await Task.sleep(for: .milliseconds(650))
            guard !Task.isCancelled else { return }
            isAddingMembers = true
        }
        .sheet(isPresented: $isAddingMembers) {
            AddMembersSheet(groupID: group.id)
        }
        .sheet(item: $billForm, onDismiss: closeBillForm) { draft in
            if let uid = session.user?.id {
                let form = BillFormView(draft: draft, group: group, uid: uid) { bill, isNew in
                    chat.save(bill, isNew: isNew)
                }
                .presentationBackground(Color.backdropDeep)
                // A new bill zooms out of the composer's +; an edit comes from the bill's details.
                if draft.isNew {
                    form.navigationTransition(.zoom(sourceID: ChatComposer.addBillSource, in: billFormTransition))
                } else {
                    form
                }
            }
        }
        .sheet(item: $openBill, onDismiss: openPendingDuel) { open in
            // By id, so an edit by someone else shows while it's open.
            if let uid = session.user?.id, let bill = chat.bill(id: open.id), !bill.isDeleted, bill.isOpen {
                BillClaimView(
                    bill: bill,
                    group: group,
                    uid: uid,
                    onClaim: { items, person in chat.claim(items, for: person, on: bill) },
                    onNudge: { people in chat.nudgeClaims(on: bill, people: people, by: uid) },
                    onClose: { chat.close(bill, by: uid) },
                    onDelete: { chat.delete(bill, by: uid) }
                )
                .presentationBackground(Color.backdropDeep)
            } else if let uid = session.user?.id, let bill = chat.bill(id: open.id), !bill.isDeleted {
                BillDetailView(
                    bill: bill,
                    group: group,
                    uid: uid,
                    settledAfter: chat.settlements.last { settlement in
                        !settlement.isDeleted
                            && (settlement.createdAt ?? .now) > (bill.createdAt ?? .now)
                            && bill.involves(settlement.from) && bill.involves(settlement.to)
                    },
                    onSave: { chat.save($0, isNew: false) },
                    onDelete: { chat.delete(bill, by: uid) },
                    duelChip: chat.duel(onBill: bill.id).map { duel in
                        (DuelText.line(duel, bill: bill, in: group, me: uid), { pendingDuel = .duel(id: duel.id) })
                    }
                )
                // The bill form's own background, which Edit pushes inside it.
                .presentationBackground(Color.backdropDeep)
            }
        }
        .sheet(item: $duelSheet) { target in
            if let uid = session.user?.id {
                DuelSheet(target: target, chat: chat, group: group, uid: uid)
                    .presentationBackground(Color.backdropDeep)
            }
        }
        .sheet(item: $openSettlement) { open in
            if let uid = session.user?.id, let settlement = chat.settlement(id: open.id), !settlement.isDeleted {
                SettlementDetailView(settlement: settlement, group: group, uid: uid) {
                    chat.delete(settlement, by: uid)
                }
                .presentationBackground(Color.backdropDeep)
            }
        }
        .sheet(isPresented: $isSettlingUp) {
            if let uid = session.user?.id {
                SettleUpSheet(
                    group: group,
                    uid: uid,
                    onRemind: { debtor, amount in chat.remind(debtor, of: amount, by: uid) }
                ) { from, to, amount in
                    record(from: from, to: to, amount: amount, in: group, by: uid)
                }
                .presentationBackground(Color.backdropDeep)
                // Out of the composer's Settle up, as the bill form comes out of its +.
                .navigationTransition(.zoom(sourceID: ChatComposer.settleUpSource, in: billFormTransition))
            }
        }
        .overlay {
            if isShowingSettledStamp {
                SettledStamp { isShowingSettledStamp = false }
            }
        }
        .overlay {
            if let billID = slammingChallenge {
                ChallengeSlam {
                    slammingChallenge = nil
                    duelSheet = .object(billID: billID)
                }
            }
        }
        .fullScreenCover(item: $menu) { open in
            messageMenu(open, in: group)
        }
        .sensoryFeedback(.impact(weight: .medium), trigger: menu?.id) { _, new in new != nil }
        .sheet(item: $reactionsOf) { open in
            // By id, so a reaction coming or going shows while it's open.
            if let message = chat.message(id: open.id) {
                ChatReactionsSheet(reactions: message.reactions, group: group, myUID: session.user?.id) {
                    guard let uid = session.user?.id, let emoji = message.reactions[uid] else { return }
                    chat.toggleReaction(emoji, on: message, by: uid)
                }
            } else if let bill = chat.bill(id: open.id) {
                ChatReactionsSheet(reactions: bill.reactions, group: group, myUID: session.user?.id) {
                    guard let uid = session.user?.id, let emoji = bill.reactions[uid] else { return }
                    chat.toggleReaction(emoji, on: bill, by: uid)
                }
            } else if let settlement = chat.settlement(id: open.id) {
                ChatReactionsSheet(reactions: settlement.reactions, group: group, myUID: session.user?.id) {
                    guard let uid = session.user?.id, let emoji = settlement.reactions[uid] else { return }
                    chat.toggleReaction(emoji, on: settlement, by: uid)
                }
            } else if let reminder = chat.reminder(id: open.id) {
                ChatReactionsSheet(reactions: reminder.reactions, group: group, myUID: session.user?.id) {
                    guard let uid = session.user?.id, let emoji = reminder.reactions[uid] else { return }
                    chat.toggleReaction(emoji, on: reminder, by: uid)
                }
            }
        }
    }

    /// Decline and Join give way to the composer when the user joins: one fades and shrinks
    /// out as the other comes in, rather than swapping in a frame.
    private func composer(_ group: SquabbleGroup) -> some View {
        ZStack(alignment: .bottom) {
            if isPreviewing, let invitation = invitation ?? answering {
                answerButtons(invitation)
                    .transition(.blurReplace)
            } else {
                memberComposer(group)
                    .transition(.blurReplace)
            }
        }
        .animation(Self.joinAnimation, value: isPreviewing)
    }

    private static let joinAnimation = Animation.smooth(duration: 0.45)

    @ViewBuilder
    private func memberComposer(_ group: SquabbleGroup) -> some View {
        if group.isArchived {
            Label {
                Text("Archived. Nothing new goes in here.", comment: "Squabble page: in place of the composer in an archived squabble.")
            } icon: {
                Image(systemName: "archivebox.fill")
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.white.opacity(0.75))
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .glassEffect(.regular, in: .capsule)
            .padding(.bottom, 8)
        } else {
            VStack(spacing: 0) {
                if replyingTo == nil, let uid = session.user?.id {
                    let items = chat.waitingItems(for: uid, in: group)
                    if !items.isEmpty {
                        WaitingOnYouBar(items: items, group: group, uid: uid, onOpen: openWaiting) { item in
                            if case .verdict(let duel) = item { chat.markVerdictSeen(duel, by: uid) }
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 8)
                        .frame(maxWidth: 720)
                        .transition(.opacity.combined(with: .offset(y: 16)).combined(with: .scale(0.96, anchor: .bottom)))
                    }
                }
            ChatComposer(
                text: $draft,
                replyingTo: replyingTo,
                replyAuthorName: replyingTo.flatMap { reply in
                    reply.authorID == session.user?.id ? nil : ChatMessageRow.name(of: group.members[reply.authorID])
                },
                isFocused: $isComposing,
                onCancelReply: { reply(to: nil) },
                onSend: send,
                onAddBill: {
                    guard let uid = session.user?.id else { return }
                    openBillForm(BillDraft(newBillIn: group, by: uid))
                },
                addBillTransition: billFormTransition,
                showsSettleUp: session.user.map { group.balance(of: $0.id).minorUnits != 0 } ?? false,
                onSettleUp: { isSettlingUp = true }
            )
            .frame(maxWidth: 720)
            }
            .animation(.snappy(duration: 0.3), value: session.user.map { chat.waitingItems(for: $0.id, in: group).map(\.id) } ?? [])
        }
    }

    /// Side by side in place of the composer. Writing something doesn't join: only Join does.
    private func answerButtons(_ invitation: SquabbleInvitation) -> some View {
        HStack(spacing: 12) {
            SquabbleGlassButton(
                title: LocalizedStringResource("Decline", comment: "Invitation page: turns the invitation down."),
                kind: .clear
            ) {
                decline(invitation)
            }
            .disabled(isJoining)
            SquabbleGlassButton(
                title: LocalizedStringResource("Join", comment: "Invitation page: joins the squabble being looked into."),
                kind: .prominent,
                isLoading: isJoining
            ) {
                Task { await join(invitation) }
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
        .frame(maxWidth: 560)
    }

    private func join(_ invitation: SquabbleInvitation) async {
        isJoining = true
        answering = invitation
        defer { isJoining = false }
        do {
            try await groups.accept(invitation)
            // The squabble arrives through the groups listener, and the page turns live with it.
            for _ in 0..<50 where groups.group(id: invitation.id) == nil {
                try? await Task.sleep(for: .milliseconds(100))
            }
        } catch {
            answerFailure = error.localizedDescription
        }
        answering = nil
    }

    private func decline(_ invitation: SquabbleInvitation) {
        answering = invitation
        do {
            try groups.decline(invitation)
            dismiss()
        } catch {
            answering = nil
            answerFailure = error.localizedDescription
        }
    }

    /// The squabble's, or while it loads, the invitation's own copy. Nil once there's neither.
    private var barName: String? {
        currentGroup?.name ?? (isInvitation ? invitation?.name : nil)
    }

    private var barImage: SquabbleImage? {
        currentGroup?.image ?? (isInvitation ? invitation?.image : nil)
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .principal) {
            if let barName {
                barTitle(barName) {
                    // Joining swaps who invited you for your standing: both stay put and cross-fade.
                    // Swapped in and out instead, the bar showed the new line at once over the old.
                    ZStack {
                        // Read from the invitation on the first frame too: kept only in state, it
                        // arrived a frame late and the bar laid the title out too narrow for it.
                        if let line = invitedByLine ?? invitation.map(SquabbleInvitationRow.invitedBy) {
                            Text(verbatim: line)
                                .opacity(isPreviewing ? 1 : 0)
                                .blur(radius: isPreviewing ? 0 : 4)
                                .accessibilityHidden(!isPreviewing)
                        }
                        if let group = currentGroup {
                            standing(group)
                                .opacity(isPreviewing ? 0 : 1)
                                .blur(radius: isPreviewing ? 4 : 0)
                                .accessibilityHidden(isPreviewing)
                        }
                    }
                    .animation(Self.joinAnimation, value: isPreviewing)
                }
                #if DEBUG
                .contentShape(.rect)
                .onLongPressGesture { if let id = currentGroup?.id { debugBalances?.toggle(id) } }
                #endif
            }
        }
        ToolbarItem(placement: .topBarTrailing) {
            if let barImage {
                // The settings are for members.
                if isPreviewing || currentGroup == nil {
                    SquabbleImageView(barImage, size: 40)
                        .accessibilityHidden(true)
                } else {
                    NavigationLink(value: HomeRoute.squabbleInfo(id: groupID)) {
                        SquabbleImageView(barImage, size: 40)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("Squabble info", comment: "Squabble page: VoiceOver label for the picture in the bar, which opens the squabble's info page."))
                }
            }
        }
        .sharedBackgroundVisibility(.hidden)
    }

    private func messageRow(
        _ message: ChatMessage,
        startsRun: Bool,
        endsRun: Bool,
        showsName: Bool,
        in group: SquabbleGroup,
        proxy: ScrollViewProxy
    ) -> some View {
        let uid = session.user?.id
        return ChatMessageRow(
            message: message,
            author: group.members[message.authorID],
            replyAuthorName: message.replyTo.map { ChatMessageRow.name(of: group.members[$0.authorID]) },
            quotedBill: message.replyTo.flatMap { chat.bill(id: $0.messageID) },
            quotedSettlement: message.replyTo.flatMap { chat.settlement(id: $0.messageID) },
            quotedReminder: message.replyTo.flatMap { chat.reminder(id: $0.messageID) },
            group: group,
            isMine: message.authorID == uid,
            startsRun: startsRun,
            endsRun: endsRun,
            showsName: showsName,
            isLifted: liftedMessageID == message.id,
            myUID: uid,
            onOpenMenu: { frame in
                openMenu(MessageMenu(id: message.id, frame: frame, showsName: showsName, endsRun: endsRun))
            },
            onShowReactions: { reactionsOf = OpenMessage(id: message.id) },
            onShowQuoted: { id in
                guard chat.message(id: id) != nil || chat.bill(id: id) != nil || chat.settlement(id: id) != nil
                    || chat.reminder(id: id) != nil else { return }
                withAnimation(.snappy) { proxy.scrollTo(id, anchor: .center) }
            },
            isConfirmingDelete: Binding(get: { deleting?.id == message.id }, set: { if !$0 { deleting = nil } }),
            onConfirmDelete: { chat.delete(message, lastActivity: group.lastActivity) }
        )
        .swipeToReply(isMine: message.authorID == uid, isEnabled: !message.isDeleted && !message.wasRefused) {
            reply(to: ChatReply(quoting: message))
            isComposing = true
        }

    }

    private func retryLoading() {
        loadAttempt += 1
    }

    /// Animated here rather than in the composer, so the list above, which the composer's
    /// height insets, moves with the banner instead of jumping.
    private func reply(to reply: ChatReply?) {
        withAnimation(.snappy(duration: 0.3)) { replyingTo = reply }
    }

    private func billRow(_ bill: Bill, startsRun: Bool, endsRun: Bool, in group: SquabbleGroup) -> some View {
        let uid = session.user?.id
        return ChatCardRow(
            avatar: BillText.avatar(of: bill.createdBy, in: group),
            isMine: bill.createdBy == uid,
            isDeleted: bill.isDeleted,
            reactions: bill.reactions,
            startsRun: startsRun,
            isLifted: liftedMessageID == bill.id,
            onOpen: {
                isComposing = false
                openBill = OpenBill(id: bill.id)
            },
            onOpenMenu: { frame in
                openMenu(MessageMenu(id: bill.id, frame: frame, showsName: false, endsRun: endsRun, kind: .bill))
            },
            onShowReactions: { reactionsOf = OpenMessage(id: bill.id) },
            endsRun: endsRun,
            badge: duelBadge(on: bill, in: group)
        ) {
            BillBubble(bill: bill, group: group, myUID: uid, hasTail: endsRun)
                .overlay { duelStamp(on: bill, in: group) }
        }
        .swipeToReply(isMine: bill.createdBy == uid, isEnabled: !bill.isDeleted && !group.isArchived) {
            reply(to: ChatReply(quoting: bill))
            isComposing = true
        }
    }

    private func settlementRow(_ settlement: Settlement, startsRun: Bool, endsRun: Bool, in group: SquabbleGroup) -> some View {
        let uid = session.user?.id
        return ChatCardRow(
            avatar: BillText.avatar(of: settlement.createdBy, in: group),
            isMine: settlement.createdBy == uid,
            isDeleted: settlement.isDeleted,
            reactions: settlement.reactions,
            startsRun: startsRun,
            isLifted: liftedMessageID == settlement.id,
            onOpen: {
                isComposing = false
                openSettlement = OpenMessage(id: settlement.id)
            },
            onOpenMenu: { frame in
                openMenu(MessageMenu(id: settlement.id, frame: frame, showsName: false, endsRun: endsRun, kind: .settlement))
            },
            onShowReactions: { reactionsOf = OpenMessage(id: settlement.id) },
            endsRun: endsRun
        ) {
            SettlementBubble(settlement: settlement, group: group, myUID: uid, hasTail: endsRun)
        }
        .swipeToReply(isMine: settlement.createdBy == uid, isEnabled: !settlement.isDeleted && !group.isArchived) {
            reply(to: ChatReply(quoting: settlement))
            isComposing = true
        }
    }

    /// A debt reminder opens nothing: it's all there in the bubble.
    private func reminderRow(_ reminder: Reminder, startsRun: Bool, endsRun: Bool, in group: SquabbleGroup) -> some View {
        let uid = session.user?.id
        return ChatCardRow(
            avatar: BillText.avatar(of: reminder.createdBy, in: group),
            isMine: reminder.createdBy == uid,
            isDeleted: false,
            reactions: reminder.reactions,
            startsRun: startsRun,
            isLifted: liftedMessageID == reminder.id,
            // A claim nudge opens its bill, while it's still there.
            onOpen: {
                guard let billID = reminder.claimNudge?.billID, chat.bill(id: billID)?.isDeleted == false else { return }
                isComposing = false
                openBill = OpenBill(id: billID)
            },
            onOpenMenu: { frame in
                openMenu(MessageMenu(id: reminder.id, frame: frame, showsName: false, endsRun: endsRun, kind: .reminder))
            },
            onShowReactions: { reactionsOf = OpenMessage(id: reminder.id) },
            endsRun: endsRun
        ) {
            ReminderBubble(reminder: reminder, group: group, myUID: uid, hasTail: endsRun, bill: reminder.claimNudge.flatMap { chat.bill(id: $0.billID) })
        }
        .swipeToReply(isMine: reminder.createdBy == uid, isEnabled: !group.isArchived) {
            reply(to: ChatReply(quoting: reminder))
            isComposing = true
        }
    }

    /// An open challenge: crossed swords on the bill's corner, opening the duel (docs/specs/games.md).
    private func duelBadge(on bill: Bill, in group: SquabbleGroup) -> ChatCardBadge? {
        guard !bill.isDeleted, let duel = chat.duel(onBill: bill.id), duel.status(bill: bill, in: group) == .open else { return nil }
        return ChatCardBadge(
            id: duel.id,
            image: Image(.crossedSwords),
            accessibilityLabel: Text(verbatim: DuelText.headline(duel, in: group, me: session.user?.id))
        ) {
            isComposing = false
            duelSheet = .duel(id: duel.id)
        }
    }

    /// A decided challenge's result, stamped across the bill's card.
    @ViewBuilder
    private func duelStamp(on bill: Bill, in group: SquabbleGroup) -> some View {
        if !bill.isDeleted, let duel = chat.duel(onBill: bill.id), duel.status == .decided {
            DuelVerdictStamp(duel: duel, animatesIn: false, isCompact: true)
                .allowsHitTesting(false)
        }
    }

    /// A membership line, or a challenge's quiet line, which follows its duel and opens it.
    @ViewBuilder
    private func eventLine(_ message: ChatMessage, _ event: ChatEvent, in group: SquabbleGroup) -> some View {
        let uid = session.user?.id
        if event.kind == .challenge, let duelID = event.duelID, let duel = chat.duel(id: duelID) {
            Button {
                isComposing = false
                duelSheet = .duel(id: duel.id)
            } label: {
                ChatEventLine(event: event, text: DuelText.line(duel, bill: chat.bill(id: duel.billID), in: group, me: uid))
            }
            .buttonStyle(.plain)
            .disabled(isPreviewing)
        } else {
            ChatEventLine(event: event, text: ChatEventText.text(for: event, by: message.authorID, in: group, me: uid))
        }
    }

    private func openPendingDuel() {
        guard let target = pendingDuel else { return }
        pendingDuel = nil
        duelSheet = target
    }

    /// Objecting: the slam, then the quiz. Not offline: the quiz needs the server.
    private func challenge(_ bill: Bill) {
        isComposing = false
        slammingChallenge = bill.id
    }

    private func openWaiting(_ item: WaitingOnYou.Item) {
        isComposing = false
        switch item {
        case .duelMove(let duel), .verdict(let duel):
            duelSheet = .duel(id: duel.id)
        case .claims(let bill):
            openBill = OpenBill(id: bill.id)
        }
    }

    /// Records the payment and, when it brings the user to exactly zero, stamps the moment.
    private func record(from: String, to: String, amount: Money, in group: SquabbleGroup, by uid: String) {
        let before = group.balance(of: uid).minorUnits
        let after = before + (from == uid ? amount.minorUnits : 0) - (to == uid ? amount.minorUnits : 0)
        chat.recordSettlement(from: from, to: to, amount: amount, by: uid)
        if before != 0, after == 0 { isShowingSettledStamp = true }
    }

    /// Over a message, a bill or a payment, holding the keyboard's room if it was up.
    private func openMenu(_ open: MessageMenu) {
        let tap = keyboardAtLastTap.flatMap { Date.now.timeIntervalSince($0.at) < 0.6 ? $0 : nil }
        keyboardAtLastTap = nil
        refocusesAfterMenu = isComposing || tap != nil
        if refocusesAfterMenu {
            heldBottomInset = isComposing ? bottomInset : tap?.inset ?? bottomInset
            // Put away here rather than by the menu covering the field: UIKit would
            // hand focus back as the menu goes, even after an action.
            isComposing = false
        }
        // Without the cover's slide: the menu fades in over the message itself.
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { menu = open }
    }

    private func standing(_ group: SquabbleGroup) -> Text {
        guard group.balances != nil, let uid = session.user?.id else {
            return Text("No bills yet", comment: "Squabble page: subtitle under the name in the bar while there are no bills.")
        }
        let balance = group.balance(of: uid)
        guard balance.minorUnits != 0 || group.isInvolved(uid) else {
            return Text("You're not in any bills", comment: "Squabble page: subtitle in the bar when there are bills but the user neither paid nor shares any.")
        }
        return Text(verbatim: BillText.standing(balance))
    }

    private struct OpenBill: Identifiable {
        let id: String
    }

    private struct OpenMessage: Identifiable {
        let id: String
    }

    private struct MessageMenu: Identifiable {
        let id: String
        /// The message's bubble in the list, kept current while it's hidden behind the menu.
        let frame: ChatMessageRow.FrameBox
        /// As the row shows it, so the menu's copy is the same bubble.
        let showsName: Bool
        let endsRun: Bool
        var kind = Kind.message

        enum Kind {
            case message
            case bill
            case settlement
            case reminder
        }
    }

    private func openBillForm(_ draft: BillDraft) {
        billFormBottomInset = bottomInset
        refocusesAfterBillForm = isComposing
        isComposing = false
        billForm = draft
    }

    /// Once the sheet has gone. With the keyboard coming back, the held bottom hands over to it
    /// the way it does after the message menu.
    private func closeBillForm() {
        guard refocusesAfterBillForm else {
            billFormBottomInset = nil
            return
        }
        refocusesAfterBillForm = false
        heldBottomInset = billFormBottomInset
        billFormBottomInset = nil
        isComposing = true
        Task { @MainActor in
            // In case the keyboard doesn't come back after all.
            try? await Task.sleep(for: .milliseconds(800))
            guard heldBottomInset != nil else { return }
            withAnimation(.snappy(duration: 0.35)) { heldBottomInset = nil }
        }
    }

    /// The original comes back as the copy goes, in one update, and the menu itself goes a
    /// moment later: removing the menu in the same update could leave a frame with neither.
    /// Cancelling brings the keyboard back if it was up (`refocusing`); otherwise the room it
    /// left closes now that the menu is gone.
    private func closeMenu(refocusing: Bool = false, then next: @escaping () -> Void = {}) {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { liftedMessageID = nil }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(50))
            withTransaction(transaction) { menu = nil }
            next()
            if refocusing, refocusesAfterMenu {
                isComposing = true
                // In case the keyboard doesn't come back after all.
                try? await Task.sleep(for: .milliseconds(800))
            }
            guard heldBottomInset != nil else { return }
            withAnimation(.snappy(duration: 0.35)) { heldBottomInset = nil }
        }
    }

    @ViewBuilder
    private func messageMenu(_ open: MessageMenu, in group: SquabbleGroup) -> some View {
        let uid = session.user?.id
        if open.kind == .reminder, let reminder = chat.reminder(id: open.id) {
            ChatMessageMenu(
                reactions: reminder.reactions,
                isFailed: false,
                copyText: nil,
                lifted: ReminderBubble(reminder: reminder, group: group, myUID: uid, hasTail: open.endsRun, bill: reminder.claimNudge.flatMap { chat.bill(id: $0.billID) }),
                anchor: open.frame.rect,
                currentAnchor: { open.frame.rect },
                isMine: reminder.createdBy == uid,
                myReaction: uid.flatMap { reminder.reactions[$0] },
                showsCopy: liftedMessageID == open.id,
                onReact: { emoji in
                    closeMenu {
                        if let uid { chat.toggleReaction(emoji, on: reminder, by: uid) }
                    }
                },
                onReply: {
                    closeMenu(refocusing: true) {
                        reply(to: ChatReply(quoting: reminder))
                        isComposing = true
                    }
                },
                onCopy: {},
                onDelete: {},
                onReport: { _ in },
                onRetry: {},
                onShown: { liftedMessageID = reminder.id },
                onClose: { closeMenu(refocusing: true) }
            )
            .presentationBackground(.clear)
        } else if open.kind == .settlement, let settlement = chat.settlement(id: open.id), !settlement.isDeleted {
            ChatMessageMenu(
                reactions: settlement.reactions,
                isFailed: false,
                copyText: nil,
                lifted: SettlementBubble(settlement: settlement, group: group, myUID: uid, hasTail: open.endsRun),
                anchor: open.frame.rect,
                currentAnchor: { open.frame.rect },
                isMine: settlement.createdBy == uid,
                myReaction: uid.flatMap { settlement.reactions[$0] },
                showsCopy: liftedMessageID == open.id,
                onReact: { emoji in
                    closeMenu {
                        if let uid { chat.toggleReaction(emoji, on: settlement, by: uid) }
                    }
                },
                onReply: {
                    closeMenu(refocusing: true) {
                        reply(to: ChatReply(quoting: settlement))
                        isComposing = true
                    }
                },
                onCopy: {},
                onDelete: {},
                onReport: { _ in },
                onRetry: {},
                onShown: { liftedMessageID = settlement.id },
                onClose: { closeMenu(refocusing: true) }
            )
            .presentationBackground(.clear)
        } else if open.kind == .bill, let bill = chat.bill(id: open.id), !bill.isDeleted {
            ChatMessageMenu(
                reactions: bill.reactions,
                isFailed: false,
                copyText: nil,
                lifted: BillBubble(bill: bill, group: group, myUID: uid, hasTail: open.endsRun),
                anchor: open.frame.rect,
                currentAnchor: { open.frame.rect },
                isMine: bill.createdBy == uid,
                myReaction: uid.flatMap { bill.reactions[$0] },
                showsCopy: liftedMessageID == open.id,
                onReact: { emoji in
                    closeMenu {
                        if let uid { chat.toggleReaction(emoji, on: bill, by: uid) }
                    }
                },
                onReply: {
                    closeMenu(refocusing: true) {
                        reply(to: ChatReply(quoting: bill))
                        isComposing = true
                    }
                },
                onChallenge: uid.flatMap { uid in chat.canChallenge(bill, as: uid, in: group) ? { closeMenu { challenge(bill) } } : nil },
                onCopy: {},
                onDelete: {},
                onReport: { _ in },
                onRetry: {},
                onShown: { liftedMessageID = bill.id },
                onClose: { closeMenu(refocusing: true) }
            )
            .presentationBackground(.clear)
        } else if let message = chat.message(id: open.id), !message.isDeleted {
            let isMine = message.authorID == uid
            ChatMessageMenu(
                reactions: message.reactions,
                isFailed: message.isFailed,
                copyText: message.text,
                lifted: ChatBubble(
                    message: message,
                    authorName: ChatMessageRow.showsNameInBubble(message, isMine: isMine, showsName: open.showsName)
                        ? ChatMessageRow.name(of: group.members[message.authorID]) : nil,
                    isMine: isMine,
                    hasTail: open.endsRun
                ),
                anchor: open.frame.rect,
                currentAnchor: { open.frame.rect },
                isMine: isMine,
                myReaction: uid.flatMap { message.reactions[$0] },
                showsCopy: liftedMessageID == open.id,
                onReact: { emoji in
                    // Once the menu is gone: the new pill makes the list move, and the copy
                    // would no longer match the message underneath.
                    closeMenu {
                        if let uid { chat.toggleReaction(emoji, on: message, by: uid) }
                    }
                },
                onReply: {
                    closeMenu(refocusing: true) {
                        reply(to: ChatReply(quoting: message))
                        isComposing = true
                    }
                },
                onCopy: { closeMenu { toast = .copied } },
                onDelete: {
                    closeMenu {
                        // Nobody saw a refused message, so there's nothing to confirm.
                        if message.isFailed {
                            withAnimation(.snappy) { chat.discard(message) }
                        } else {
                            deleting = message
                        }
                    }
                },
                onReport: { report in
                    closeMenu {
                        if let uid { chat.report(message, report, by: uid) }
                        toast = .reported
                    }
                },
                // Like sending: the keyboard comes back if it was up.
                onRetry: { closeMenu(refocusing: true) { chat.retry(message) } },
                onShown: { liftedMessageID = message.id },
                onClose: { closeMenu(refocusing: true) }
            )
            .presentationBackground(.clear)
        }
    }

    /// The scroll view keeps its offset from the top, so anything growing above what's being read
    /// pushes it down: an older page landing, and then, over the next frames, its rows replacing
    /// their estimated heights with real ones as the lazy stack measures them. Each time, this
    /// keeps the distance from the bottom instead, so only the scroll indicator moves. Not when a
    /// new message arrived (that scrolls to it), a pill changed (animated, and pinned to the
    /// bottom anyway), or the user is scrolling, except for the page itself.
    private func keepReadingPosition(from old: ScrollGeometry, to new: ScrollGeometry) {
        let layout = TimelineLayout(firstID: chat.entries.first?.id, lastID: chat.entries.last?.id, reactions: reactionCounts)
        let grown = new.contentSize.height - old.contentSize.height
        guard let previous = laidOut else {
            laidOut = layout
            return
        }
        // A page whose rows aren't laid out yet still counts as new next time.
        guard grown != 0 else {
            if layout.firstID == previous.firstID { laidOut = layout }
            return
        }
        laidOut = layout
        let isOlderPage = layout.firstID != previous.firstID
        if isOlderPage { olderPageLandedAt = .now }
        // Only for an older page: as it lands, and at rest while the lazy stack swaps its rows'
        // estimated heights for measured ones over the next moments. Not for any change at rest,
        // which mostly meant rows measured below the screen, where nothing needs keeping, and
        // made the list jump as a scroll came to rest.
        let isOlderPageSettling = isSettled && olderPageLandedAt.map { Date.now.timeIntervalSince($0) < Self.olderPageSettleTime } == true
        guard layout.lastID == previous.lastID, layout.reactions == previous.reactions,
              isOlderPage || isOlderPageSettling else { return }
        // Never under the message menu, nor as it opens: the lazy stack measures a row it had
        // only estimated just then, often one below the screen, and keeping the distance from the
        // bottom moved what the menu had just lifted (and made the cover slide in from below).
        guard menu == nil, liftedMessageID == nil else { return }
        let fromBottom = old.contentSize.height - old.contentOffset.y
        let target = new.contentSize.height - fromBottom
        // Pinned to the bottom, the scroll view already kept it.
        guard abs(target - new.contentOffset.y) > 0.5 else { return }
        // Its y is measured from the content's top edge; the offset includes the bar's inset.
        scrollPosition.scrollTo(y: target + new.contentInsets.top)
    }

    /// Long enough for the lazy stack to measure a landed page's rows near the screen.
    private static let olderPageSettleTime: TimeInterval = 1.5

    private struct TimelineLayout: Equatable {
        let firstID: String?
        let lastID: String?
        let reactions: ReactionCounts
    }

    private struct ChatEnd: Equatable {
        let id: String?
        let isLive: Bool
        let isFailed: Bool
    }

    private struct OlderPageTrigger: Equatable {
        let isAtTop: Bool
        let isLive: Bool
    }

    private static let olderPageDistance: CGFloat = 100
    private static let keyboardThreshold: CGFloat = 150
    private static let olderPageRowHeight: CGFloat = 44

    /// A "Don't think so" reply to a bill the user may challenge also challenges it
    /// (docs/specs/games.md, "Starting one"): the reply goes as usual, then the slam.
    private func send() {
        guard let uid = session.user?.id else { return }
        let challenged = replyingTo.flatMap { chat.bill(id: $0.messageID) }.flatMap { bill in
            ChallengePhrase.matches(draft) && currentGroup.map { chat.canChallenge(bill, as: uid, in: $0) } == true ? bill : nil
        }
        chat.send(draft, replyingTo: replyingTo, as: uid)
        draft = ""
        reply(to: nil)
        if let challenged { challenge(challenged) }
    }

    @ViewBuilder
    private func emptyState(_ group: SquabbleGroup) -> some View {
        if chat.failed {
            ChatLoadFailedView(onRetry: retryLoading)
        } else {
            // Not a scroll view sized to the screen: that one snapped to the keyboard instead of
            // riding up with it. Scrolls only when it can't fit, as with large text.
            ViewThatFits(in: .vertical) {
                readyCentred(group)
                ScrollView { readyCentred(group) }
            }
        }
    }

    private func readyCentred(_ group: SquabbleGroup) -> some View {
        ready(group)
            .padding(16)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// The symbols differ in width; a shared column lines the texts up.
    private static let readyIconWidth: CGFloat = 28

    private func ready(_ group: SquabbleGroup) -> some View {
        VStack(spacing: 16) {
            Image(systemName: "person.3.fill")
                .font(.system(size: 30))
                .accessibilityHidden(true)
            VStack(spacing: 4) {
                // The same page an invited person will get once in, but not theirs yet.
                if isPreviewing {
                    Text("This squabble is ready", comment: "Invitation page: title while the squabble being looked into has no messages or bills.")
                        .font(.headline)
                } else {
                    Text("Your squabble is ready", comment: "Squabble page: title while there are no bills yet.")
                        .font(.headline)
                }
                if !group.isArchived {
                    SquabbleInviteLink(group: group, isEnabled: !isPreviewing)
                }
            }
            readyPoints
        }
    }

    private var readyPoints: some View {
            VStack(alignment: .leading, spacing: 12) {
                Label {
                    Text("Add bills, then settle up", comment: "Squabble page: first point in the 'ready' card.")
                } icon: {
                    Image(systemName: "checkmark")
                        .frame(width: Self.readyIconWidth)
                }
                Label {
                    Text("Bring people in. They'll need the app too, no freeloaders.", comment: "Squabble page: second point in the 'ready' card. Members must have an account.")
                } icon: {
                    Image(systemName: "person.2.fill")
                        .frame(width: Self.readyIconWidth)
                }
            }
            .font(.subheadline)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 18)
            .padding(.vertical, 14)
            .background(.white.opacity(0.08), in: .rect(cornerRadius: SquabbleMetrics.cornerRadius))
    }
}
