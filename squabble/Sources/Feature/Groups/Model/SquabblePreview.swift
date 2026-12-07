import FactoryKit
import Observation

/// A squabble the user is invited to but hasn't joined, read for the read-only look inside
/// (docs/specs/groups.md, "Opening an invitation"). Its own listener, since the members query
/// that feeds `GroupsStore` leaves it out.
@Observable
final class SquabblePreview {
    private(set) var group: SquabbleGroup?
    /// The server answered, or the listener stopped: a missing group then means it's gone.
    private(set) var hasLoaded = false
    /// No answer yet after a moment, and then after a long while (most likely offline), as the
    /// chat's loading says (`ChatStore`). Never a failure: the squabble turns up once it gets through.
    private(set) var isTakingLong = false
    private(set) var seemsUnreachable = false

    private let groupID: String
    private let repository: GroupRepository

    init(groupID: String, repository: GroupRepository = Container.shared.groupRepository()) {
        self.groupID = groupID
        self.repository = repository
    }

    func observe() async {
        let patience = Task { [weak self] in
            try? await Task.sleep(for: ChatStore.serverPatience)
            guard !Task.isCancelled, self?.hasLoaded == false else { return }
            self?.isTakingLong = true
            try? await Task.sleep(for: ChatStore.unreachableAfter - ChatStore.serverPatience)
            guard !Task.isCancelled, self?.hasLoaded == false else { return }
            self?.seemsUnreachable = true
        }
        defer { patience.cancel() }
        do {
            for try await group in repository.groupChanges(id: groupID) {
                self.group = group
                hasLoaded = true
                patience.cancel()
            }
        } catch {
            // Refused once the invitation is gone, or the user joined (the members query has it then).
            guard !Task.isCancelled else { return }
            hasLoaded = true
        }
    }
}
