import FactoryKit
import Foundation
import Observation

/// One squabble's timeline, owned by its page: its messages, bills and settlements, the latest of each live
/// and older ones loaded on demand as the user scrolls up.
@Observable
final class ChatStore {
    static let pageSize = 50

    private var messageFeed = PagedFeed<ChatMessage>()
    private var billFeed = PagedFeed<Bill>()
    private var settlementFeed = PagedFeed<Settlement>()
    private var feedEntries: [ChatEntry] = []

    /// The timeline, with the user's own messages that haven't reached the server yet, or were
    /// refused, from `ChatOutbox`: those outlive this page.
    var entries: [ChatEntry] {
        let unconfirmed = outbox.messages(in: groupID)
        return unconfirmed.isEmpty ? feedEntries : ChatEntry.merged(messageFeed, billFeed, settlementFeed, failed: unconfirmed)
    }
    private(set) var failed = false
    private(set) var isLoadingOlder = false

    @ObservationIgnored @Injected(\.chatRepository) private var repository
    @ObservationIgnored @Injected(\.billRepository) private var billRepository
    @ObservationIgnored @Injected(\.settlementRepository) private var settlementRepository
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
    var hasLoaded: Bool { messageFeed.hasLoaded && billFeed.hasLoaded && settlementFeed.hasLoaded }

    /// Nothing to show yet, though there is something: the empty state would be a lie. Lasts as
    /// long as it takes, offline too, until the server answers or the user writes something.
    var isWaitingForServer: Bool {
        expectsContent && entries.isEmpty && !isLive && !failed
    }
    var isLive: Bool { messageFeed.isLive && billFeed.isLive && settlementFeed.isLive }
    var canLoadOlder: Bool { messageFeed.canLoadOlder || billFeed.canLoadOlder || settlementFeed.canLoadOlder }
    var messages: [ChatMessage] { messageFeed.items }
    var bills: [Bill] { billFeed.items }
    var settlements: [Settlement] { settlementFeed.items }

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
        }
        async let messages: Void = observeMessages(isAwaitingServer)
        async let bills: Void = observeBills(isAwaitingServer)
        async let settlements: Void = observeSettlements(isAwaitingServer)
        _ = await (messages, bills, settlements)
    }

    /// Loads whichever is holding the timeline back: the one known the least far back.
    func loadOlder() async {
        let since = [messageFeed.loadedSince, billFeed.loadedSince, settlementFeed.loadedSince].compactMap(\.self).max()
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
        } catch {
            AppLog.error(error, "Loading older chat failed")
        }
        merge()
    }

    func bill(id: String) -> Bill? {
        billFeed.items.first { $0.id == id }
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
        let settlement = Settlement(
            id: settlementRepository.newSettlementID(in: groupID),
            from: from,
            to: to,
            amountMinor: amount.minorUnits,
            currencyCode: amount.currencyCode,
            date: CalendarDay(.now),
            createdBy: uid,
            createdAt: .now,
            updatedBy: uid,
            updatedAt: .now
        )
        perform { try settlementRepository.add(settlement, in: groupID) }
    }

    func delete(_ settlement: Settlement, by uid: String) {
        perform { try settlementRepository.delete(settlement, by: uid, in: groupID) }
    }

    func toggleReaction(_ emoji: String, on settlement: Settlement, by uid: String) {
        let next = settlement.reactions[uid] == emoji ? nil : emoji
        perform { try settlementRepository.setReaction(next, by: uid, on: settlement.id, in: groupID) }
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

    func report(_ message: ChatMessage, reason: ChatReportReason, by uid: String) {
        perform { try repository.report(message, reason: reason, in: groupID, by: uid) }
    }

    private func perform(_ write: () throws -> Void) {
        do {
            try write()
        } catch {
            AppLog.error(error, "Chat write failed")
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

    private func merge() {
        feedEntries = ChatEntry.merged(messageFeed, billFeed, settlementFeed)
    }
}
