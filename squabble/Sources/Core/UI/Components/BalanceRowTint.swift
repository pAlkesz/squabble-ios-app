import SwiftUI

/// A row's wash of its balance's mood colour, strongest at the left and gone by the right.
/// Inset a little from the card, so neighbouring tinted rows read as separate. Put it behind a
/// row with a balance; a zero balance gets none.
struct BalanceRowTint: View {
    let mood: BalanceMood

    var body: some View {
        LinearGradient(
            stops: [
                .init(color: mood.palette.high.opacity(0.55), location: 0),
                .init(color: mood.palette.high.opacity(0.18), location: 0.55),
                .init(color: mood.palette.high.opacity(0), location: 1),
            ],
            startPoint: .leading,
            endPoint: .trailing
        )
        .clipShape(.rect(cornerRadius: SquabbleMetrics.cornerRadius))
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
    }
}
