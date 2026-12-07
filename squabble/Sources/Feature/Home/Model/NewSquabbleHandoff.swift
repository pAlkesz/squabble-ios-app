import Observation

/// The squabble just created from home, so its page opens the add members sheet once to get
/// people in early. An object in the environment rather than a parameter: the navigation
/// destination builds the page from state as it was before the push.
@MainActor
@Observable
final class NewSquabbleHandoff {
    var groupID: String?

    /// True once for the squabble just created, then forgotten.
    func take(_ id: String) -> Bool {
        guard groupID == id else { return false }
        groupID = nil
        return true
    }
}
