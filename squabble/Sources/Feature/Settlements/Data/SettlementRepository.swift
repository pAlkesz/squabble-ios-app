import Foundation

/// A squabble's settlements. Writes land in the local cache straight away and sync later, and
/// recording or deleting one marks the squabble as just active.
nonisolated protocol SettlementRepository: Sendable {
    /// The latest `limit` settlements by when they were recorded, oldest first, then every change.
    func latestSettlements(in groupID: String, limit: Int) -> AsyncThrowingStream<FeedPage<Settlement>, Error>
    func settlements(in groupID: String, before date: Date, limit: Int) async throws -> FeedPage<Settlement>
    /// The latest `limit` this device already has, newest first, without asking the server.
    func cachedSettlements(in groupID: String, limit: Int) async throws -> FeedPage<Settlement>
    func newSettlementID(in groupID: String) -> String
    func add(_ settlement: Settlement, in groupID: String) throws
    func delete(_ settlement: Settlement, by uid: String, in groupID: String) throws
    /// Sets the user's reaction, or clears it with nil. Not activity: the lists don't move.
    func setReaction(_ emoji: String?, by uid: String, on settlementID: String, in groupID: String) throws
}
