import Foundation

/// A squabble's reminders. Writes land in the local cache straight away and sync later, and
/// sending one marks the squabble as just active.
nonisolated protocol ReminderRepository: Sendable {
    /// The latest `limit` reminders by when they were sent, oldest first, then every change.
    func latestReminders(in groupID: String, limit: Int) -> AsyncThrowingStream<FeedPage<Reminder>, Error>
    func reminders(in groupID: String, before date: Date, limit: Int) async throws -> FeedPage<Reminder>
    /// The latest `limit` this device already has, newest first, without asking the server.
    func cachedReminders(in groupID: String, limit: Int) async throws -> FeedPage<Reminder>
    func newReminderID(in groupID: String) -> String
    func add(_ reminder: Reminder, in groupID: String) throws
    /// A nudge to claim items on an open bill, whose title the squabble lists show.
    func addClaimNudge(_ reminder: Reminder, billTitle: String, in groupID: String) throws
    /// Sets the user's reaction, or clears it with nil. Not activity: the lists don't move.
    func setReaction(_ emoji: String?, by uid: String, on reminderID: String, in groupID: String) throws
}
