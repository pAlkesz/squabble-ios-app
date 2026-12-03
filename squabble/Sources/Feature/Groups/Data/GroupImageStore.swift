import Foundation

nonisolated protocol GroupImageStore: Sendable {
    /// Uploads a prepared square JPEG for a squabble and returns the image pointing at it.
    /// Needs a connection.
    func upload(_ jpeg: Data, by uid: String) async throws -> SquabbleImage

    /// Deletes a photo `uid` uploaded, once nothing shows it; anyone else's is left alone, as
    /// the storage rules would refuse it.
    func deleteReplaced(_ image: SquabbleImage, by uid: String) async
}
