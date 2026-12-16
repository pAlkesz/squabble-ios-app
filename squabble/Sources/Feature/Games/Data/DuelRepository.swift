import Foundation

/// A squabble's duels: read live from Firestore, played only through Cloud Functions, which
/// decide them (docs/specs/games.md). Every move needs a connection.
nonisolated protocol DuelRepository: Sendable {
    /// The latest `limit` duels by when they started, oldest first, then every change.
    func latestDuels(in groupID: String, limit: Int) -> AsyncThrowingStream<FeedPage<Duel>, Error>
    func duels(in groupID: String, before date: Date, limit: Int) async throws -> FeedPage<Duel>
    /// Objects to a bill with the challenger's first move.
    func object(to billID: String, with move: DuelMove, in groupID: String) async throws(DuelError)
    func play(_ move: DuelMove, in duelID: String, groupID: String) async throws(DuelError)
    /// The payer won't play.
    func decline(_ duelID: String, in groupID: String) async throws(DuelError)
    /// The challenger takes it back.
    func withdraw(_ duelID: String, in groupID: String) async throws(DuelError)
    /// Sets the user's reaction, or clears it with nil.
    func setReaction(_ emoji: String?, by uid: String, on duelID: String, in groupID: String) throws
}
