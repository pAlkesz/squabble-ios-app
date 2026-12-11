import CoreGraphics
import Foundation
import Vision

/// Prepares photographed pages for a reader: shrinks them and recognises their text on the
/// phone, whichever reader runs next (docs/specs/receipt-scanning.md, "The flow").
nonisolated enum ReceiptPhotoProcessor {
    /// A long receipt photographed in parts; more than this is a different problem.
    static let maxPages = 3

    static func page(from photos: [Data]) async throws(ReceiptReadError) -> ReceiptPage {
        var jpegs: [Data] = []
        var texts: [String] = []
        for photo in photos.prefix(maxPages) {
            guard let image = ReceiptImage.image(from: photo), let jpeg = ReceiptImage.jpeg(image) else { continue }
            jpegs.append(jpeg)
            texts.append(await text(in: image))
        }
        guard !jpegs.isEmpty else { throw .notAReceipt }
        return ReceiptPage(jpegs: jpegs, text: texts.joined(separator: "\n\n"))
    }

    /// Nothing recognised is no reason to stop: the cloud reader still has the photo.
    private static func text(in image: CGImage) async -> String {
        var request = RecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.automaticallyDetectsLanguage = true
        // Corrections turn prices and abbreviations into words.
        request.usesLanguageCorrection = false
        guard let observations = try? await request.perform(on: image) else { return "" }
        let pieces = observations.compactMap { observation -> ReceiptTextLayout.Piece? in
            guard let text = observation.topCandidates(1).first?.string else { return nil }
            let run = observation.bottomRight.x - observation.bottomLeft.x
            let slope = run > 0 ? (observation.bottomRight.y - observation.bottomLeft.y) / run : 0
            return ReceiptTextLayout.Piece(text: text, box: observation.boundingBox.cgRect, slope: slope)
        }
        return ReceiptTextLayout.lines(from: pieces).joined(separator: "\n")
    }
}
