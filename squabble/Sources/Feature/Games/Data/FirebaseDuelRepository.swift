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

    func duels(in groupID: String, limit: Int) -> AsyncThrowingStream<[Duel], Error> {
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
                continuation.yield(snapshot.documents.compactMap(Self.duel(from:)))
            }
            continuation.onTermination = { _ in registration.remove() }
        }
    }

    func challenge(billID: String, in groupID: String, language: String) async throws(DuelError) -> (duelID: String, question: DuelQuestion) {
        let data = try await call("objectToBill", ["groupId": groupID, "billId": billID, "language": language]) as? [String: Any]
        guard let duelID = data?["duelId"] as? String, let question = DuelQuestion(callableData: data?["question"]) else {
            throw .unavailable
        }
        return (duelID, question)
    }

    func nextQuestion(in duelID: String, groupID: String, language: String) async throws(DuelError) -> DuelQuestion? {
        let data = try await call("nextQuestion", ["groupId": groupID, "duelId": duelID, "language": language]) as? [String: Any]
        if data?["status"] as? String == "cancelled" { throw .tooLate }
        return DuelQuestion(callableData: data?["question"])
    }

    func answer(_ choice: Int?, in duelID: String, groupID: String) async throws(DuelError) -> DuelAnswerResult {
        let data = try await call("answerQuestion", ["groupId": groupID, "duelId": duelID, "choice": choice.map { $0 as Any } ?? NSNull()])
        guard let result = DuelAnswerResult(callableData: data) else { throw .unavailable }
        if result.status == .cancelled { throw .tooLate }
        return result
    }

    func decline(_ duelID: String, in groupID: String) async throws(DuelError) {
        _ = try await call("declineDuel", ["groupId": groupID, "duelId": duelID])
    }

    func withdraw(_ duelID: String, in groupID: String) async throws(DuelError) {
        _ = try await call("withdrawObjection", ["groupId": groupID, "duelId": duelID])
    }

    func markVerdictSeen(_ duelID: String, by uid: String, in groupID: String) throws {
        guard let db else { throw GroupError.unavailable }
        duels(db, groupID).document(duelID).updateData([Duel.Field.seenBy: FieldValue.arrayUnion([uid])]) { error in
            if let error { AppLog.error(error, "Marking a verdict seen failed") }
        }
    }

    private func call(_ name: String, _ data: sending [String: Any]) async throws(DuelError) -> Any? {
        guard let functions else { throw .unavailable }
        do {
            return try await functions.httpsCallable(name).call(data).data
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
        case .alreadyExists: return .alreadyChallenged
        case .failedPrecondition, .notFound, .permissionDenied: return .tooLate
        case .unavailable, .deadlineExceeded: return .needsInternet
        default: return .unavailable
        }
    }

    private static func duel(from document: QueryDocumentSnapshot) -> Duel? {
        var data = document.data(with: .estimate)
        for field in [Duel.Field.createdAt, Duel.Field.decidedAt, Duel.Field.expiresAt] {
            if let timestamp = data[field] as? Timestamp { data[field] = timestamp.dateValue() }
        }
        return Duel(id: document.documentID, firestoreData: data)
    }
}
