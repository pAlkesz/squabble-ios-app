import FirebaseCore
import FirebaseFirestore

/// `users/{uid}/invitations`, which only its owner reads or deletes and only `addMember` writes.
nonisolated final class FirestoreInvitationRepository: InvitationRepository {
    private var db: Firestore? {
        FirebaseApp.app() == nil ? nil : Firestore.firestore()
    }

    func invitationChanges(for uid: String) -> AsyncThrowingStream<[SquabbleInvitation], Error> {
        guard let db else {
            return AsyncThrowingStream { $0.finish(throwing: GroupError.unavailable) }
        }
        let query = Self.invitations(of: uid, in: db).order(by: "invitedAt", descending: true)
        return AsyncThrowingStream { continuation in
            nonisolated(unsafe) let registration = query.addSnapshotListener { snapshot, error in
                if let error {
                    continuation.finish(throwing: error)
                    return
                }
                guard let snapshot else { return }
                continuation.yield(snapshot.documents.compactMap { document in
                    let data = document.data().mapValues { ($0 as? Timestamp)?.dateValue() ?? $0 }
                    return SquabbleInvitation(id: document.documentID, firestoreData: data)
                })
            }
            continuation.onTermination = { _ in registration.remove() }
        }
    }

    func decline(_ groupID: String, uid: String) throws {
        guard let db else { throw GroupError.unavailable }
        Self.invitations(of: uid, in: db).document(groupID).delete { error in
            if let error { AppLog.error(error, "Declining an invitation failed") }
        }
    }

    private static func invitations(of uid: String, in db: Firestore) -> CollectionReference {
        db.collection("users").document(uid).collection("invitations")
    }
}
