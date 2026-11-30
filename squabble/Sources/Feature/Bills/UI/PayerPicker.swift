import SwiftUI

/// Pushed from "Paid by …" on the split page: everyone who can have paid, you first, with
/// their avatar; the one who did ticked and in green. A page rather than a menu or popover, so
/// a squabble of ten reads as easily as one of three. Choosing someone pops back.
struct PayerPicker: View {
    let candidates: [String]
    let group: SquabbleGroup
    let me: String
    @Binding var selection: String
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    var body: some View {
        ScrollView {
            if matching.isEmpty {
                ContentUnavailableView.search(text: query)
                    .padding(.top, 40)
            } else {
                VStack(spacing: 0) {
                    ForEach(matching, id: \.self) { uid in
                        row(uid)
                    }
                }
                .padding(.vertical, 6)
                .background(.white.opacity(0.08), in: .rect(cornerRadius: SquabbleMetrics.cornerRadius))
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }
        }
        // Like the currency lists: the search drawer's cancel animation otherwise drags the
        // list's update along with it.
        .transaction { transaction in
            transaction.disablesAnimations = true
            transaction.animation = nil
        }
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always))
        // iOS 26's soft fade under the bar; iOS 27 no longer defaults to it.
        .scrollEdgeEffectStyle(.soft, for: .top)
        .foregroundStyle(.white)
        .navigationTitle(Text("Who paid?", comment: "Bill split: title of the page that picks who paid the bill."))
        .navigationBarTitleDisplayMode(.inline)
        .background { Color.backdropDeep.ignoresSafeArea() }
    }

    /// By name or handle, ignoring case and accents.
    private var matching: [String] {
        let query = query.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return candidates }
        return candidates.filter { uid in
            let handle = group.members[uid]?.handle?.description ?? ""
            return [BillText.name(of: uid, in: group, me: me), handle].contains { $0.localizedStandardContains(query) }
        }
    }

    /// Laid out like a row on the split page, without the tick box and value.
    private func row(_ uid: String) -> some View {
        let isSelected = uid == selection
        return Button {
            selection = uid
            dismiss()
        } label: {
            HStack(spacing: 14) {
                AvatarView(BillText.avatar(of: uid, in: group), size: 44)
                    .overlay(alignment: .bottomTrailing) {
                        if isSelected { tick }
                    }
                Text(verbatim: BillText.name(of: uid, in: group, me: me))
                    .font(.body.weight(isSelected ? .semibold : .regular))
                    .foregroundStyle(isSelected ? Color.accent : .white)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 60)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var tick: some View {
        Image(systemName: "checkmark")
            .font(.system(size: 9, weight: .heavy))
            .foregroundStyle(.black)
            .frame(width: 18, height: 18)
            .background(.white, in: .circle)
            .offset(x: 3, y: 3)
            .accessibilityHidden(true)
    }
}
