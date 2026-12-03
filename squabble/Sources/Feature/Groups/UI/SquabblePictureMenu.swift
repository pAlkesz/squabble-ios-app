import SwiftUI

/// The big circle at the top of the create and edit sheets: a menu to pick a photo from the
/// library or camera, a drawing, or to remove the photo.
struct SquabblePictureMenu: View {
    let content: SquabbleImageView.Content
    let hasPhoto: Bool
    let isPreparing: Bool
    let onLibrary: () -> Void
    let onCamera: () -> Void
    let onDrawing: () -> Void
    let onRemovePhoto: () -> Void

    var body: some View {
        Menu {
            Button("Choose from library", systemImage: "photo.on.rectangle", action: onLibrary)
            if CameraPicker.isAvailable {
                Button("Take a photo", systemImage: "camera", action: onCamera)
            }
            Button(String(localized: "Pick a drawing", comment: "Create squabble: picture menu item that opens the drawing and background picker."), systemImage: "person.3", action: onDrawing)
            if hasPhoto {
                Button("Remove photo", systemImage: "trash", role: .destructive, action: onRemovePhoto)
            }
        } label: {
            SquabbleImageView(content: content, size: 120)
                .overlay {
                    if isPreparing {
                        Circle().fill(.black.opacity(0.35))
                        ProgressView().tint(.white)
                    }
                }
        }
        .buttonStyle(.plain)
        // On the menu, not in its label: the menu morphs its label clipped to the label's
        // bounds, which would cut the overhanging badge on every open and close.
        .overlay(alignment: .bottomTrailing) {
            Image(systemName: "camera.fill")
                .font(.footnote.weight(.bold))
                .foregroundStyle(.white)
                .frame(width: 34, height: 34)
                .background(Color.backdropMid, in: .circle)
                .overlay { Circle().strokeBorder(Color.backdropDeep, lineWidth: 3) }
                .allowsHitTesting(false)
        }
        .accessibilityLabel(Text("Squabble picture", comment: "Create squabble: VoiceOver label for the picture menu."))
    }
}
