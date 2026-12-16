import Foundation
@testable import squabble

final class FakeDuelRepository: DuelRepository, @unchecked Sendable {
    var latest: [FeedPage<Duel>] = [FeedPage(items: [], isFull: false, isFromCache: false)]
    private(set) var objections: [(billID: String, move: DuelMove)] = []
    var failure: DuelError?

    func latestDuels(in groupID: String, limit: Int) -> AsyncThrowingStream<FeedPage<Duel>, Error> {
        let pages = latest
        return AsyncThrowingStream { continuation in
            pages.forEach { continuation.yield($0) }
            continuation.finish()
        }
    }

    func duels(in groupID: String, before date: Date, limit: Int) async throws -> FeedPage<Duel> {
        FeedPage(items: [], isFull: false, isFromCache: false)
    }

    func object(to billID: String, with move: DuelMove, in groupID: String) async throws(DuelError) {
        if let failure { throw failure }
        objections.append((billID, move))
    }

    func play(_ move: DuelMove, in duelID: String, groupID: String) async throws(DuelError) {
        if let failure { throw failure }
    }

    func decline(_ duelID: String, in groupID: String) async throws(DuelError) {}
    func withdraw(_ duelID: String, in groupID: String) async throws(DuelError) {}
    func setReaction(_ emoji: String?, by uid: String, on duelID: String, in groupID: String) throws {}
}
