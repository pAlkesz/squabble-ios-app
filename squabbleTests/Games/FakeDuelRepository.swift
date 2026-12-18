import Foundation
@testable import squabble

final class FakeDuelRepository: DuelRepository, @unchecked Sendable {
    var latest: [Duel] = []
    var question = DuelQuestion(index: 0, count: 3, question: "Q?", choices: ["a", "b", "c", "d"], timeLimit: .seconds(20), remaining: .seconds(20))
    private(set) var objections: [(billID: String, language: String)] = []
    private(set) var answers: [Int?] = []
    private(set) var seen: [String] = []
    var failure: DuelError?

    func duels(in groupID: String, limit: Int) -> AsyncThrowingStream<[Duel], Error> {
        let duels = latest
        return AsyncThrowingStream { continuation in
            continuation.yield(duels)
            continuation.finish()
        }
    }

    func object(to billID: String, in groupID: String, language: String) async throws(DuelError) -> (duelID: String, question: DuelQuestion) {
        if let failure { throw failure }
        objections.append((billID, language))
        return ("d-new", question)
    }

    func nextQuestion(in duelID: String, groupID: String, language: String) async throws(DuelError) -> DuelQuestion? {
        if let failure { throw failure }
        return question
    }

    func answer(_ choice: Int?, in duelID: String, groupID: String) async throws(DuelError) -> DuelAnswerResult {
        if let failure { throw failure }
        answers.append(choice)
        return DuelAnswerResult(isCorrect: choice == 0, correctChoice: 0, ranOut: false, isFinished: false, status: .open)
    }

    func decline(_ duelID: String, in groupID: String) async throws(DuelError) {}
    func withdraw(_ duelID: String, in groupID: String) async throws(DuelError) {}
    func markVerdictSeen(_ duelID: String, by uid: String, in groupID: String) throws { seen.append(duelID) }
}
