import FactoryKit
import Foundation
import Observation

/// The user's own messages from the moment they're sent until the server has them, app-wide,
/// so a refused one is still there after leaving the squabble and coming back (not after the
/// app quits: it lives in memory). Firestore's cache shows a message while it's on its way, but
/// takes a refused one straight back out, and the gap between that and the refusal arriving made
/// the row blink out and back; holding a copy throughout keeps it on screen.
@Observable
final class ChatOutbox {
    /// By squabble, then by message id.
    private var messages: [String: [String: ChatMessage]] = [:]

    @ObservationIgnored @Injected(\.chatRepository) private var repository

    /// What's on its way or refused in a squabble, in no particular order.
    func messages(in groupID: String) -> [ChatMessage] {
        messages[groupID].map { Array($0.values) } ?? []
    }

    func message(id: String, in groupID: String) -> ChatMessage? {
        messages[groupID]?[id]
    }

    /// Fire and forget: the cache shows it at once, and only a refusal comes back here.
    func send(_ message: ChatMessage, in groupID: String) {
        var pending = message
        // A refused one tried again keeps its failedAt, and with it its line ("Sending…").
        pending.isPending = true
        messages[groupID, default: [:]][message.id] = pending
        let repository = repository
        Task { [weak self] in
            do {
                try await repository.send(pending, in: groupID)
                self?.messages[groupID]?[message.id] = nil
            } catch {
                var failed = pending
                failed.isPending = false
                failed.failedAt = .now
                self?.messages[groupID, default: [:]][message.id] = failed
            }
        }
    }

    /// Under the same id, so it can't arrive twice. It stays on screen, as on its way again.
    func retry(_ message: ChatMessage, in groupID: String) {
        guard messages[groupID]?[message.id]?.isFailed == true else { return }
        send(message, in: groupID)
    }

    func discard(_ message: ChatMessage, in groupID: String) {
        messages[groupID]?[message.id] = nil
    }
}
