import Foundation

/// Mapping from `groups/{gid}/duels/{id}` and the duel callables' answers, free of Firebase
/// types; the adapter converts timestamps.
nonisolated extension Duel {
    enum Field {
        static let game = "game"
        static let billID = "billId"
        static let billTitle = "billTitle"
        static let challengerID = "challengerId"
        static let defenderID = "defenderId"
        static let status = "status"
        static let progress = "progress"
        static let result = "result"
        static let lapsed = "lapsed"
        static let cancelReason = "cancelReason"
        static let revealed = "revealed"
        static let seenBy = "seenBy"
        static let createdAt = "createdAt"
        static let decidedAt = "decidedAt"
        static let expiresAt = "expiresAt"
    }

    /// Nil for a kind, game or status this app doesn't know, which it then ignores. The
    /// rock-paper-scissors duels from before trivia are among them.
    init?(id: String, firestoreData data: [String: Any]) {
        guard data["kind"] as? String == "objection",
              data[Field.game] as? String == "trivia",
              let billID = data[Field.billID] as? String,
              let challenger = data[Field.challengerID] as? String,
              let defender = data[Field.defenderID] as? String,
              let status = (data[Field.status] as? String).flatMap(Status.init(rawValue:))
        else { return nil }
        self.init(
            id: id,
            billID: billID,
            billTitle: data[Field.billTitle] as? String ?? "",
            challengerID: challenger,
            defenderID: defender,
            status: status,
            progress: (data[Field.progress] as? [String: Any] ?? [:]).compactMapValues { ($0 as? NSNumber)?.intValue },
            result: (data[Field.result] as? String).flatMap(Result.init(rawValue:)),
            lapsed: data[Field.lapsed] as? Bool ?? false,
            cancelReason: (data[Field.cancelReason] as? String).flatMap(CancelReason.init(rawValue:)),
            reveal: (data[Field.revealed] as? [String: Any]).flatMap(DuelReveal.init(firestoreData:)),
            seenBy: data[Field.seenBy] as? [String] ?? [],
            createdAt: data[Field.createdAt] as? Date,
            decidedAt: data[Field.decidedAt] as? Date,
            expiresAt: data[Field.expiresAt] as? Date
        )
    }
}

nonisolated extension DuelReveal {
    init?(firestoreData data: [String: Any]) {
        guard let rawQuestions = data["questions"] as? [[String: Any]] else { return nil }
        let questions = rawQuestions.compactMap { raw -> Question? in
            guard let id = raw["id"] as? String, let correct = (raw["correct"] as? NSNumber)?.intValue else { return nil }
            var text: [String: Question.Text] = [:]
            for language in ["en", "hu"] {
                guard let side = raw[language] as? [String: Any],
                      let question = side["question"] as? String,
                      let choices = side["choices"] as? [String], choices.count == 4
                else { continue }
                text[language] = Question.Text(question: question, choices: choices)
            }
            return text.isEmpty ? nil : Question(id: id, correct: correct, text: text)
        }
        let answers = (data["answers"] as? [String: Any] ?? [:]).compactMapValues { value -> [Answer]? in
            (value as? [[String: Any]])?.map { raw in
                Answer(
                    choice: (raw["choice"] as? NSNumber)?.intValue,
                    isCorrect: raw["correct"] as? Bool ?? false,
                    milliseconds: (raw["ms"] as? NSNumber)?.intValue ?? 0
                )
            }
        }
        let scores = (data["scores"] as? [String: Any] ?? [:]).compactMapValues { value -> DuelScore? in
            guard let raw = value as? [String: Any],
                  let correct = (raw["correct"] as? NSNumber)?.intValue,
                  let ms = (raw["ms"] as? NSNumber)?.intValue
            else { return nil }
            return DuelScore(correct: correct, milliseconds: ms)
        }
        self.init(questions: questions, answers: answers, scores: scores)
    }
}

nonisolated extension DuelQuestion {
    /// From the callables' `question`.
    init?(callableData data: Any?) {
        guard let data = data as? [String: Any],
              let index = (data["index"] as? NSNumber)?.intValue,
              let question = data["question"] as? String,
              let choices = data["choices"] as? [String], choices.count == 4,
              let limit = (data["timeLimitMs"] as? NSNumber)?.intValue,
              let remaining = (data["remainingMs"] as? NSNumber)?.intValue
        else { return nil }
        self.init(
            index: index,
            count: (data["count"] as? NSNumber)?.intValue ?? Duel.questionCount,
            question: question,
            choices: choices,
            timeLimit: .milliseconds(limit),
            remaining: .milliseconds(remaining)
        )
    }
}

nonisolated extension DuelAnswerResult {
    init?(callableData data: Any?) {
        guard let data = data as? [String: Any],
              let status = (data["status"] as? String).flatMap(Duel.Status.init(rawValue:))
        else { return nil }
        self.init(
            isCorrect: data["correct"] as? Bool ?? false,
            correctChoice: (data["correctChoice"] as? NSNumber)?.intValue ?? -1,
            ranOut: data["ranOut"] as? Bool ?? false,
            isFinished: data["finished"] as? Bool ?? false,
            status: status
        )
    }
}
