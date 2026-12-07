import FactoryKit
import Observation

/// A squabble the user is invited to but hasn't joined, read for the read-only look inside
/// (docs/specs/groups.md, "Opening an invitation"). Its own listener, since the members query
/// that feeds `GroupsStore` leaves it out.
@Observable
final class SquabblePreview {
    private(set) var group: SquabbleGroup?
    /// The first answer came, or the listener stopped: a missing group then means it's gone.
    private(set) var hasLoaded = false

    private let groupID: String
    private let repository: GroupRepository

    init(groupID: String, repository: GroupRepository = Container.shared.groupRepository()) {
        self.groupID = groupID
        self.repository = repository
    }

    func observe() async {
        do {
            for try await group in repository.groupChanges(id: groupID) {
                self.group = group
                hasLoaded = true
            }
        } catch {
            // Refused once the invitation is gone, or the user joined (the members query has it then).
            guard !Task.isCancelled else { return }
            hasLoaded = true
        }
    }
}
