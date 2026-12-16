import FactoryKit
import Foundation
import Testing
@testable import squabble

struct ChatMappingTests {
    @Test func roundTripsAReply() throws {
        let message = ChatMessage(
            id: "m2", authorID: "pal", text: "Who had the lobster?",
            replyTo: ChatReply(messageID: "m1", authorID: "anna", preview: "Dinner was great")
        )
        let read = try #require(ChatMessage(id: "m2", firestoreData: message.firestoreData))
        #expect(read == message)
        #expect(message.firestoreData["createdAt"] == nil)
    }

    @Test func aDeletedMessageReadsWithoutItsText() throws {
        let gone = Date(timeIntervalSince1970: 10)
        let read = try #require(ChatMessage(id: "m1", firestoreData: ["authorId": "pal", "kind": "text", "deletedAt": gone]))
        #expect(read.isDeleted)
        #expect(read.text.isEmpty)
    }

    @Test func unknownKindsAndMissingTextAreSkipped() {
        #expect(ChatMessage(id: "m1", firestoreData: ["authorId": "pal", "kind": "gif"]) == nil)
        #expect(ChatMessage(id: "m1", firestoreData: ["authorId": "pal", "kind": "text"]) == nil)
    }

    @Test func replyPreviewIsCapped() {
        let reply = ChatReply(messageID: "m1", authorID: "pal", preview: String(repeating: "a", count: 500))
        #expect(reply.preview.count == ChatReply.maxPreviewLength)
    }

    @Test func reactionsCountMostUsedFirstThenInQuickOrder() {
        let message = ChatMessage(id: "m1", authorID: "pal", text: "hi", reactions: ["a": "👍", "b": "❤️", "c": "👍", "d": "😂"])
        #expect(message.reactionCounts.map(\.emoji) == ["👍", "❤️", "😂"])
        #expect(message.reactionCounts.first?.count == 2)
    }
}

struct ChatTimelineTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Budapest") ?? .gmt
        return calendar
    }

    private func at(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 11, day: day, hour: hour, minute: minute)) ?? .distantPast
    }

    private func message(_ id: String, _ author: String, _ date: Date) -> ChatMessage {
        ChatMessage(id: id, authorID: author, createdAt: date, text: id)
    }

    @Test func groupsRunsAndSplitsDays() {
        let rows = ChatTimeline.rows(for: [
            message("1", "anna", at(18, 19, 0)),
            message("2", "anna", at(18, 19, 2)),
            message("3", "pal", at(18, 19, 3)),
            message("4", "pal", at(18, 19, 30)),
            message("5", "pal", at(19, 9, 0)),
        ].map(ChatEntry.message), now: at(19, 12), calendar: calendar)

        let shape = rows.map { row -> String in
            switch row {
            case .day: "day"
            case .bill(let bill, _, _): bill.id
            case .settlement(let settlement, _, _): settlement.id
            case .reminder(let reminder, _, _): reminder.id
            case .duel(let duel, _, _): duel.id
            case .event(let line, _): line.id
            case .message(let m, let starts, let ends, _): "\(m.id)\(starts ? "s" : "")\(ends ? "e" : "")"
            }
        }
        #expect(shape == ["day", "1s", "2e", "3se", "4se", "day", "5se"])
    }

    private func bill(_ id: String, by author: String, _ date: Date, deleted: Bool = false) -> Bill {
        Bill(
            id: id, title: id, date: CalendarDay(date), currencyCode: "EUR", totalMinor: 100, paidBy: author,
            split: .equally, shares: [author: 100], createdBy: author, createdAt: date, updatedBy: author,
            updatedAt: date, deletedAt: deleted ? date : nil
        )
    }

    @Test func billsShareRunsWithMessagesAndDeletedOnesBreakThem() {
        let rows = ChatTimeline.rows(for: [
            .message(message("1", "anna", at(18, 19, 0))),
            .bill(bill("b1", by: "anna", at(18, 19, 1))),
            .message(message("2", "anna", at(18, 19, 2))),
            .bill(bill("gone", by: "anna", at(18, 19, 3), deleted: true)),
            .message(message("3", "anna", at(18, 19, 4))),
        ], now: at(19, 12), calendar: calendar)

        let shape = rows.compactMap { row -> String? in
            switch row {
            case .day: nil
            case .bill(let bill, let starts, let ends): "\(bill.id)\(starts ? "s" : "")\(ends ? "e" : "")"
            case .settlement(let settlement, let starts, let ends): "\(settlement.id)\(starts ? "s" : "")\(ends ? "e" : "")"
            case .reminder(let reminder, _, _): reminder.id
            case .duel(let duel, _, _): duel.id
            case .event(let line, _): line.id
            case .message(let m, let starts, let ends, let name): "\(m.id)\(starts ? "s" : "")\(ends ? "e" : "")\(name ? "n" : "")"
            }
        }
        // After a bill the name shows again: the card doesn't say who added it.
        #expect(shape == ["1sn", "b1", "2en", "gonese", "3sen"])
    }

    @Test func dayTitles() {
        let now = at(19, 12)
        #expect(ChatTimeline.dayTitle(for: at(19, 0), now: now, calendar: calendar) == String(localized: "Today"))
        #expect(ChatTimeline.dayTitle(for: at(18, 0), now: now, calendar: calendar) == String(localized: "Yesterday"))
        #expect(ChatTimeline.dayTitle(for: at(16, 0), now: now, calendar: calendar, locale: Locale(identifier: "en_US")) == "Monday")
        #expect(ChatTimeline.dayTitle(for: at(2, 0), now: now, calendar: calendar, locale: Locale(identifier: "en_US")) == "Nov 2")
    }
}

