import FirebaseCore
import FirebaseFirestore
import FirebaseFunctions
import Foundation

/// `groups/{gid}/duels`, read through Firestore and played through the duel callables
/// (`functions/src/duels.ts`).
nonisolated final class FirebaseDuelRepository: DuelRepository {
    private var db: Firestore? {
        FirebaseApp.app() == nil ? nil : Firestore.firestore()
    }

    private var functions: Functions? {
        FirebaseApp.app() == nil ? nil : Functions.functions()
    }

    private func duels(_ db: Firestore, _ groupID: String) -> CollectionReference {
        db.collection("groups").document(groupID).collection("duels")
    }

    func latestDuels(in groupID: String, limit: Int) -> AsyncThrowingStream<FeedPage<Duel>, Error> {
        guard let db else {
            return AsyncThrowingStream { $0.finish(throwing: GroupError.unavailable) }
        }
        let query = duels(db, groupID).order(by: Duel.Field.createdAt, descending: true).limit(to: limit)
        return AsyncThrowingStream { continuation in
            nonisolated(unsafe) let registration = query.addSnapshotListener { snapshot, error in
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

    func duels(in groupID: String, before date: Date, limit: Int) async throws -> FeedPage<Duel> {
        guard let db else { throw GroupError.unavailable }
        let snapshot = try await duels(db, groupID)
            .order(by: Duel.Field.createdAt, descending: true)
            .whereField(Duel.Field.createdAt, isLessThan: Timestamp(date: date))
            .limit(to: limit)
            .getDocuments()
        return Self.page(from: snapshot, limit: limit)
    }

    func object(to billID: String, with move: DuelMove, in groupID: String) async throws(DuelError) {
        try await call("objectToBill", ["groupId": groupID, "billId": billID, "move": move.rawValue])
    }

    func play(_ move: DuelMove, in duelID: String, groupID: String) async throws(DuelError) {
        try await call("playDuelMove", ["groupId": groupID, "duelId": duelID, "move": move.rawValue])
    }

    func decline(_ duelID: String, in groupID: String) async throws(DuelError) {
        try await call("declineDuel", ["groupId": groupID, "duelId": duelID])
    }

    func withdraw(_ duelID: String, in groupID: String) async throws(DuelError) {
        try await call("withdrawObjection", ["groupId": groupID, "duelId": duelID])
    }

    func setReaction(_ emoji: String?, by uid: String, on duelID: String, in groupID: String) throws {
        guard let db else { throw GroupError.unavailable }
        let field = FieldPath([Duel.Field.reactions, uid])
        duels(db, groupID).document(duelID).updateData([field: emoji ?? FieldValue.delete()]) { error in
            if let error { AppLog.error(error, "Duel reaction failed") }
        }
    }

    private func call(_ name: String, _ data: [String: String]) async throws(DuelError) {
        guard let functions else { throw .unavailable }
        do {
            _ = try await functions.httpsCallable(name).call(data)
        } catch {
            throw Self.duelError(for: error)
        }
    }

    private static func duelError(for error: any Error) -> DuelError {
        let nsError = error as NSError
        if nsError.domain == NSURLErrorDomain { return .needsInternet }
        guard nsError.domain == FunctionsErrorDomain, let code = FunctionsErrorCode(rawValue: nsError.code) else {
            return .unavailable
        }
        switch code {
        case .alreadyExists: return .alreadyObjected
        case .failedPrecondition, .notFound, .permissionDenied: return .tooLate
        case .unavailable, .deadlineExceeded: return .needsInternet
        default: return .unavailable
        }
    }

    private static func page(from snapshot: QuerySnapshot, limit: Int) -> FeedPage<Duel> {
        FeedPage(
            items: snapshot.documents.reversed().compactMap(duel(from:)),
            isFull: snapshot.documents.count >= limit,
            isFromCache: snapshot.metadata.isFromCache
        )
    }

    private static func duel(from document: QueryDocumentSnapshot) -> Duel? {
        var data = document.data(with: .estimate)
        for field in [Duel.Field.createdAt, Duel.Field.decidedAt, Duel.Field.expiresAt] {
            if let timestamp = data[field] as? Timestamp { data[field] = timestamp.dateValue() }
        }
        return Duel(id: document.documentID, firestoreData: data)
    }
}
