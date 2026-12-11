import Foundation
@testable import squabble

final class FakeSettlementRepository: SettlementRepository, @unchecked Sendable {
    var latest: [FeedPage<Settlement>] = [FeedPage(items: [], isFull: false, isFromCache: false)]
    private(set) var added: [Settlement] = []
    private(set) var deleted: [String] = []
    private(set) var reactions: [(emoji: String?, uid: String, settlementID: String)] = []

    func latestSettlements(in groupID: String, limit: Int) -> AsyncThrowingStream<FeedPage<Settlement>, Error> {
        let pages = latest
        return AsyncThrowingStream { continuation in
            pages.forEach { continuation.yield($0) }
            continuation.finish()
        }
    }

    func settlements(in groupID: String, before date: Date, limit: Int) async throws -> FeedPage<Settlement> {
        FeedPage(items: [], isFull: false, isFromCache: false)
    }

    func cachedSettlements(in groupID: String, limit: Int) async throws -> FeedPage<Settlement> {
        FeedPage(items: [], isFull: false, isFromCache: true)
    }

    func newSettlementID(in groupID: String) -> String { "s\(added.count + 1)" }
    func add(_ settlement: Settlement, in groupID: String) throws { added.append(settlement) }
    func delete(_ settlement: Settlement, by uid: String, in groupID: String) throws { deleted.append(settlement.id) }
    func setReaction(_ emoji: String?, by uid: String, on settlementID: String, in groupID: String) throws {
        reactions.append((emoji, uid, settlementID))
    }
}
