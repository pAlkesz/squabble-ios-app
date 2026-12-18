import Foundation

/// A squabble's duels: read live from Firestore, played only through Cloud Functions, which ask
/// the questions, keep the clock and decide (docs/specs/games.md). Every answer needs a connection.
nonisolated protocol DuelRepository: Sendable {
    /// The squabble's latest `limit` duels, newest first, then every change.
    func duels(in groupID: String, limit: Int) -> AsyncThrowingStream<[Duel], Error>
    /// Objects to a bill, which asks the challenger their first question.
    func object(to billID: String, in groupID: String, language: String) async throws(DuelError) -> (duelID: String, question: DuelQuestion)
    /// The user's current or next question; nil once they've answered all three.
    func nextQuestion(in duelID: String, groupID: String, language: String) async throws(DuelError) -> DuelQuestion?
    /// Nil when the clock ran out before the user picked.
    func answer(_ choice: Int?, in duelID: String, groupID: String) async throws(DuelError) -> DuelAnswerResult
    /// The payer won't play.
    func decline(_ duelID: String, in groupID: String) async throws(DuelError)
    /// The challenger takes it back.
    func withdraw(_ duelID: String, in groupID: String) async throws(DuelError)
    /// The user, a player, has opened the verdict.
    func markVerdictSeen(_ duelID: String, by uid: String, in groupID: String) throws
}