extension SharedContainerTests {
    @MainActor
    @Suite
    struct ChatStoreTests {
        private let repository = FakeChatRepository()
        private let bills = FakeBillRepository()
        private let settlements = FakeSettlementRepository()

        init() {
            Container.shared.chatRepository.register { [repository] in repository }
            Container.shared.billRepository.register { [bills] in bills }
            Container.shared.settlementRepository.register { [settlements] in settlements }
            Container.shared.reminderRepository.register { FakeReminderRepository() }
            Container.shared.duelRepository.register { FakeDuelRepository() }
            // A fresh one per test, made with the fake repository above.
            Container.shared.chatOutbox.register { ChatOutbox() }
        }

        /// Lets the sends the store starts in the background run.
        private func settle() async {
            for _ in 0..<20 { await Task.yield() }
        }

        @Test func sendsTrimmedTextWithTheReplyAndIgnoresBlanks() async {
            let store = ChatStore(groupID: "g1")
            let original = ChatMessage(id: "m1", authorID: "anna", text: "Pizza?")
            store.send("   ", replyingTo: nil, as: "pal")
            store.send("  Yes, obviously  ", replyingTo: ChatReply(quoting: original), as: "pal")
            await settle()
            #expect(repository.sent.count == 1)
            #expect(repository.sent.first?.text == "Yes, obviously")
            #expect(repository.sent.first?.replyTo == ChatReply(quoting: original))
            #expect(repository.sent.first?.authorID == "pal")
        }

        @Test func aRefusedMessageStaysUntilItIsSentAgainOrDiscarded() async {
            let store = ChatStore(groupID: "g1")
            repository.sendError = ChatError.unavailable
            store.send("Who took my fries", replyingTo: nil, as: "pal")
            await settle()
            let failed = try? #require(store.messages.isEmpty ? store.entries.first : nil)
            guard case .message(let message)? = failed else {
                Issue.record("The refused message isn't in the timeline")
                return
            }
            #expect(message.isFailed)
            #expect(message.text == "Who took my fries")

            store.retry(message)
            await settle()
            #expect(repository.sent.map(\.id) == [message.id, message.id])
            #expect(store.entries.count == 1)

            repository.sendError = nil
            guard case .message(let again)? = store.entries.first else { return }
            store.retry(again)
            await settle()
            #expect(store.entries.isEmpty)
            #expect(repository.sent.count == 3)
            #expect(repository.sent.last?.isFailed == false)

            repository.sendError = ChatError.unavailable
            store.send("Fine, keep them", replyingTo: nil, as: "pal")
            await settle()
            guard case .message(let other)? = store.entries.first else { return }
            store.discard(other)
            #expect(store.entries.isEmpty)
        }

