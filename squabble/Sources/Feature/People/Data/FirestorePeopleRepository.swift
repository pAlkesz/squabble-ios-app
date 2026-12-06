import FirebaseCore
import FirebaseFirestore

/// `users/{uid}/people`, readable only by its owner and written only by `linkPeople` and
/// `updatePeopleCopies`.
nonisolated final class FirestorePeopleRepository: PeopleRepository {
    private var db: Firestore? {
        FirebaseApp.app() == nil ? nil : Firestore.firestore()
    }

    func peopleChanges(for uid: String) -> AsyncThrowingStream<[Person], Error> {
        guard let db else {
            return AsyncThrowingStream { $0.finish(throwing: ProfileError.unavailable) }
        }
        let query = db.collection("users").document(uid).collection("people")
            .order(by: Person.Field.lastSharedAt, descending: true)
        return AsyncThrowingStream { continuation in
            nonisolated(unsafe) let registration = query.addSnapshotListener { snapshot, error in
                if let error {
                    continuation.finish(throwing: error)
                    return
                }
                guard let snapshot else { return }
                continuation.yield(snapshot.documents.map { document in
                    let data = document.data().mapValues { ($0 as? Timestamp)?.dateValue() ?? $0 }
                    return Person(id: document.documentID, firestoreData: data)
                })
            }
            continuation.onTermination = { _ in registration.remove() }
        }
    }
}
