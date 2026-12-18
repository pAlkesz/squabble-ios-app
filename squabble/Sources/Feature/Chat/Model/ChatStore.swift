import FactoryKit
import Foundation
import Observation

/// One squabble's timeline, owned by its page: its messages, bills, settlements and reminders, the latest of each live
/// and older ones loaded on demand as the user scrolls up. Beside it, outside the timeline, the
/// squabble's duels (shown on their bills) and its open bills, for the waiting-on-you bar.
@Observable
final class ChatStore {
    static let pageSize = 50

    private var messageFeed = PagedFeed<ChatMessage>()
    private var billFeed = PagedFeed<Bill>()
    private var settlementFeed = PagedFeed<Settlement>()
    private var reminderFeed = PagedFeed<Reminder>()
    private var feedEntries: [ChatEntry] = []

    /// The timeline, with the user's own messages that haven't reached the server yet, or were
    /// refused, from `ChatOutbox`: those outlive this page.
    var entries: [ChatEntry] {
        let unconfirmed = outbox.messages(in: groupID)
        return unconfirmed.isEmpty ? feedEntries : ChatEntry.merged(messageFeed, billFeed, settlementFeed, reminderFeed, failed: unconfirmed)
    }
    private(set) var failed = false
    private(set) var isLoadingOlder = false

    @ObservationIgnored @Injected(\.chatRepository) private var repository
    @ObservationIgnored @Injected(\.billRepository) private var billRepository
    @ObservationIgnored @Injected(\.settlementRepository) private var settlementRepository
    @ObservationIgnored @Injected(\.reminderRepository) private var reminderRepository
    @ObservationIgnored @Injected(\.duelRepository) private var duelRepository
    @ObservationIgnored @Injected(\.chatOutbox) private var outbox
    let groupID: String

    init(groupID: String) {
        self.groupID = groupID
    }

    /// The squabble says something has happened in it, so an empty answer from the cache alone
    /// means the cache hasn't seen it yet, not that the chat is empty.
    private var expectsContent = false
    /// The server is slow, or out of reach: worth saying so while the page waits.
    private(set) var isTakingLong = false
    /// Still nothing long after that: most likely no connection. Not a failure, as Firestore
    /// keeps trying and the messages turn up once it gets through.
    private(set) var seemsUnreachable = false

    static let serverPatience: Duration = .seconds(2)
    static let unreachableAfter: Duration = .seconds(12)

    /// Every feed has answered, from the cache at least.
    var hasLoaded: Bool { messageFeed.hasLoaded && billFeed.hasLoaded && settlementFeed.hasLoaded && reminderFeed.hasLoaded }

    /// Nothing to show yet, though there is something: the empty state would be a lie. Lasts as
    /// long as it takes, offline too, until the server answers or the user writes something.
    var isWaitingForServer: Bool {
        expectsContent && entries.isEmpty && !isLive && !failed
    }
    var isLive: Bool { messageFeed.isLive && billFeed.isLive && settlementFeed.isLive && reminderFeed.isLive }
    var canLoadOlder: Bool { messageFeed.canLoadOlder || billFeed.canLoadOlder || settlementFeed.canLoadOlder || reminderFeed.canLoadOlder }
    var messages: [ChatMessage] { messageFeed.items }
    var bills: [Bill] { billFeed.items }
    var settlements: [Settlement] { settlementFeed.items }
    var reminders: [Reminder] { reminderFeed.items }
    /// The latest `duelLimit`, newest first: enough to mark every bill anyone scrolls to.
    private(set) var duels: [Duel] = []
    /// However far back they are.
    private(set) var openBills: [Bill] = []
    static let duelLimit = 200

