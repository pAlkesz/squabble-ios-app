import CoreGraphics
import Foundation

/// Turns a library or camera original into the 512 px square JPEG a squabble stores, and a
/// preview of it, off the main thread: an original can be huge.
nonisolated enum SquabblePhoto {
    static func prepare(_ data: Data) async -> (jpeg: Data, preview: CGImage)? {
        await Task.detached(priority: .userInitiated) { () -> (jpeg: Data, preview: CGImage)? in
            guard let jpeg = AvatarImageProcessor.squareJPEG(from: data),
                  let preview = AvatarImageProcessor.image(from: jpeg)
            else { return nil }
            return (jpeg, preview)
        }.value
    }
}
