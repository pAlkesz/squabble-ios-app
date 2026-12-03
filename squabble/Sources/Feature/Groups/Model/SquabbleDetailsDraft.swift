import Foundation

/// The edit sheet's name and picture, before anything is saved. A photo the squabble already
/// has stays until it's replaced or removed; a new one is uploaded on save.
nonisolated struct SquabbleDetailsDraft: Equatable {
    private(set) var name: String
    private(set) var artwork: SquabbleArtwork
    var background: SquabbleBackground
    /// The squabble's current photo (or an old emoji picture), kept unless a drawing or
    /// another photo replaces it.
    private(set) var keptPicture: SquabbleImage?
    /// A prepared square JPEG, uploaded only on save.
    private(set) var photoJPEG: Data?

    init(group: SquabbleGroup) {
        name = group.name
        switch group.image {
        case .artwork(let artwork, let background):
            self.artwork = artwork
            self.background = background
        case .photo, .emoji:
            // Emoji pictures are no longer offered, so replacing one starts from a drawing.
            artwork = .trio
            background = .mint
            keptPicture = group.image
        }
    }

    var validName: String? {
        SquabbleGroup.validName(name)
    }

    var selectedPreset: SquabblePreset? {
        SquabblePreset.allCases.first { $0.name == validName }
    }

    var hasPhoto: Bool {
        if photoJPEG != nil { return true }
        if case .photo = keptPicture { return true }
        return false
    }

    var drawing: SquabbleImage {
        .artwork(artwork, background)
    }

    /// What's saved when no new photo is waiting to be uploaded.
    var image: SquabbleImage {
        keptPicture ?? drawing
    }

    mutating func setName(_ input: String) {
        name = String(input.prefix(SquabbleGroup.maxNameLength))
    }

    mutating func choose(_ preset: SquabblePreset) {
        name = preset.name
    }

    mutating func setArtwork(_ artwork: SquabbleArtwork) {
        self.artwork = artwork
        removePhoto()
    }

    mutating func setPhoto(_ jpeg: Data) {
        photoJPEG = jpeg
        keptPicture = nil
    }

    mutating func removePhoto() {
        photoJPEG = nil
        keptPicture = nil
    }
}