    /// For as long as `isAwaitingServer`, a refusal only means the squabble hasn't got there yet:
    /// call again once it has. Offline, what's written meanwhile shows from the cache.
    func observe(isAwaitingServer: Bool = false, expectsContent: Bool = false) async {
        failed = false
        self.expectsContent = expectsContent
        isTakingLong = false
        seemsUnreachable = false
        let patience = expectsContent ? Task { [weak self] in
            try? await Task.sleep(for: Self.serverPatience)
            guard !Task.isCancelled else { return }
            self?.isTakingLong = true
            try? await Task.sleep(for: Self.unreachableAfter - Self.serverPatience)
            guard !Task.isCancelled else { return }
            self?.seemsUnreachable = true
        } : nil
        defer { patience?.cancel() }
        if isAwaitingServer {
            messageFeed.stopWaiting()
            billFeed.stopWaiting()
            settlementFeed.stopWaiting()
            reminderFeed.stopWaiting()
        }
        async let messages: Void = observeMessages(isAwaitingServer)
        async let bills: Void = observeBills(isAwaitingServer)
        async let settlements: Void = observeSettlements(isAwaitingServer)
        async let reminders: Void = observeReminders(isAwaitingServer)
        async let duels: Void = observeDuels()
        async let open: Void = observeOpenBills()
        _ = await (messages, bills, settlements, reminders, duels, open)
    }

    /// Loads whichever is holding the timeline back: the one known the least far back.
    func loadOlder() async {
        let since = [messageFeed.loadedSince, billFeed.loadedSince, settlementFeed.loadedSince, reminderFeed.loadedSince].compactMap(\.self).max()
        guard let since, !isLoadingOlder else { return }
        isLoadingOlder = true
        defer { isLoadingOlder = false }
        do {
            if messageFeed.loadedSince == since, let oldest = messageFeed.items.first {
                let page = try await repository.messages(in: groupID, before: since, limit: Self.pageSize)
                messageFeed.add(older: page, before: oldest)
            }
            if billFeed.loadedSince == since, let oldest = billFeed.items.first {
                let page = try await billRepository.bills(in: groupID, before: since, limit: Self.pageSize)
                billFeed.add(older: page, before: oldest)
            }
            if settlementFeed.loadedSince == since, let oldest = settlementFeed.items.first {
                let page = try await settlementRepository.settlements(in: groupID, before: since, limit: Self.pageSize)
                settlementFeed.add(older: page, before: oldest)
            }
            if reminderFeed.loadedSince == since, let oldest = reminderFeed.items.first {
                let page = try await reminderRepository.reminders(in: groupID, before: since, limit: Self.pageSize)
                reminderFeed.add(older: page, before: oldest)
            }
        } catch {
            AppLog.error(error, "Loading older chat failed")
        }
        merge()
    }

    /// An open bill too, however old: the waiting-on-you bar opens those.
    func bill(id: String) -> Bill? {
        billFeed.items.first { $0.id == id } ?? openBills.first { $0.id == id }
    }

    func save(_ bill: Bill, isNew: Bool) {
        perform {
            if isNew {
                try billRepository.add(bill, in: groupID)
            } else {
                try billRepository.update(bill, in: groupID)
            }
        }
    }

    func delete(_ bill: Bill, by uid: String) {
        perform { try billRepository.delete(bill, by: uid, in: groupID) }
    }

    /// As on a message: tapping the reaction you already have takes it back.
    func toggleReaction(_ emoji: String, on bill: Bill, by uid: String) {
        let next = bill.reactions[uid] == emoji ? nil : emoji
        perform { try billRepository.setReaction(next, by: uid, on: bill.id, in: groupID) }
    }

    func settlement(id: String) -> Settlement? {
        settlementFeed.items.first { $0.id == id }
    }

    /// Records that `from` paid `to`, today, in the squabble's currency.
    func recordSettlement(from: String, to: String, amount: Money, by uid: String) {
        let settlement = Settlement(id: settlementRepository.newSettlementID(in: groupID), from: from, to: to, amount: amount, recordedBy: uid)
        perform { try settlementRepository.add(settlement, in: groupID) }
    }

    func delete(_ settlement: Settlement, by uid: String) {
        perform { try settlementRepository.delete(settlement, by: uid, in: groupID) }
    }

    func toggleReaction(_ emoji: String, on settlement: Settlement, by uid: String) {
        let next = settlement.reactions[uid] == emoji ? nil : emoji
        perform { try settlementRepository.setReaction(next, by: uid, on: settlement.id, in: groupID) }
    }

