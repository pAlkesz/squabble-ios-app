import FactoryKit
import Observation

/// The signed-in user's People list, kept live for as long as home is up and shared with the
/// pages pushed from it.
@Observable
final class PeopleStore {
    /// Most recently shared first.
    private(set) var people: [Person] = []
    private(set) var hasLoaded = false

    private let repository: PeopleRepository

    init(repository: PeopleRepository = Container.shared.peopleRepository()) {
        self.repository = repository
    }

    func person(id: String) -> Person? {
        people.first { $0.id == id }
    }

    func observe(uid: String) async {
        do {
            for try await people in repository.peopleChanges(for: uid) {
                self.people = people
                hasLoaded = true
            }
        } catch {
            // Signing out kills the listener with a permission error; that's not a failure.
            guard !Task.isCancelled else { return }
            AppLog.error(error, "People listener failed")
        }
    }
}