        @Test func aMessageStaysOnScreenUntilTheServerAnswersAndARefusalOutlivesThePage() async {
            repository.sendError = ChatError.unavailable
            let store = ChatStore(groupID: "g1")
            store.send("Who took my fries", replyingTo: nil, as: "pal")
            guard case .message(let pending)? = store.entries.first else {
                Issue.record("The message isn't on screen while it's on its way")
                return
            }
            #expect(pending.isPending)
            await settle()
            let reopened = ChatStore(groupID: "g1")
            guard case .message(let failed)? = reopened.entries.first else {
                Issue.record("The refused message didn't outlive its page")
                return
            }
            #expect(failed.isFailed)
            #expect(ChatStore(groupID: "g2").entries.isEmpty)
        }

        @Test func tappingYourOwnReactionTakesItBack() {
            let store = ChatStore(groupID: "g1")
            let message = ChatMessage(id: "m1", authorID: "anna", text: "hi", reactions: ["pal": "❤️"])
            store.toggleReaction("❤️", on: message, by: "pal")
            store.toggleReaction("😂", on: message, by: "pal")
            #expect(repository.reactions.map(\.emoji) == [nil, "😂"])
        }

        @Test func deletingTheMessageTheListsQuoteMakesThemSayItWasDeleted() {
            let store = ChatStore(groupID: "g1")
            let message = ChatMessage(id: "m1", authorID: "pal", text: "Oops")
            store.delete(message, lastActivity: .message(message))
            store.delete(message, lastActivity: SquabbleActivity(kind: .message, by: "anna", id: "m2", text: "Later"))
            #expect(repository.replacedActivities == [SquabbleActivity(kind: .messageDeleted, by: "pal", id: "m1"), nil])
        }

        private func messages(_ range: Range<Int>, text: String = "x") -> [ChatMessage] {
            range.map {
                ChatMessage(id: "m\($0)", authorID: "pal", createdAt: Date(timeIntervalSince1970: Double($0)), text: text)
            }
        }

        private func page(_ range: Range<Int>, text: String = "x", cached: Bool = false) -> FeedPage<ChatMessage> {
            FeedPage(items: messages(range, text: text), isFull: range.count >= ChatStore.pageSize, isFromCache: cached)
        }

        private func ids(_ range: Range<Int>) -> [String] { range.map { "m\($0)" } }

        @Test func anEmptyCacheIsNotTrustedWhenTheSquabbleHasActivity() async {
            let empty = FeedPage<ChatMessage>(items: [], isFull: false, isFromCache: true)
            let noBills = FeedPage<Bill>(items: [], isFull: false, isFromCache: true)
            repository.latest = [empty]
            bills.latest = [noBills]
            let store = ChatStore(groupID: "g1")
            await store.observe(expectsContent: true)
            #expect(store.hasLoaded)
            #expect(store.isWaitingForServer)
            await store.observe(expectsContent: false)
            #expect(!store.isWaitingForServer)
            repository.latest = [page(0..<3)]
            await store.observe(expectsContent: true)
            #expect(!store.isWaitingForServer)
        }

        @Test func aRefusalBeforeTheSquabbleReachesTheServerIsNotAFailure() async {
            repository.latestError = ChatError.unavailable
            let store = ChatStore(groupID: "g1")
            await store.observe(isAwaitingServer: true)
            #expect(store.hasLoaded)
            #expect(!store.failed)
            repository.latestError = nil
            repository.latest = [page(0..<3)]
            await store.observe()
            #expect(store.messages.map(\.id) == ids(0..<3))
        }

        @Test func aRefusalOtherwiseFailsUntilItWorksAgain() async {
            repository.latestError = ChatError.unavailable
            let store = ChatStore(groupID: "g1")
            await store.observe()
            #expect(store.failed)
            repository.latestError = nil
            await store.observe()
            #expect(!store.failed)
        }

