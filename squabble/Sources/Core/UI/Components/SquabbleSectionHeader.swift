import SwiftUI

/// The small title over a card of rows: footnote, uppercase, quiet, and inset to line up with
/// what's inside the card (16 pt), as the system's own section headers line up with their rows.
struct SquabbleSectionHeader: View {
    let title: Text

    init(_ title: Text) {
        self.title = title
    }

    var body: some View {
        title
            .font(.footnote.weight(.semibold))
            .textCase(.uppercase)
            .foregroundStyle(.white.opacity(0.7))
            .padding(.horizontal, 16)
            .accessibilityAddTraits(.isHeader)
    }
}