    func reminder(id: String) -> Reminder? {
        reminderFeed.items.first { $0.id == id }
    }

    /// Nudges `debtor` about `amount`, a little pettier than the user's last nudge to them.
    func remind(_ debtor: String, of amount: Money, by uid: String) {
        let reminder = Reminder(
            id: reminderRepository.newReminderID(in: groupID),
            to: debtor,
            amountMinor: amount.minorUnits,
            currencyCode: amount.currencyCode,
            level: Reminder.nextLevel(from: uid, to: debtor, reminders: reminders, settlements: settlements),
            createdBy: uid,
            createdAt: .now
        )
        perform { try reminderRepository.add(reminder, in: groupID) }
    }

    /// Ticks or unticks an item for `uid` on an open bill, writing their whole list.
    func claim(_ itemIDs: Set<String>, for uid: String, on bill: Bill) {
        perform { try billRepository.claim(itemIDs, for: uid, on: bill.id, in: groupID) }
    }

    func close(_ bill: Bill, by uid: String) {
        perform { try billRepository.close(bill, by: uid, in: groupID) }
    }

    /// Asks everyone in `people` what they had on an open bill.
    /// False when the write was refused before it reached the cache.
    @discardableResult
    func nudgeClaims(on bill: Bill, people: [String], by uid: String) -> Bool {
        var reminder = Reminder.claims(id: reminderRepository.newReminderID(in: groupID), billID: bill.id, people: people, by: uid)
        reminder.createdAt = .now
        return perform { try reminderRepository.addClaimNudge(reminder, billTitle: bill.title, in: groupID) }
    }

    func toggleReaction(_ emoji: String, on reminder: Reminder, by uid: String) {
        let next = reminder.reactions[uid] == emoji ? nil : emoji
        perform { try reminderRepository.setReaction(next, by: uid, on: reminder.id, in: groupID) }
    }

    func duel(id: String) -> Duel? {
        duels.first { $0.id == id }
    }

    /// The latest duel over a bill: the one its card shows.
    func duel(onBill billID: String) -> Duel? {
        duels.first { $0.billID == billID }
    }

    /// The user can challenge `bill` (docs/specs/games.md, "Who can challenge").
    func canChallenge(_ bill: Bill, as uid: String, in group: SquabbleGroup) -> Bool {
        Challenge.canChallenge(bill, as: uid, in: group, duels: duels)
    }

    /// What waits on the user here, for the bar above the composer.
    func waitingItems(for uid: String, in group: SquabbleGroup) -> [WaitingOnYou.Item] {
        WaitingOnYou.items(for: uid, duels: duels, openBills: openBills, group: group, bill: bill(id:))
    }

    /// Objects to `bill`, which asks the user their first question.
    func challenge(_ bill: Bill, language: String) async throws(DuelError) -> (duelID: String, question: DuelQuestion) {
        try await duelRepository.challenge(billID: bill.id, in: groupID, language: language)
    }

    func nextQuestion(inDuel duelID: String, language: String) async throws(DuelError) -> DuelQuestion? {
        try await duelRepository.nextQuestion(in: duelID, groupID: groupID, language: language)
    }

    func answer(_ choice: Int?, in duelID: String) async throws(DuelError) -> DuelAnswerResult {
        try await duelRepository.answer(choice, in: duelID, groupID: groupID)
    }

    func decline(_ duel: Duel) async throws(DuelError) {
        try await duelRepository.decline(duel.id, in: groupID)
    }

    func withdraw(_ duel: Duel) async throws(DuelError) {
        try await duelRepository.withdraw(duel.id, in: groupID)
    }

    func markVerdictSeen(_ duel: Duel, by uid: String) {
        perform { try duelRepository.markVerdictSeen(duel.id, by: uid, in: groupID) }
    }

    /// A refused message too, though it's only on this phone.
    func message(id: String) -> ChatMessage? {
        messages.first { $0.id == id } ?? outbox.message(id: id, in: groupID)
    }

