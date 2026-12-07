import FirebaseCore
import FirebaseFirestore

nonisolated final class FirestoreGroupPaymentRepository: GroupPaymentRepository {
    func paymentMethods(in groupID: String) -> AsyncThrowingStream<[String: [PaymentMethod]], Error> {
        guard FirebaseApp.app() != nil else {
            return AsyncThrowingStream { $0.finish(throwing: GroupError.unavailable) }
        }
        let collection = Firestore.firestore().collection("groups").document(groupID).collection("payments")
        return AsyncThrowingStream { continuation in
            nonisolated(unsafe) let registration = collection.addSnapshotListener { snapshot, error in
                if let error {
                    continuation.finish(throwing: error)
                    return
                }
                guard let snapshot else { return }
                continuation.yield(Dictionary(uniqueKeysWithValues: snapshot.documents.map { document in
                    let methods = document.get("methods") as? [[String: Any]] ?? []
                    return (document.documentID, methods.compactMap(PaymentMethod.init(firestoreData:)))
                }))
            }
            continuation.onTermination = { _ in registration.remove() }
        }
    }
}
