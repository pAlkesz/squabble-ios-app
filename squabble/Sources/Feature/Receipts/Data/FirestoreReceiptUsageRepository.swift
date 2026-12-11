import FirebaseAuth
import FirebaseCore
import FirebaseFirestore

nonisolated struct FirestoreReceiptUsageRepository: ReceiptUsageRepository {
    func todaysUsage() async -> ReceiptScanUsage? {
        guard FirebaseApp.app() != nil, let uid = Auth.auth().currentUser?.uid else { return nil }
        // One read each time the scan page opens; the cache answers offline.
        guard let snapshot = try? await Firestore.firestore()
            .document("users/\(uid)/usage/receiptScans")
            .getDocument()
        else { return nil }
        guard let data = snapshot.data() else { return snapshot.exists ? nil : .none }
        return ReceiptScanUsage(
            day: data["day"] as? String,
            count: (data["count"] as? NSNumber)?.intValue ?? 0
        )
    }
}
