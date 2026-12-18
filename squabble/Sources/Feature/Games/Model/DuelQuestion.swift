import Foundation

/// A question as the server hands it out: one at a time, in the player's language, with its
/// clock already running.
nonisolated struct DuelQuestion: Equatable, Sendable {
    /// 0, 1 or 2.
    let index: Int
    let count: Int
    let question: String
    let choices: [String]
    let timeLimit: Duration
    /// What was left when the server sent it: less than the limit for one asked before.
    let remaining: Duration
}

/// What the server says about an answer.
nonisolated struct DuelAnswerResult: Equatable, Sendable {
    let isCorrect: Bool
    let correctChoice: Int
    /// Answered after the clock ran out: it counts as wrong.
    let ranOut: Bool
    /// That was the player's last question.
    let isFinished: Bool
    /// The duel's status after it: `decided` when this answer settled it.
    let status: Duel.Status
}
