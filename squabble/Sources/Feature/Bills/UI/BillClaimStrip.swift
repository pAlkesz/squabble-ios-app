import SwiftUI

/// The Items tab's people, pinned under the bar: pick someone, then tap what they had
/// (docs/specs/receipt-scanning.md, "Who had what"). Name under every avatar, so look-alike
/// pictures can't be mixed up, and a count of what each has claimed so far.
struct BillClaimStrip: View {
    let group: SquabbleGroup
    let me: String
    let people: [String]
    let items: [BillItem]
    @Binding var selected: String

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(spacing: 4) {
                    ForEach(people, id: \.self) { uid in
                        chip(uid).id(uid)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
            }
            .scrollIndicators(.hidden)
            .onChange(of: selected) { _, uid in
                withAnimation(.snappy) { proxy.scrollTo(uid, anchor: .center) }
            }
        }
        // The items scroll under it: the bar's soft edge alone left them showing through the names.
        .background {
            VStack(spacing: 0) {
                Color.backdropDeep
                LinearGradient(colors: [.backdropDeep, .backdropDeep.opacity(0)], startPoint: .top, endPoint: .bottom)
                    .frame(height: 16)
            }
            .padding(.bottom, -16)
            .ignoresSafeArea(edges: .top)
        }
        .sensoryFeedback(.selection, trigger: selected)
    }

    private func chip(_ uid: String) -> some View {
        let isSelected = selected == uid
        let count = items.count { $0.sharedBy.contains(uid) }
        return Button {
            withAnimation(.snappy(duration: 0.2)) { selected = uid }
        } label: {
            VStack(spacing: 5) {
                AvatarView(BillText.avatar(of: uid, in: group), size: 48)
                    .padding(3)
                    .overlay {
                        Circle().strokeBorder(isSelected ? .white : .clear, lineWidth: 2.5)
                    }
                    .overlay(alignment: .topTrailing) {
                        if count > 0 {
                            Text(verbatim: "\(count)")
                                .font(.caption2.weight(.bold))
                                .monospacedDigit()
                                .foregroundStyle(.white)
                                .padding(.horizontal, 6)
                                .frame(minWidth: 20, minHeight: 20)
                                .background(Color.accent, in: .capsule)
                                .offset(x: 4, y: -2)
                                .transition(.scale.combined(with: .opacity))
                        }
                    }
                // Whole, on up to two lines: a first word is the family name in Hungarian.
                Text(verbatim: BillText.name(of: uid, in: group, me: me))
                    .font(.caption.weight(isSelected ? .bold : .medium))
                    .multilineTextAlignment(.center)
                    .lineLimit(2, reservesSpace: true)
                    .minimumScaleFactor(0.85)
            }
            .frame(width: 72, alignment: .top)
            .opacity(isSelected ? 1 : 0.55)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: BillText.name(of: uid, in: group, me: me)))
        .accessibilityValue(Text("\(count) items", comment: "Bill split, items: how many items someone has claimed, for VoiceOver."))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
