import FirebaseCore
import FirebaseFirestore

/// `groups/{gid}/settlements`; `firestore.rules` enforces the shape, and the
/// `updateBalancesForSettlement` function counts them into the group's balances.
nonisolated final class FirestoreSettlementRepository: SettlementRepository {
    private var db: Firestore? {
        FirebaseApp.app() == nil ? nil : Firestore.firestore()
    }

    private func settlements(_ db: Firestore, _ groupID: String) -> CollectionReference {
        db.collection("groups").document(groupID).collection("settlements")
    }

    func latestSettlements(in groupID: String, limit: Int) -> AsyncThrowingStream<FeedPage<Settlement>, Error> {
        guard let db else {
            return AsyncThrowingStream { $0.finish(throwing: GroupError.unavailable) }
        }
        let query = settlements(db, groupID).order(by: Settlement.Field.createdAt, descending: true).limit(to: limit)
        return AsyncThrowingStream { continuation in
            // Metadata changes too, so "not sent yet" clears once the server has one.
            nonisolated(unsafe) let registration = query.addSnapshotListener(includeMetadataChanges: true) { snapshot, error in
                if let error {
                    continuation.finish(throwing: error)
                    return
                }
                guard let snapshot else { return }
                continuation.yield(Self.page(from: snapshot, limit: limit))
            }
            continuation.onTermination = { _ in registration.remove() }
        }
    }

    func settlements(in groupID: String, before date: Date, limit: Int) async throws -> FeedPage<Settlement> {
        guard let db else { throw GroupError.unavailable }
        let snapshot = try await settlements(db, groupID)
            .order(by: Settlement.Field.createdAt, descending: true)
            .whereField(Settlement.Field.createdAt, isLessThan: Timestamp(date: date))
            .limit(to: limit)
            .getDocuments()
        return Self.page(from: snapshot, limit: limit)
    }

    func cachedSettlements(in groupID: String, limit: Int) async throws -> FeedPage<Settlement> {
        guard let db else { throw GroupError.unavailable }
        let snapshot = try await settlements(db, groupID)
            .order(by: Settlement.Field.createdAt, descending: true)
            .limit(to: limit)
            .getDocuments(source: .cache)
        return Self.page(from: snapshot, limit: limit)
    }

    func newSettlementID(in groupID: String) -> String {
        guard let db else { return UUID().uuidString }
        return settlements(db, groupID).document().documentID
    }

    func add(_ settlement: Settlement, in groupID: String) throws {
        var data = settlement.firestoreData
        data[Settlement.Field.createdAt] = FieldValue.serverTimestamp()
        data[Settlement.Field.updatedAt] = FieldValue.serverTimestamp()
        let activity = SquabbleActivity.settlement(.settlementAdded, settlement, by: settlement.createdBy)
        try write(in: groupID, activity: activity, "Recording a settlement failed") { batch, settlements in
            batch.setData(data, forDocument: settlements.document(settlement.id))
        }
    }

    func delete(_ settlement: Settlement, by uid: String, in groupID: String) throws {
        let activity = SquabbleActivity.settlement(.settlementDeleted, settlement, by: uid)
        try write(in: groupID, activity: activity, "Deleting a settlement failed") { batch, settlements in
            batch.updateData([
                Settlement.Field.deletedAt: FieldValue.serverTimestamp(),
                Settlement.Field.updatedBy: uid,
                Settlement.Field.updatedAt: FieldValue.serverTimestamp(),
            ], forDocument: settlements.document(settlement.id))
        }
    }

    func setReaction(_ emoji: String?, by uid: String, on settlementID: String, in groupID: String) throws {
        guard let db else { throw GroupError.unavailable }
        let field = FieldPath([Settlement.Field.reactions, uid])
        settlements(db, groupID).document(settlementID).updateData([field: emoji ?? FieldValue.delete()]) { error in
            if let error { AppLog.error(error, "Settlement reaction failed") }
        }
    }

    private func write(
        in groupID: String,
        activity: SquabbleActivity,
        _ context: String,
        _ change: (WriteBatch, CollectionReference) -> Void
    ) throws {
        guard let db else { throw GroupError.unavailable }
        let batch = db.batch()
        change(batch, settlements(db, groupID))
        batch.updateData(
            [
                SquabbleGroup.Field.updatedAt: FieldValue.serverTimestamp(),
                SquabbleGroup.Field.lastActivity: activity.firestoreData,
            ],
            forDocument: db.collection("groups").document(groupID)
        )
        batch.commit { error in
            if let error { AppLog.error(error, context) }
        }
    }

    private static func page(from snapshot: QuerySnapshot, limit: Int) -> FeedPage<Settlement> {
        FeedPage(
            items: snapshot.documents.reversed().compactMap(settlement(from:)),
            isFull: snapshot.documents.count >= limit,
            isFromCache: snapshot.metadata.isFromCache
        )
    }

    private static func settlement(from document: QueryDocumentSnapshot) -> Settlement? {
        // Estimated, so one recorded offline sorts and shows as "now".
        var data = document.data(with: .estimate)
        for key in [Settlement.Field.createdAt, Settlement.Field.updatedAt, Settlement.Field.deletedAt] {
            if let timestamp = data[key] as? Timestamp { data[key] = timestamp.dateValue() }
        }
        return Settlement(id: document.documentID, firestoreData: data, isPending: document.metadata.hasPendingWrites)
    }
}
