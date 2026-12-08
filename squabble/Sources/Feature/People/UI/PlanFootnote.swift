import SwiftUI

/// The line under per-person amounts saying where they come from: each squabble's settle-up
/// plan, which routes money in as few payments as it can rather than by who paid for what.
struct PlanFootnote: View {
    var body: some View {
        Text("Amounts follow each squabble’s settle-up plan, so they can differ from who paid for what.", comment: "People: footnote under per-person amounts.")
            .font(.footnote)
            .foregroundStyle(.white.opacity(0.6))
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}
