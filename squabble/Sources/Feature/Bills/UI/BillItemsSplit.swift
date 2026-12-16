import SwiftUI

/// The split page's Items tab, person first: whoever is picked in the strip above
/// (`BillClaimStrip`) gets an item with a tap, and each item says who has it. The units of one
/// receipt line ("3 × Beer") are together, and what each person comes to is at the end
/// (docs/specs/receipt-scanning.md, "Who had what" and "Quantities").
struct BillItemsSplit: View {
    @Binding var draft: BillDraft
    let group: SquabbleGroup
    let me: String
    /// The user first, then the others, as on the people list.
    let people: [String]
    /// Whose items a tap claims.
    let selected: String
    /// On an open bill's claim page (docs/specs/claiming.md): no Everyone button, since nobody
    /// claims for the whole squabble, and the totals with what's unclaimed on the payer.
    var isClaiming = false

    @State private var showsTranslation = true
    @State private var taps = 0
    private let appLanguage = AppLanguage.current

    var body: some View {
        VStack(spacing: 16) {
            if let language = translatedFrom {
                TranslationSwitch(language: language.isEmpty ? nil : language, showsTranslation: $showsTranslation)
            }
            // A footer's note turned upside down: same size, inset and gap as the notes under cards.
            VStack(spacing: 8) {
                Text(verbatim: instruction)
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.7))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 16)
                    .contentTransition(.opacity)
                VStack(spacing: 0) {
                    ForEach(Array(lines.enumerated()), id: \.element.id) { index, line in
                        if index > 0 {
                            Divider().overlay(.white.opacity(0.08)).padding(.leading, 16)
                        }
                        lineView(line)
                    }
                }
                .padding(.vertical, 6)
                .background(.white.opacity(0.08), in: .rect(cornerRadius: SquabbleMetrics.cornerRadius))
            }

            if let shares {
                totals(shares)
                    .transition(.opacity)
            }
        }
        .animation(.snappy, value: shares)
        .sensoryFeedback(.selection, trigger: taps)
    }

    private var shares: [String: Int64]? {
        isClaiming ? draft.claimingShares : draft.shares
    }

    /// The receipt's language ("" when unknown) if some item has a translation into this reader's
    /// language; nil when there's nothing to switch.
    private var translatedFrom: String? {
        let translated = draft.items.filter { $0.translations[appLanguage] != nil && $0.language != appLanguage }
        guard !translated.isEmpty else { return nil }
        return translated.first?.language ?? ""
    }

    /// Items grouped back into their receipt lines, in order.
    private var lines: [ItemLine] {
        var result: [ItemLine] = []
        for item in draft.items {
            if let line = item.line, let last = result.last, last.id == line {
                result[result.count - 1].items.append(item)
            } else {
                result.append(ItemLine(id: item.line ?? item.id, items: [item]))
            }
        }
        return result
    }

    private var instruction: String {
        selected == me
            ? String(localized: "Tap what you had.", comment: "Bill split, items: above the items, when the user is picked.")
            : String(localized: "Tap what \(BillText.name(of: selected, in: group)) had.", comment: "Bill split, items: above the items, when someone else is picked; their name.")
    }

    private func lineView(_ line: ItemLine) -> some View {
        let name = line.items.first?.name(in: appLanguage, translated: showsTranslation) ?? ""
        let header = HStack(spacing: 10) {
            if let category = line.items.first?.category {
                ItemCategoryIcon(category: category, size: 28)
            }
            // Never cut short: a long name wraps.
            Text(verbatim: line.items.count > 1 ? "\(line.items.count) × \(name)" : name)
                .font(.body.weight(.semibold))
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(verbatim: Money(minorUnits: line.amountMinor, currencyCode: draft.currencyCode).formatted())
                .font(.body)
                .monospacedDigit()
                .fixedSize()
        }
        return VStack(alignment: .leading, spacing: 4) {
            if line.items.count == 1, let item = line.items.first {
                // One item: the whole row is the tap.
                VStack(alignment: .leading, spacing: 8) {
                    header
                    claimRow(item, unit: nil)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .contentShape(.rect)
                .onTapGesture { claim(item) }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { claim(item) }
            } else {
                header
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
                ForEach(Array(line.items.enumerated()), id: \.element.id) { index, item in
                    claimRow(item, unit: Text("\(index + 1) of \(line.items.count) · \(Money(minorUnits: item.amountMinor, currencyCode: draft.currencyCode).formatted())", comment: "Bill split, items: above one unit of a line like 3 × Beer; which one, how many, and its price."))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .contentShape(.rect)
                        .onTapGesture { claim(item) }
                        .accessibilityElement(children: .combine)
                        .accessibilityAddTraits(.isButton)
                        .accessibilityAction { claim(item) }
                }
                .padding(.bottom, 4)
            }
        }
    }

    /// Whether the picked person has it, who has it, and a button for everyone.
    private func claimRow(_ item: BillItem, unit: Text?) -> some View {
        let isMine = item.sharedBy.contains(selected)
        return HStack(spacing: 10) {
            Image(systemName: isMine ? "checkmark.circle.fill" : "circle")
                .font(.title3)
                .foregroundStyle(isMine ? AnyShapeStyle(Color.accent) : AnyShapeStyle(.white.opacity(0.3)))
                .contentTransition(.symbolEffect(.replace))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                if let unit {
                    unit
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.6))
                }
                claimers(item)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if !isClaiming { everyoneButton(item) }
        }
        .accessibilityAddTraits(isMine ? .isSelected : [])
    }

    private static let maxAvatars = 3

    @ViewBuilder
    private func claimers(_ item: BillItem) -> some View {
        let owners = people.filter(item.sharedBy.contains)
        if owners.isEmpty {
            Text("Who had it?", comment: "Bill split, items: above an item nobody has claimed yet.")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.accent)
        } else {
            HStack(spacing: 8) {
                HStack(spacing: -8) {
                    ForEach(owners.prefix(Self.maxAvatars), id: \.self) { uid in
                        AvatarView(BillText.avatar(of: uid, in: group), size: 24)
                            .overlay { Circle().strokeBorder(Color.backdropDeep, lineWidth: 1.5) }
                            .transition(.scale.combined(with: .opacity))
                    }
                    if owners.count > Self.maxAvatars {
                        Text(verbatim: "+\(owners.count - Self.maxAvatars)")
                            .font(.caption2.weight(.bold))
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .padding(.horizontal, 2)
                            .frame(width: 24, height: 24)
                            .background(Color(white: 0.3), in: .circle)
                            .overlay { Circle().strokeBorder(Color.backdropDeep, lineWidth: 1.5) }
                            .transition(.scale.combined(with: .opacity))
                    }
                }
                .accessibilityHidden(true)
                Text(verbatim: ClaimerSummary(owners: owners, people: people).text(in: group, me: me))
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.8))

            }
        }
    }

    private func everyoneButton(_ item: BillItem) -> some View {
        let isEveryone = people.count > 1 && item.sharedBy.isSuperset(of: people)
        return Button {
            withAnimation(.snappy(duration: 0.2)) { draft.toggleEveryone(people, onItem: item.id) }
            taps += 1
        } label: {
            Image(systemName: "person.3.fill")
                .font(.footnote)
                .foregroundStyle(isEveryone ? .white : .white.opacity(0.6))
                .frame(width: 40, height: 30)
                .background(isEveryone ? AnyShapeStyle(Color.accent) : AnyShapeStyle(.white.opacity(0.1)), in: .capsule)
                .frame(minHeight: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Everyone had it", comment: "Bill split, items: the button that puts everyone on an item, for VoiceOver."))
        .accessibilityAddTraits(isEveryone ? .isSelected : [])
    }

    private func claim(_ item: BillItem) {
        withAnimation(.snappy(duration: 0.2)) { draft.toggle(selected, onItem: item.id) }
        taps += 1
    }

    /// What everyone comes to, tax, tip and discounts spread in.
    private func totals(_ shares: [String: Int64]) -> some View {
        VStack(spacing: 0) {
            ForEach(people.filter { shares[$0] != nil }, id: \.self) { uid in
                HStack(spacing: 14) {
                    AvatarView(BillText.avatar(of: uid, in: group), size: 36)
                    Text(verbatim: BillText.name(of: uid, in: group, me: me))
                        .lineLimit(1)
                    Spacer(minLength: 8)
                    Text(verbatim: Money(minorUnits: shares[uid] ?? 0, currencyCode: draft.currencyCode).formatted())
                        .monospacedDigit()
                }
                .padding(.horizontal, 16)
                .frame(minHeight: 56)
            }
        }
        .padding(.vertical, 6)
        .background(.white.opacity(0.08), in: .rect(cornerRadius: SquabbleMetrics.cornerRadius))
    }
}

/// The units of one receipt line, or a single item.
private struct ItemLine: Identifiable {
    let id: String
    var items: [BillItem]

    var amountMinor: Int64 { items.reduce(0) { $0 + $1.amountMinor } }
}
