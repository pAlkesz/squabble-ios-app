import Foundation

/// A decided duel's quizzes, side by side: the three questions, and how each player answered.
nonisolated struct DuelReveal: Equatable, Sendable {
    struct Question: Equatable, Sendable {
        let id: String
        let correct: Int
        /// By language code ("en", "hu").
        let text: [String: Text]

        struct Text: Equatable, Sendable {
            let question: String
            let choices: [String]
        }

        /// In the reader's language, else English.
        func text(in language: String) -> Text? {
            text[language] ?? text["en"]
        }
    }

    struct Answer: Equatable, Sendable {
        /// Nil when the time ran out.
        let choice: Int?
        let isCorrect: Bool
        let milliseconds: Int
    }

    let questions: [Question]
    let answers: [String: [Answer]]
    let scores: [String: DuelScore]
}
