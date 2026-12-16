import Foundation
@testable import squabble

final class FakeReminderRepository: ReminderRepository, @unchecked Sendable {
    var latest: [FeedPage<Reminder>] = [FeedPage(items: [], isFull: false, isFromCache: false)]
    private(set) var added: [Reminder] = []

    func latestReminders(in groupID: String, limit: Int) -> AsyncThrowingStream<FeedPage<Reminder>, Error> {
        let pages = latest
        return AsyncThrowingStream { continuation in
            pages.forEach { continuation.yield($0) }
            continuation.finish()
        }
    }

    func reminders(in groupID: String, before date: Date, limit: Int) async throws -> FeedPage<Reminder> {
        FeedPage(items: [], isFull: false, isFromCache: false)
    }

    func cachedReminders(in groupID: String, limit: Int) async throws -> FeedPage<Reminder> {
        FeedPage(items: [], isFull: false, isFromCache: true)
    }

    func newReminderID(in groupID: String) -> String { "r\(added.count + 1)" }
    func add(_ reminder: Reminder, in groupID: String) throws { added.append(reminder) }
    func addClaimNudge(_ reminder: Reminder, billTitle: String, in groupID: String) throws { added.append(reminder) }
    func setReaction(_ emoji: String?, by uid: String, on reminderID: String, in groupID: String) throws {}
}
