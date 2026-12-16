import FirebaseCore
import FirebaseFirestore

/// `groups/{gid}/reminders`; `firestore.rules` enforces the shape.
nonisolated final class FirestoreReminderRepository: ReminderRepository {
    private var db: Firestore? {
        FirebaseApp.app() == nil ? nil : Firestore.firestore()
    }

    private func reminders(_ db: Firestore, _ groupID: String) -> CollectionReference {
        db.collection("groups").document(groupID).collection("reminders")
    }

    func latestReminders(in groupID: String, limit: Int) -> AsyncThrowingStream<FeedPage<Reminder>, Error> {
        guard let db else {
            return AsyncThrowingStream { $0.finish(throwing: GroupError.unavailable) }
        }
        let query = reminders(db, groupID).order(by: Reminder.Field.createdAt, descending: true).limit(to: limit)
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

    func reminders(in groupID: String, before date: Date, limit: Int) async throws -> FeedPage<Reminder> {
        guard let db else { throw GroupError.unavailable }
        let snapshot = try await reminders(db, groupID)
            .order(by: Reminder.Field.createdAt, descending: true)
            .whereField(Reminder.Field.createdAt, isLessThan: Timestamp(date: date))
            .limit(to: limit)
            .getDocuments()
        return Self.page(from: snapshot, limit: limit)
    }

    func cachedReminders(in groupID: String, limit: Int) async throws -> FeedPage<Reminder> {
        guard let db else { throw GroupError.unavailable }
        let snapshot = try await reminders(db, groupID)
            .order(by: Reminder.Field.createdAt, descending: true)
            .limit(to: limit)
            .getDocuments(source: .cache)
        return Self.page(from: snapshot, limit: limit)
    }

    func newReminderID(in groupID: String) -> String {
        guard let db else { return UUID().uuidString }
        return reminders(db, groupID).document().documentID
    }

    func add(_ reminder: Reminder, in groupID: String) throws {
        try add(reminder, activity: .reminder(reminder), in: groupID)
    }

    func addClaimNudge(_ reminder: Reminder, billTitle: String, in groupID: String) throws {
        try add(reminder, activity: .reminder(reminder, billTitle: billTitle), in: groupID)
    }

    private func add(_ reminder: Reminder, activity: SquabbleActivity, in groupID: String) throws {
        guard let db else { throw GroupError.unavailable }
        var data = reminder.firestoreData
        data[Reminder.Field.createdAt] = FieldValue.serverTimestamp()
        let batch = db.batch()
        batch.setData(data, forDocument: reminders(db, groupID).document(reminder.id))
        batch.updateData(
            [
                SquabbleGroup.Field.updatedAt: FieldValue.serverTimestamp(),
                SquabbleGroup.Field.lastActivity: activity.firestoreData,
            ],
            forDocument: db.collection("groups").document(groupID)
        )
        batch.commit { error in
            if let error { AppLog.error(error, "Sending a reminder failed") }
        }
    }

    func setReaction(_ emoji: String?, by uid: String, on reminderID: String, in groupID: String) throws {
        guard let db else { throw GroupError.unavailable }
        let field = FieldPath([Reminder.Field.reactions, uid])
        reminders(db, groupID).document(reminderID).updateData([field: emoji ?? FieldValue.delete()]) { error in
            if let error { AppLog.error(error, "Reminder reaction failed") }
        }
    }

    private static func page(from snapshot: QuerySnapshot, limit: Int) -> FeedPage<Reminder> {
        FeedPage(
            items: snapshot.documents.reversed().compactMap(reminder(from:)),
            isFull: snapshot.documents.count >= limit,
            isFromCache: snapshot.metadata.isFromCache
        )
    }

    private static func reminder(from document: QueryDocumentSnapshot) -> Reminder? {
        // Estimated, so one sent offline sorts and shows as "now".
        var data = document.data(with: .estimate)
        if let timestamp = data[Reminder.Field.createdAt] as? Timestamp {
            data[Reminder.Field.createdAt] = timestamp.dateValue()
        }
        return Reminder(id: document.documentID, firestoreData: data, isPending: document.metadata.hasPendingWrites)
    }
}
