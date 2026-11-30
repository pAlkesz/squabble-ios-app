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

    var body: some View {
        List {
            ForEach(candidates, id: \.self) { uid in
                row(uid)
            }
        }
        .scrollContentBackground(.hidden)
        .scrollEdgeEffectStyle(.soft, for: .top)
        .foregroundStyle(.white)
        .navigationTitle(Text("Who paid?", comment: "Bill split: title of the page that picks who paid the bill."))
        .navigationBarTitleDisplayMode(.inline)
        .background { Color.backdropDeep.ignoresSafeArea() }
    }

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
            .padding(.vertical, 4)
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
