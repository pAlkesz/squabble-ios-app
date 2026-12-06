import SwiftUI

/// For pages about money that have no balance of their own (the squabbles list): a plain
/// slate blue fade, a hue no balance mood uses, so the mood-tinted rows on it stand out. A
/// bright fade always stands for a balance. Archived squabbles get a dimmer, greyer slate, the
/// same family turned down, rather than another hue: green would clash with the owed rows.
struct QuietBackdrop: View {
    var isArchived = false

    var body: some View {
        LinearGradient(
            colors: isArchived ? [.archivedTop, .archivedDeep] : [.quietTop, .quietDeep],
            startPoint: .top,
            endPoint: .bottom
        )
        .ignoresSafeArea()
    }
}

#Preview {
    QuietBackdrop()
}

#Preview("Archived") {
    QuietBackdrop(isArchived: true)
}
