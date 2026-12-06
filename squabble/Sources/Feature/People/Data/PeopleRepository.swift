/// The signed-in user's People list. Read-only: only Cloud Functions write it.
nonisolated protocol PeopleRepository: Sendable {
    /// Most recently shared first, from the cache first, then every change.
    func peopleChanges(for uid: String) -> AsyncThrowingStream<[Person], Error>
}
