import Foundation

/// Someone the user has shared a squabble with, from their People list
/// (`users/{uid}/people/{id}`, kept by Cloud Functions). See docs/specs/people.md.
nonisolated struct Person: Identifiable, Equatable, Sendable {
    let id: String
    var displayName: String
    var handle: Handle?
    var avatar: Avatar
    var firstSharedAt: Date?
    var lastSharedAt: Date?
}