    func send(_ text: String, replyingTo reply: ChatReply?, as uid: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let message = ChatMessage(
            id: repository.newMessageID(in: groupID),
            authorID: uid,
            // Only for where it goes if the server refuses it; the server sets the real time.
            createdAt: .now,
            text: String(trimmed.prefix(ChatMessage.maxLength)),
            replyTo: reply
        )
        outbox.send(message, in: groupID)
    }

    /// Sends a refused message again; see `ChatOutbox`.
    func retry(_ message: ChatMessage) {
        outbox.retry(message, in: groupID)
    }

    func discard(_ message: ChatMessage) {
        outbox.discard(message, in: groupID)
    }

    /// Tapping the reaction you already have takes it back.
    func toggleReaction(_ emoji: String, on message: ChatMessage, by uid: String) {
        let next = message.reactions[uid] == emoji ? nil : emoji
        perform { try repository.setReaction(next, by: uid, on: message.id, in: groupID) }
    }

    /// If the squabble's lists still quote the message, they stop: they say it was deleted.
    func delete(_ message: ChatMessage, lastActivity: SquabbleActivity?) {
        let replacement = lastActivity?.id == message.id
            ? SquabbleActivity(kind: .messageDeleted, by: message.authorID, id: message.id)
            : nil
        perform { try repository.delete(message.id, in: groupID, replacingActivity: replacement) }
    }

    func report(_ message: ChatMessage, _ report: ChatReport, by uid: String) {
        perform { try repository.report(message, report, in: groupID, by: uid) }
    }

    @discardableResult
    private func perform(_ write: () throws -> Void) -> Bool {
        do {
            try write()
            return true
        } catch {
            AppLog.error(error, "Chat write failed")
            return false
        }
    }

    private func observeMessages(_ isAwaitingServer: Bool) async {
        do {
            for try await page in repository.latestMessages(in: groupID, limit: Self.pageSize) {
                messageFeed.show(latest: page)
                merge()
            }
        } catch {
            guard !isAwaitingServer, !Task.isCancelled else { return }
            AppLog.error(error, "Chat listener failed")
            failed = true
            messageFeed.stopWaiting()
        }
    }

    private func observeBills(_ isAwaitingServer: Bool) async {
        do {
            for try await page in billRepository.latestBills(in: groupID, limit: Self.pageSize) {
                billFeed.show(latest: page)
                merge()
            }
        } catch {
            guard !isAwaitingServer, !Task.isCancelled else { return }
            AppLog.error(error, "Bills listener failed")
            failed = true
            billFeed.stopWaiting()
        }
    }

    private func observeSettlements(_ isAwaitingServer: Bool) async {
        do {
            for try await page in settlementRepository.latestSettlements(in: groupID, limit: Self.pageSize) {
                settlementFeed.show(latest: page)
                merge()
            }
        } catch {
            guard !isAwaitingServer, !Task.isCancelled else { return }
            AppLog.error(error, "Settlements listener failed")
            failed = true
            settlementFeed.stopWaiting()
        }
    }

    private func observeReminders(_ isAwaitingServer: Bool) async {
        do {
            for try await page in reminderRepository.latestReminders(in: groupID, limit: Self.pageSize) {
                reminderFeed.show(latest: page)
                merge()
            }
        } catch {
            guard !isAwaitingServer, !Task.isCancelled else { return }
            AppLog.error(error, "Reminders listener failed")
            failed = true
            reminderFeed.stopWaiting()
        }
    }

    /// Not part of the timeline, so a failure here leaves the chat standing: bills just show no
    /// challenges.
    private func observeDuels() async {
        do {
            for try await duels in duelRepository.duels(in: groupID, limit: Self.duelLimit) {
                self.duels = duels
            }
        } catch {
            guard !Task.isCancelled else { return }
            AppLog.error(error, "Duels listener failed")
        }
    }

    private func observeOpenBills() async {
        do {
            for try await bills in billRepository.openBills(in: groupID) {
                openBills = bills
            }
        } catch {
            guard !Task.isCancelled else { return }
            AppLog.error(error, "Open bills listener failed")
        }
    }

    private func merge() {
        feedEntries = ChatEntry.merged(messageFeed, billFeed, settlementFeed, reminderFeed)
    }
}
