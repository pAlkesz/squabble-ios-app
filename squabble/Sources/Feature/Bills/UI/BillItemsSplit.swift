import SwiftUI

/// The split page's Items tab: every item with the members as avatars to tick, the units of
/// one receipt line ("3 × Beer") together, then what each person comes to
/// (docs/specs/receipt-scanning.md, "Quantities").
struct BillItemsSplit: View {
    @Binding var draft: BillDraft
    let group: SquabbleGroup
    let me: String
    /// The user first, then the others, as on the people list.
    let people: [String]

    @State private var showsTranslation = true
    private let appLanguage = AppLanguage.current

    var body: some View {
        VStack(spacing: 16) {
            if let language = translatedFrom {
                TranslationSwitch(language: language.isEmpty ? nil : language, showsTranslation: $showsTranslation)
            }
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

            if let shares = draft.shares {
                totals(shares)
                    .transition(.opacity)
            }
        }
        .animation(.snappy, value: draft.shares)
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

    private func lineView(_ line: ItemLine) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                if let category = line.items.first?.category {
                    ItemCategoryIcon(category: category, size: 28)
                }
                let name = line.items.first?.name(in: appLanguage, translated: showsTranslation) ?? ""
                Text(verbatim: line.items.count > 1 ? "\(line.items.count) × \(name)" : name)
                    .font(.body.weight(.semibold))
                    .lineLimit(2)
                Spacer(minLength: 8)
                Text(verbatim: Money(minorUnits: line.amountMinor, currencyCode: draft.currencyCode).formatted())
                    .font(.body)
                    .monospacedDigit()
            }
            ForEach(Array(line.items.enumerated()), id: \.element.id) { index, item in
                VStack(alignment: .leading, spacing: 6) {
                    if line.items.count > 1 || item.sharedBy.isEmpty {
                        HStack(spacing: 8) {
                            if line.items.count > 1 {
                                Text("\(index + 1) of \(line.items.count) · \(Money(minorUnits: item.amountMinor, currencyCode: draft.currencyCode).formatted())", comment: "Bill split, items: above one unit of a line like 3 × Beer; which one, how many, and its price.")
                                    .foregroundStyle(.white.opacity(0.6))
                            }
                            if item.sharedBy.isEmpty {
                                Text("Who had it?", comment: "Bill split, items: above an item nobody has claimed yet.")
                                    .fontWeight(.semibold)
                                    .foregroundStyle(Color.accent)
                            }
                        }
                        .font(.caption)
                    }
                    chips(for: item)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private func chips(for item: BillItem) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: 10) {
                ForEach(people, id: \.self) { uid in
                    chip(uid, on: item)
                }
            }
            .padding(.vertical, 2)
        }
        .scrollIndicators(.hidden)
    }

    private func chip(_ uid: String, on item: BillItem) -> some View {
        let isOn = item.sharedBy.contains(uid)
        return Button {
            withAnimation(.snappy(duration: 0.2)) { draft.toggle(uid, onItem: item.id) }
        } label: {
            AvatarView(BillText.avatar(of: uid, in: group), size: 36)
                .opacity(isOn ? 1 : 0.35)
                .overlay {
                    Circle().strokeBorder(.white, lineWidth: isOn ? 2 : 0)
                }
                .overlay(alignment: .bottomTrailing) {
                    if isOn {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.caption)
                            .foregroundStyle(.white, Color.accent)
                            .offset(x: 3, y: 3)
                    }
                }
                .frame(width: 44, height: 44)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: BillText.name(of: uid, in: group, me: me)))
        .accessibilityAddTraits(isOn ? .isSelected : [])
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
