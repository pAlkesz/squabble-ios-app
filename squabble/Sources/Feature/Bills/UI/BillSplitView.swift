import SwiftUI

/// The bill form's second page: who paid, and who shares the bill by amount, percent or
/// shares. Ticked people split equally until someone's value is typed in on the pad.
struct BillSplitView: View {
    @Binding var draft: BillDraft
    let group: SquabbleGroup
    let me: String
    let onSave: () -> Void

    /// Whose value has the pad.
    @State private var editing: String?
    @State private var isPickingPayer = false
    /// Whose items a tap claims on the Items tab; the user to begin with.
    @State private var pickedClaimer: String?
    @State private var isTabSwelling = false
    /// Where the people strip starts in the content, and whether scrolling has stuck it under the bar.
    @State private var stripTop: CGFloat = .infinity
    @State private var isStripStuck = false
    /// The scroll view's top inset without the stuck strip's bar, which adds to it.
    @State private var baseTopInset: CGFloat = 0
    /// Shared by the strip in the page and its copy in the bar, so the swap doesn't jump sideways.
    @State private var stripScroll = ScrollPosition(idType: String.self)
    @Namespace private var tabGlass

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                summary
                tabs
                if draft.mode == .items {
                    claimStrip
                    BillItemsSplit(draft: $draft, group: group, me: me, people: ordered, selected: claimer)
                } else {
                    people
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 16)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
            .coordinateSpace(.named(Self.content))
        }
        .onScrollGeometryChange(for: ScrollSpot.self) { geometry in
            ScrollSpot(offset: geometry.contentOffset.y, topInset: geometry.contentInsets.top)
        } action: { _, spot in
            if !isStripStuck { baseTopInset = spot.topInset }
            let stuck = draft.mode == .items && spot.offset + baseTopInset > stripTop
            if stuck != isStripStuck { isStripStuck = stuck }
        }
        // Once scrolled past, a copy of the strip rides in a bar, where the system's scroll edge
        // blur runs under it; the strip in the page stays as a placeholder so nothing moves.
        .safeAreaBar(edge: .top) {
            if isStripStuck {
                stripView
                    .frame(maxWidth: 560)
                    .frame(maxWidth: .infinity)
                    .padding(.bottom, Self.stripFade)
                    // The system's soft edge blur reaches a fixed depth, short of the names; this carries it
                    // down behind them and fades it out in the empty room below, with no hard edge.
                    .background {
                        ZStack {
                            Rectangle().fill(.ultraThinMaterial)
                            Color.backdropDeep.opacity(0.6)
                        }
                        .mask {
                            VStack(spacing: 0) {
                                Color.black
                                LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                                    .frame(height: Self.stripFade)
                            }
                        }
                        .ignoresSafeArea(edges: .top)
                    }
            }
        }
        .sensoryFeedback(.selection, trigger: claimer)
        // iOS 26's soft fade under the bar; iOS 27 no longer defaults to it.
        .scrollEdgeEffectStyle(.soft, for: [.top, .bottom])
        .keepsEditedRowVisible(editing)
        .foregroundStyle(.white)
        .navigationTitle(Text("Split bill", comment: "Bill form: title of the page that splits the bill."))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if draft.isCustomized {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        withAnimation(.snappy) {
                            editing = nil
                            draft.reset()
                        }
                    } label: {
                        Text("Reset", comment: "Bill split: button that goes back to splitting equally among everyone.")
                    }
                }
            }
        }
        .safeAreaBar(edge: .bottom) { bottomBar }
        .padKeyboard(isActive: editing != nil, onClose: { withAnimation(.snappy) { editing = nil } }) {
            if let editing {
                CalculatorPad(
                    showsSeparator: fractionDigits > 0,
                    closesWithEquals: true,
                    hasPendingSum: draft.typed(editing)?.hasOperator == true
                ) { key in
                    // "=" with nothing to work out closes the pad, and shows as a hide-keyboard key.
                    if key == .equals, draft.typed(editing)?.hasOperator != true {
                        withAnimation(.snappy) { self.editing = nil }
                    } else {
                        draft.press(key, for: editing)
                    }
                }
            }
        }
        .onDisappear { editing = nil }
        // Once the pad moves on, a sum is worked out and only its result stays.
        .onChange(of: editing) { left, _ in
            if let left, draft.typed(left)?.hasOperator == true { draft.press(.equals, for: left) }
        }
    }

    private static let stripFade: CGFloat = 24
    private static let content = "billSplitContent"

    private struct ScrollSpot: Equatable {
        var offset: CGFloat
        var topInset: CGFloat
    }

    private var stripView: some View {
        BillClaimStrip(group: group, me: me, people: ordered, items: draft.items, selected: Binding(get: { claimer }, set: { pickedClaimer = $0 }), position: $stripScroll)
    }

    /// Sticks under the bar once scrolled past, so whose turn it is stays in reach on a long receipt.
    private var claimStrip: some View {
        stripView
            .padding(.horizontal, -16)
            .padding(.bottom, 4)
            .opacity(isStripStuck ? 0 : 1)
            .allowsHitTesting(!isStripStuck)
            .onGeometryChange(for: CGFloat.self) { proxy in
                proxy.frame(in: .named(Self.content)).minY
            } action: { top in
                stripTop = top
            }
    }

    private var claimer: String {
        if let pickedClaimer, ordered.contains(pickedClaimer) { return pickedClaimer }
        return ordered.contains(me) ? me : ordered.first ?? me
    }

    // MARK: - Summary

    private var summary: some View {
        HStack(spacing: 14) {
            Image(systemName: "list.bullet.rectangle.portrait.fill")
                .font(.title3)
                .foregroundStyle(Color.accent)
                .frame(width: 48, height: 48)
                .background(Color.accent.opacity(0.18), in: .circle)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: draft.title)
                    .font(.body.weight(.semibold))
                    .lineLimit(1)
                payerMenu
            }
            Spacer(minLength: 8)
            if let total = draft.total {
                Text(verbatim: total.formatted())
                    .font(.body.weight(.semibold))
                    .monospacedDigit()
            }
        }
        .padding(16)
        .background(.white.opacity(0.08), in: .rect(cornerRadius: SquabbleMetrics.cornerRadius))
    }

    private var payerMenu: some View {
        Button {
            editing = nil
            isPickingPayer = true
        } label: {
            // The chevron is part of the text, so it sits on the line it ends rather than
            // centred on the whole label, and wraps with the name. Forward, not down: it pushes a
            // page rather than dropping a menu.
            Text.joined(
                Text("Paid by \(BillText.nameInPhrase(of: draft.paidBy, in: group, me: me))", comment: "Bill split: the button that picks who paid; who did."),
                Text(verbatim: "\u{00A0}"),
                Text(Image(systemName: "chevron.forward"))
                    .font(.caption.weight(.bold))
                    .baselineOffset(1)
            )
            .font(.subheadline.weight(.medium))
            .multilineTextAlignment(.leading)
            // The asset, not the tint: the sheet tints everything white.
            .foregroundStyle(Color.accent)
        }
        .buttonStyle(.plain)
        .navigationDestination(isPresented: $isPickingPayer) {
            PayerPicker(candidates: ordered, group: group, me: me, selection: $draft.paidBy)
        }
    }

    // MARK: - Tabs

    /// Like Revolut's: a glass pill that swells under the finger, then shrinks back as it
    /// slides to the new tab.
    private var tabs: some View {
        HStack(spacing: 4) {
            ForEach(draft.modes, id: \.self) { mode in
                let isSelected = draft.mode == mode
                Button {
                    select(mode)
                } label: {
                    mode.title
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white.opacity(isSelected ? 1 : 0.6))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 9)
                        .contentShape(.capsule)
                }
                .buttonStyle(.plain)
                .matchedGeometryEffect(id: mode, in: tabGlass)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
            Spacer(minLength: 0)
        }
        // One pill behind the row, following the selected tab: on a tab's own background the
        // glass drew over its label.
        .background {
            Color.clear
                .glassEffect(.regular.tint(.white.opacity(0.1)), in: .capsule)
                .scaleEffect(isTabSwelling ? 1.15 : 1)
                .matchedGeometryEffect(id: draft.mode, in: tabGlass, isSource: false)
        }
    }

    private func select(_ mode: BillDraft.Mode) {
        guard mode != draft.mode else { return }
        withAnimation(.easeOut(duration: 0.1)) { isTabSwelling = true }
        withAnimation(.spring(response: 0.4, dampingFraction: 0.75)) {
            editing = nil
            draft.setMode(mode)
        }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(100))
            withAnimation(.spring(response: 0.3, dampingFraction: 0.65)) { isTabSwelling = false }
        }
    }

    // MARK: - People

    private var people: some View {
        VStack(spacing: 0) {
            ForEach(ordered, id: \.self) { uid in
                row(uid)
            }
        }
        .padding(.vertical, 6)
        .background(.white.opacity(0.08), in: .rect(cornerRadius: SquabbleMetrics.cornerRadius))
    }

    /// The user first, as on Revolut, then the others in the members' order.
    private var ordered: [String] {
        draft.candidates.filter { $0 == me } + draft.candidates.filter { $0 != me }
    }

    private func row(_ uid: String) -> some View {
        let isIn = draft.included.contains(uid)
        return HStack(spacing: 14) {
            Button {
                withAnimation(.snappy) {
                    if editing == uid { editing = nil }
                    draft.toggle(uid)
                }
            } label: {
                HStack(spacing: 14) {
                    SplitCheckbox(isOn: isIn)
                    AvatarView(BillText.avatar(of: uid, in: group), size: 44)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: name(uid))
                            .lineLimit(1)
                        if let subtitle = subtitle(uid) {
                            Text(verbatim: subtitle)
                                .font(.subheadline)
                                .foregroundStyle(.white.opacity(0.6))
                                .lineLimit(1)
                        }
                    }
                    Spacer(minLength: 8)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(verbatim: name(uid)))
            .accessibilityValue(Text(verbatim: subtitle(uid) ?? ""))
            .accessibilityAddTraits(isIn ? .isSelected : [])
            valueButton(uid)
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 72)
        .editableRow(uid)
    }

    private func valueButton(_ uid: String) -> some View {
        let isEditing = editing == uid
        let isIn = draft.included.contains(uid)
        return Button {
            withAnimation(.snappy) { editing = isEditing ? nil : uid }
        } label: {
            Group {
                if isEditing {
                    CalculatorReadout(
                        expression: draft.typed(uid) ?? AmountExpression(fractionDigits: fractionDigits),
                        placeholder: draft.mode == .amount ? bareValue(uid) : shownValue(uid),
                        suffix: draft.mode == .percent ? "%" : draft.mode == .amount ? CurrencySymbol.suffix(for: draft.currencyCode) : "",
                        isActive: true
                    )
                } else {
                    Text(verbatim: shownValue(uid) + (draft.mode == .percent ? "%" : ""))
                        .foregroundStyle(.white.opacity(isIn ? 1 : 0.4))
                }
            }
            .font(.body.weight(draft.isTyped(uid) ? .semibold : .regular))
            .monospacedDigit()
            .padding(.vertical, 6)
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(.white.opacity(isEditing ? 0.9 : 0.4))
                    .frame(height: 1)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("\(name(uid))'s part", comment: "Bill split: the value next to someone, for VoiceOver; their name."))
        .accessibilityValue(Text(verbatim: shownValue(uid) + (draft.mode == .percent ? "%" : "")))
    }

    /// The value next to someone in the current tab, worked out or typed; what it'd be with
    /// the split as it stands.
    private func shownValue(_ uid: String) -> String {
        let isIn = draft.included.contains(uid)
        switch draft.mode {
        case .amount:
            let units = isIn ? (draft.shares?[uid] ?? typedMinor(uid)) : 0
            guard let units else { return "–" }
            return Money(minorUnits: units, currencyCode: draft.currencyCode).formatted()
        case .percent:
            let hundredths = isIn ? draft.percents?[uid] : 0
            guard let hundredths else { return "–" }
            return (Decimal(hundredths) / 100).formatted(.number.precision(.fractionLength(0...2)))
        case .shares:
            guard isIn else { return "0" }
            return draft.typed(uid)?.result() ?? "1"
        case .items:
            return draft.shares?[uid].map { Money(minorUnits: $0, currencyCode: draft.currencyCode).formatted() } ?? "–"
        }
    }

    /// The worked-out amount without its currency symbol, behind the pad's own symbol.
    private func bareValue(_ uid: String) -> String {
        let units = draft.included.contains(uid) ? (draft.shares?[uid] ?? typedMinor(uid)) : 0
        guard let units else { return "–" }
        let digits = CurrencyPrecision.fractionDigits(for: draft.currencyCode)
        return Money(minorUnits: units, currencyCode: draft.currencyCode).amount
            .formatted(.number.precision(.fractionLength(digits)))
    }

    private func typedMinor(_ uid: String) -> Int64? {
        draft.typed(uid)?.value.flatMap { Money(amount: $0, currencyCode: draft.currencyCode)?.minorUnits }
    }

    private var fractionDigits: Int {
        switch draft.mode {
        case .amount, .items: CurrencyPrecision.fractionDigits(for: draft.currencyCode)
        case .percent: 2
        case .shares: 0
        }
    }

    /// "Paid …" for the payer, who owes whom for the rest; in the percent and share tabs,
    /// with the amount it comes to.
    private func subtitle(_ uid: String) -> String? {
        if uid == draft.paidBy, let total = draft.total {
            return String(localized: "Paid \(total.formatted())", comment: "Bill split: under the person who paid; the total.")
        }
        guard draft.included.contains(uid) else { return nil }
        let relation: String
        if draft.paidBy == me {
            relation = String(localized: "Owes you", comment: "Bill split: under someone who owes the user for this bill.")
        } else if uid == me {
            relation = String(localized: "You owe \(name(draft.paidBy))", comment: "Bill split: under the user, who owes the payer; the payer's name.")
        } else {
            relation = String(localized: "Owes \(name(draft.paidBy))", comment: "Bill split: under someone who owes the payer; the payer's name.")
        }
        guard draft.mode != .amount, let share = draft.shares?[uid] else { return relation }
        return relation + " · " + Money(minorUnits: share, currencyCode: draft.currencyCode).formatted()
    }

    // MARK: - Bottom

    private var bottomBar: some View {
        VStack(spacing: 12) {
            if let problem = draft.problem {
                Text(verbatim: Self.text(for: problem))
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.8))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)
                    .transition(.opacity)
            }
            HStack(spacing: 12) {
                if draft.mode != .items {
                    tickEveryoneButton
                }
                Button(action: onSave) {
                    draft.isNew
                        ? Text("Add bill", comment: "Bill form: button that saves a new bill.")
                        : Text("Save changes", comment: "Bill form: button that saves an edited bill.")
                }
                .buttonStyle(.squabblePrimary)
                .disabled(!draft.canSave)
            }
            .padding(.horizontal, 24)
        }
        .padding(.top, 8)
        .padding(.bottom, 12)
        .frame(maxWidth: 560)
        .animation(.snappy, value: draft.problem)
    }

    private var tickEveryoneButton: some View {
        Button {
            withAnimation(.snappy) {
                editing = nil
                draft.toggleEveryone()
            }
        } label: {
            Image(systemName: draft.includesEveryone ? "checkmark.square.fill" : "square")
                .font(.title2)
                .foregroundStyle(.black)
                .frame(width: 56, height: 56)
                .background(.white, in: .circle)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(draft.includesEveryone
            ? Text("Untick everyone", comment: "Bill split: the button that unticks everyone, for VoiceOver.")
            : Text("Tick everyone", comment: "Bill split: the button that ticks everyone, for VoiceOver."))
    }

    static func text(for problem: BillDraft.Problem) -> String {
        switch problem {
        case .noTotal:
            String(localized: "Enter the amount first", comment: "Bill split: shown before the bill has an amount.")
        case .nobody:
            String(localized: "Somebody has to pay. Pick at least one victim.", comment: "Bill split: nobody is ticked.")
        case .amountsOff(let missing):
            hint(missing: missing)
        case .percentOff(let hundredths):
            percentHint(missing: hundredths)
        case .noShares:
            String(localized: "Zero shares all round. Bold, but somebody has to pay.", comment: "Bill split: everyone ticked has zero shares.")
        case .unclaimedItems(let count):
            String(localized: "\(count) items still need an owner. Somebody ate them.", comment: "Bill split, items: how many items nobody has claimed yet.")
        }
    }

    static func hint(missing: Money) -> String {
        if missing.minorUnits > 0 {
            return String(localized: "\(missing.formatted()) still needs an owner", comment: "Bill split: how much of the total nobody has been given yet.")
        }
        let extra = Money(minorUnits: -missing.minorUnits, currencyCode: missing.currencyCode)
        return String(localized: "\(extra.formatted()) too much. Overcharging is a separate squabble.", comment: "Bill split: how far the amounts exceed the total.")
    }

    private static func percentHint(missing: Int64) -> String {
        let percent = (Decimal(abs(missing)) / 10_000).formatted(.percent.precision(.fractionLength(0...2)))
        if missing > 0 {
            return String(localized: "\(percent) still needs an owner", comment: "Bill split: how much of 100% nobody has been given yet, like 12.5%.")
        }
        return String(localized: "\(percent) over 100%. Generous, but no.", comment: "Bill split: how far the percentages go over 100%, like 12.5%.")
    }

    private func name(_ uid: String) -> String {
        BillText.name(of: uid, in: group, me: me)
    }
}

private extension BillDraft.Mode {
    var title: Text {
        switch self {
        case .amount: Text("Amount", comment: "Bill split: tab that splits by amounts.")
        case .percent: Text("Percent", comment: "Bill split: tab that splits by percentages.")
        case .shares: Text("Shares", comment: "Bill split: tab that splits by shares, like 2 shares to 1.")
        case .items: Text("Items", comment: "Bill split: tab that splits a scanned receipt by who had which item.")
        }
    }
}

/// The tick next to someone on the split page.
private struct SplitCheckbox: View {
    let isOn: Bool

    var body: some View {
        RoundedRectangle(cornerRadius: 7)
            .fill(isOn ? .white : .clear)
            .strokeBorder(.white.opacity(isOn ? 0 : 0.4), lineWidth: 2)
            .frame(width: 26, height: 26)
            .overlay {
                if isOn {
                    Image(systemName: "checkmark")
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(.black)
                }
            }
            .accessibilityHidden(true)
    }
}
