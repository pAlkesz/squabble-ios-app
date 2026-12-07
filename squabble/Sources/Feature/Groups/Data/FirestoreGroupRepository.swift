import FirebaseCore
import FirebaseFirestore

/// `groups/{id}`, readable only by its current members (`memberIds`); `firestore.rules`
/// enforces the same shape.
nonisolated final class FirestoreGroupRepository: GroupRepository {
    private var db: Firestore? {
        FirebaseApp.app() == nil ? nil : Firestore.firestore()
    }

    func groupChanges(for uid: String) -> AsyncThrowingStream<[SquabbleGroup], Error> {
        guard let db else {
            return AsyncThrowingStream { $0.finish(throwing: GroupError.unavailable) }
        }
        // No `orderBy`: with `array-contains` it would need a composite index, and the list
        // is small enough to sort on the device.
        let query = db.collection("groups").whereField(SquabbleGroup.Field.memberIds, arrayContains: uid)
        return AsyncThrowingStream { continuation in
            nonisolated(unsafe) let registration = query.addSnapshotListener { snapshot, error in
                if let error {
                    continuation.finish(throwing: error)
                    return
                }
                guard let snapshot else { return }
                let groups = snapshot.documents.compactMap { document -> SquabbleGroup? in
                    // Estimated, so a group created offline sorts by now rather than by nothing.
                    let data = Self.convertingTimestamps(document.data(with: .estimate))
                    do {
                        var group = try SquabbleGroup(id: document.documentID, firestoreData: data)
                        // Unestimated, the creation time is null until the server has set it.
                        group.isAwaitingServer = document.get(SquabbleGroup.Field.createdAt) is NSNull
                        return group
                    } catch {
                        AppLog.error(error, "Unreadable group")
                        return nil
                    }
                }
                continuation.yield(groups)
            }
            continuation.onTermination = { _ in registration.remove() }
        }
    }

    func groupChanges(id: String) -> AsyncThrowingStream<SquabbleGroup?, Error> {
        guard let db else {
            return AsyncThrowingStream { $0.finish(throwing: GroupError.unavailable) }
        }
        let document = db.collection("groups").document(id)
        return AsyncThrowingStream { continuation in
            // With metadata changes, to hear the server confirm a document the cache lacks.
            nonisolated(unsafe) let registration = document.addSnapshotListener(includeMetadataChanges: true) { snapshot, error in
                if let error {
                    continuation.finish(throwing: error)
                    return
                }
                guard let snapshot else { return }
                guard snapshot.exists else {
                    // Missing from the cache isn't gone: offline, that's all Firestore can say.
                    if !snapshot.metadata.isFromCache { continuation.yield(nil) }
                    return
                }
                let data = Self.convertingTimestamps(snapshot.data(with: .estimate) ?? [:])
                do {
                    continuation.yield(try SquabbleGroup(id: snapshot.documentID, firestoreData: data))
                } catch {
                    AppLog.error(error, "Unreadable group")
                    continuation.yield(nil)
                }
            }
            continuation.onTermination = { _ in registration.remove() }
        }
    }

    func createGroup(_ group: SquabbleGroup) throws {
        guard let db else { throw GroupError.unavailable }
        var data = group.firestoreData
        data[SquabbleGroup.Field.createdAt] = FieldValue.serverTimestamp()
        data[SquabbleGroup.Field.updatedAt] = FieldValue.serverTimestamp()
        data[SquabbleGroup.Field.members] = group.members.mapValues { member in
            var entry = member.firestoreData
            entry[GroupMember.Field.joinedAt] = FieldValue.serverTimestamp()
            return entry
        }
        db.collection("groups").document(group.id).setData(data) { error in
            if let error { AppLog.error(error, "Group creation failed") }
        }
    }

    func updateOwnEntry(_ member: GroupMember, in groupID: String) throws {
        guard let db else { throw GroupError.unavailable }
        // Field by field, so `joinedAt` and anything else on the entry stays as it is.
        var fields: [FieldPath: Any] = [:]
        for (key, value) in member.firestoreData {
            fields[FieldPath([SquabbleGroup.Field.members, member.id, key])] = value
        }
        if member.handle == nil {
            fields[FieldPath([SquabbleGroup.Field.members, member.id, GroupMember.Field.handle])] = FieldValue.delete()
        }
        fields[FieldPath([SquabbleGroup.Field.members, member.id, GroupMember.Field.legacyPayment])] = FieldValue.delete()
        db.collection("groups").document(groupID).updateData(fields) { error in
            if let error { AppLog.error(error, "Group member entry update failed") }
        }
    }

    func updateDetails(name: String, image: SquabbleImage, in groupID: String) throws {
        guard let db else { throw GroupError.unavailable }
        db.collection("groups").document(groupID).updateData([
            SquabbleGroup.Field.name: name,
            SquabbleGroup.Field.image: image.firestoreData,
        ]) { error in
            if let error { AppLog.error(error, "Squabble edit failed") }
        }
    }

    func leave(_ groupID: String, uid: String, successor: String?) throws {
        guard let db else { throw GroupError.unavailable }
        var fields: [AnyHashable: Any] = [
            SquabbleGroup.Field.memberIds: FieldValue.arrayRemove([uid]),
            FieldPath([SquabbleGroup.Field.members, uid, GroupMember.Field.leftAt]): FieldValue.serverTimestamp(),
        ]
        if let successor { fields[SquabbleGroup.Field.createdBy] = successor }
        db.collection("groups").document(groupID).updateData(fields) { error in
            if let error { AppLog.error(error, "Leaving a squabble failed") }
        }
    }

    func setArchived(_ isArchived: Bool, groupID: String) throws {
        guard let db else { throw GroupError.unavailable }
        db.collection("groups").document(groupID).updateData([
            SquabbleGroup.Field.archivedAt: isArchived ? FieldValue.serverTimestamp() : FieldValue.delete(),
        ]) { error in
            if let error { AppLog.error(error, isArchived ? "Archiving a squabble failed" : "Reopening a squabble failed") }
        }
    }

    func delete(_ groupID: String) throws {
        guard let db else { throw GroupError.unavailable }
        db.collection("groups").document(groupID).delete { error in
            if let error { AppLog.error(error, "Deleting a squabble failed") }
        }
    }

    func report(_ group: SquabbleGroup, _ report: ChatReport, by uid: String) throws {
        guard let db else { throw GroupError.unavailable }
        let fields: [String: Any] = [
            "groupId": group.id,
            "name": group.name,
            "image": group.image.firestoreData,
            "reportedBy": uid,
            "createdAt": FieldValue.serverTimestamp(),
        ]
        db.collection("reports").addDocument(data: fields.merging(report.firestoreFields) { $1 }) { error in
            if let error { AppLog.error(error, "Squabble report failed") }
        }
    }

    /// Firestore hands back `Timestamp`s, nested ones included; the mapping expects `Date`s.
    private static func convertingTimestamps(_ data: [String: Any]) -> [String: Any] {
        data.mapValues(convertingTimestamps(in:))
    }

    private static func convertingTimestamps(in value: Any) -> Any {
        switch value {
        case let timestamp as Timestamp:
            timestamp.dateValue()
        case let map as [String: Any]:
            convertingTimestamps(map)
        case let list as [Any]:
            list.map(convertingTimestamps(in:))
        default:
            value
        }
    }
}
