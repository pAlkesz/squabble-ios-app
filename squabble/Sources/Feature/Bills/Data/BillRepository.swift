import Foundation

/// A squabble's bills. Writes land in the local cache straight away and sync later, and each
/// marks the squabble as just active.
nonisolated protocol BillRepository: Sendable {
    /// The latest `limit` bills by when they were added, oldest first, then every change.
    func latestBills(in groupID: String, limit: Int) -> AsyncThrowingStream<FeedPage<Bill>, Error>
    func bills(in groupID: String, before date: Date, limit: Int) async throws -> FeedPage<Bill>
    /// The squabble's open bills, however old, then every change: for the waiting-on-you bar.
    func openBills(in groupID: String) -> AsyncThrowingStream<[Bill], Error>
    func add(_ bill: Bill, in groupID: String) throws
    func update(_ bill: Bill, in groupID: String) throws
    func delete(_ bill: Bill, by uid: String, in groupID: String) throws
    /// Someone's items on an open bill, the whole list at once; empty is "I had nothing". Not
    /// activity: the lists don't move.
    func claim(_ itemIDs: Set<String>, for uid: String, on billID: String, in groupID: String) throws
    /// Closes an open bill early: what's unclaimed stays on the payer.
    func close(_ bill: Bill, by uid: String, in groupID: String) throws
    /// Sets the user's reaction, or clears it with nil. Not activity: the lists don't move.
    func setReaction(_ emoji: String?, by uid: String, on billID: String, in groupID: String) throws
}
