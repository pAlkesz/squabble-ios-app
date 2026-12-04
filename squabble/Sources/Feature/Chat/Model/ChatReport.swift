import Foundation

/// What `ChatReportSheet` hands back: why, and for the reasons that need explaining, the user's
/// own words.
nonisolated struct ChatReport: Equatable, Sendable {
    static let maxNoteLength = 500

    let reason: ChatReportReason
    /// Trimmed; nil when empty or for a reason that takes no note.
    let note: String?

    init(reason: ChatReportReason, note: String? = nil) {
        self.reason = reason
        let trimmed = note?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        self.note = reason.takesNote && !trimmed.isEmpty ? String(trimmed.prefix(Self.maxNoteLength)) : nil
    }

    /// The fields every report document shares.
    var firestoreFields: [String: Any] {
        var fields: [String: Any] = ["reason": reason.rawValue]
        if let note { fields["note"] = note }
        return fields
    }
}
