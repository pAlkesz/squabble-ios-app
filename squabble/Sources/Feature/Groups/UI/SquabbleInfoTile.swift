import SwiftUI

/// One of the three buttons under a squabble's name on its info page: an icon over a one-line
/// label, as in Revolut's group settings.
struct SquabbleInfoTile<Icon: View>: View {
    let title: Text
    let action: () -> Void
    @ViewBuilder let icon: () -> Icon

    var body: some View {
        Button(action: action) {
            SquabbleInfoTileLabel(title: title, icon: icon)
        }
        .buttonStyle(.plain)
    }
}

extension SquabbleInfoTile where Icon == Image {
    init(title: Text, systemImage: String, action: @escaping () -> Void) {
        self.init(title: title, action: action) { Image(systemName: systemImage) }
    }
}
