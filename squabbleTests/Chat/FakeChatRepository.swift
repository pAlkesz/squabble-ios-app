import Foundation
@testable import squabble

final class FakeChatRepository: ChatRepository, @unchecked Sendable {
    var latest: [FeedPage<ChatMessage>] = []
    var latestError: Error?
    var olderPages: [FeedPage<ChatMessage>] = []
    private(set) var sent: [ChatMessage] = []
    private(set) var reactions: [(emoji: String?, uid: String, messageID: String)] = []
    private(set) var deleted: [String] = []
    private(set) var replacedActivities: [SquabbleActivity?] = []
    private var nextID = 0

    func latestMessages(in groupID: String, limit: Int) -> AsyncThrowingStream<FeedPage<ChatMessage>, Error> {
        let pages = latest
        let error = latestError
        return AsyncThrowingStream { continuation in
            pages.forEach { continuation.yield($0) }
            continuation.finish(throwing: error)
        }
    }

    func messages(in groupID: String, before date: Date, limit: Int) async throws -> FeedPage<ChatMessage> {
        olderPages.isEmpty ? FeedPage(items: [], isFull: false, isFromCache: false) : olderPages.removeFirst()
    }

    var sendError: Error?

    func send(_ message: ChatMessage, in groupID: String) async throws {
        sent.append(message)
        if let sendError { throw sendError }
    }

    func setReaction(_ emoji: String?, by uid: String, on messageID: String, in groupID: String) throws {
        reactions.append((emoji, uid, messageID))
    }

    func delete(_ messageID: String, in groupID: String, replacingActivity activity: SquabbleActivity?) throws {
        deleted.append(messageID)
        replacedActivities.append(activity)
    }
    func report(_ message: ChatMessage, reason: ChatReportReason, in groupID: String, by uid: String) throws {}

    func newMessageID(in groupID: String) -> String {
        nextID += 1
        return "new\(nextID)"
    }
}
