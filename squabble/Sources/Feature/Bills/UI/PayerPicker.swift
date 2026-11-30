import SwiftUI

/// The list behind "Paid by …" on the split page: everyone who can have paid, with their
/// avatar, the one who did ticked and in green. A popover rather than a menu, which can't
/// show photo avatars or colour a name.
struct PayerPicker: View {
    let candidates: [String]
    let group: SquabbleGroup
    let me: String
    @Binding var selection: String
    let onPick: () -> Void

    var body: some View {
        ViewThatFits(in: .vertical) {
            list
            ScrollView { list }
        }
        .frame(width: 280)
    }

    private var list: some View {
        VStack(spacing: 0) {
            ForEach(candidates, id: \.self) { uid in
                row(uid)
            }
        }
        .padding(.vertical, 8)
    }

    private func row(_ uid: String) -> some View {
        let isSelected = uid == selection
        return Button {
            selection = uid
            onPick()
        } label: {
            HStack(spacing: 12) {
                AvatarView(BillText.avatar(of: uid, in: group), size: 40)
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
            .padding(.vertical, 8)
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