        @Test func olderPagesGoBeforeTheLivePageWithoutDuplicates() async {
            repository.latest = [page(100..<150)]
            repository.olderPages = [page(90..<101, text: "stale")]
            let store = ChatStore(groupID: "g1")
            await store.observe()
            #expect(store.canLoadOlder)
            await store.loadOlder()
            #expect(store.messages.map(\.id) == ids(90..<150))
            #expect(store.message(id: "m100")?.text == "x")
            #expect(!store.canLoadOlder)
        }

        @Test func aShortCachedPageDoesNotHideOlderMessages() async {
            repository.latest = [page(140..<150, cached: true), page(100..<150)]
            let store = ChatStore(groupID: "g1")
            await store.observe()
            #expect(store.messages.map(\.id) == ids(100..<150))
            #expect(store.canLoadOlder)
        }

        @Test func messagesTheLivePageMovesPastStay() async {
            repository.latest = [page(0..<49), page(0..<50), page(2..<52)]
            let store = ChatStore(groupID: "g1")
            await store.observe()
            #expect(store.messages.map(\.id) == ids(0..<52))
            #expect(!store.canLoadOlder)
        }

        @Test func loadedOlderPagesStayJoinedAsTheLivePageMoves() async {
            repository.latest = [page(100..<150)]
            repository.olderPages = [page(50..<100)]
            let store = ChatStore(groupID: "g1")
            await store.observe()
            await store.loadOlder()
            repository.latest = [page(103..<153, text: "new")]
            await store.observe()
            #expect(store.messages.map(\.id) == ids(50..<153))
            #expect(store.message(id: "m103")?.text == "new")
            #expect(store.canLoadOlder)
        }

        @Test func aGapStartsOverEvenWhenAnUnsentMessageOverlaps() async {
            let mine = ChatMessage(id: "mine", authorID: "pal", createdAt: Date(timeIntervalSince1970: 400), text: "x")
            repository.latest = [
                FeedPage(items: messages(1..<50) + [mine], isFull: true, isFromCache: true),
                FeedPage(items: messages(200..<249) + [mine], isFull: true, isFromCache: false),
            ]
            let store = ChatStore(groupID: "g1")
            await store.observe()
            #expect(store.messages.map(\.id) == ids(200..<249) + ["mine"])
            #expect(store.canLoadOlder)
        }

        @Test func aShortOlderPageFromTheCacheIsNotTheStart() async {
            repository.latest = [page(100..<150)]
            repository.olderPages = [page(95..<100, cached: true)]
            let store = ChatStore(groupID: "g1")
            await store.observe()
            await store.loadOlder()
            #expect(store.messages.first?.id == "m95")
            #expect(store.canLoadOlder)
        }
    }
}

struct EmojiCatalogTests {
    @Test func shipsEveryGroupWithoutSkinTones() {
        let catalog = EmojiCatalog.shared
        #expect(catalog.groups.map(\.id).count == 9)
        let all = catalog.groups.flatMap(\.emoji)
        #expect(all.count > 1500)
        #expect(all.contains { $0.character == "👍" })
        #expect(!all.contains { $0.character == "👍🏽" })
    }

    @Test func searchesByEveryWordOfTheName() {
        let catalog = EmojiCatalog(groups: [
            .init(id: "Smileys & Emotion", emoji: [
                .init(character: "😂", name: "face with tears of joy"),
                .init(character: "😭", name: "loudly crying face"),
            ]),
            .init(id: "Animals & Nature", emoji: [.init(character: "🦆", name: "duck")]),
        ])
        #expect(catalog.matching("JOY face").flatMap(\.emoji).map(\.character) == ["😂"])
        #expect(catalog.matching("face").map(\.id) == ["Smileys & Emotion"])
        #expect(catalog.matching("🦆").flatMap(\.emoji).map(\.character) == ["🦆"])
        #expect(catalog.matching("  ").count == 2)
        #expect(catalog.matching("unicorn").isEmpty)
    }
}
