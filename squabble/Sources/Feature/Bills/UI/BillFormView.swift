import SwiftUI

/// The sheet that adds or edits a bill, in two pages like a payment: how much and what for,
/// worked out on the calculator pad, then who paid and how it's split (`BillSplitView`). A
/// new bill is dated the day it's added.
struct BillFormView: View {
    let group: SquabbleGroup
    let uid: String
    let onSave: (Bill, _ isNew: Bool) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(RatesStore.self) private var rates: RatesStore?
    @State private var draft: BillDraft
    /// What the sheet opened with, so it can tell whether anything would be lost.
    @State private var original: BillDraft
    @State private var path: [Page] = []
    /// The pad is up for the amount; off while the title has the system keyboard.
    @State private var isTypingAmount: Bool
    @State private var padHeight: CGFloat = 0
    /// The page's height with no keyboard up, to tell how far the keyboard reaches.
    @State private var fullPageSize: CGSize = .zero
    @FocusState private var isTitleFocused: Bool

    private enum Page: Hashable {
        case currency
        case split
    }

    init(draft: BillDraft, group: SquabbleGroup, uid: String, onSave: @escaping (Bill, _ isNew: Bool) -> Void) {
        self.group = group
        self.uid = uid
        self.onSave = onSave
        _draft = State(initialValue: draft)
        _original = State(initialValue: draft)
        _isTypingAmount = State(initialValue: draft.isNew)
    }

    var body: some View {
        NavigationStack(path: $path) {
            amountPage
                .background { Color.backdropDeep.ignoresSafeArea() }
                .navigationDestination(for: Page.self) { page in
                    Group {
                        switch page {
                        case .currency:
                            SquabbleCurrencyPicker(
                                selection: Binding(get: { draft.currencyCode }, set: { draft.setCurrency($0) }),
                                allowed: currencies
                            )
                        case .split:
                            BillSplitView(draft: $draft, group: group, me: uid, onSave: save)
                        }
                    }
                    .background { Color.backdropDeep.ignoresSafeArea() }
                }
        }
        .tint(.white)
        .interactiveDismissDisabled(draft != original)
        // Once the pad goes, a sum is worked out and only its result stays.
        .onChange(of: isTypingAmount) { _, isTyping in
            if !isTyping, draft.amount.hasOperator { draft.pressAmount(.equals) }
        }
    }

    /// The sheet shrinks for the keyboard, carrying anything at its bottom up with it. Read in
    /// the same layout pass as the shrink (not through state, which lands a beat late), the
    /// keyboard's reach moves the pad back down and makes room under the button inside the
    /// keyboard's own animation: the keyboard slides up over the pad, like one keyboard
    /// replacing another, and the button barely moves.
    private var amountPage: some View {
        GeometryReader { proxy in
            amountContent(keyboard: fullPageSize.width == proxy.size.width
                ? max(0, fullPageSize.height - proxy.size.height)
                : 0)
        }
        .onGeometryChange(for: CGSize.self, of: \.size) { size in
            if size.width != fullPageSize.width || size.height > fullPageSize.height {
                fullPageSize = size
            }
        }
        .navigationTitle(draft.isNew
            ? Text("Add a bill", comment: "Squabble page: button at the bottom that adds a bill.")
            : Text("Edit bill", comment: "Bill form: title when editing."))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { cancelButton }
    }

    private func amountContent(keyboard: CGFloat) -> some View {
        ScrollView {
            VStack(spacing: 20) {
                amountReadout
                    .padding(.top, 24)
                VStack(spacing: 8) {
                    currencyChip
                    if let conversion {
                        Text(verbatim: conversion)
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.6))
                    }
                }
                titleField
                    .padding(.top, 12)
            }
            .padding(.horizontal, 16)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        // iOS 26's soft fade under the bar; iOS 27 no longer defaults to it.
        .scrollEdgeEffectStyle(.soft, for: [.top, .bottom])
        .foregroundStyle(.white)
        .safeAreaBar(edge: .bottom) { bottomBar(keyboard: keyboard) }
        .overlay(alignment: .bottom) { pad.offset(y: keyboard) }
    }

    private var amountReadout: some View {
        CalculatorReadout(
            expression: draft.amount,
            placeholder: "0",
            suffix: CurrencySymbol.suffix(for: draft.currencyCode),
            isActive: isTypingAmount
        )
        .font(.system(size: 52, weight: .bold, design: .rounded))
        .minimumScaleFactor(0.35)
        .frame(maxWidth: .infinity)
        .contentShape(.rect)
        .onTapGesture {
            isTitleFocused = false
            typeAmount()
        }
        .accessibilityAddTraits(.isButton)
    }

    private var currencyChip: some View {
        Button {
            isTitleFocused = false
            path.append(.currency)
        } label: {
            HStack(spacing: 6) {
                CurrencyFlag(option: CurrencyOption(code: draft.currencyCode), size: 18)
                Text(verbatim: draft.currencyCode)
                    .font(.subheadline.weight(.semibold))
                Image(systemName: "chevron.down")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.white.opacity(0.7))
            }
            .padding(.leading, 10)
            .padding(.trailing, 14)
            .padding(.vertical, 10)
            .background(.white.opacity(0.1), in: .capsule)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Currency: \(CurrencyOption(code: draft.currencyCode).name)", comment: "Bill form: the currency button, for VoiceOver; the currency's name."))
    }

    /// What a bill in another currency comes to in the squabble's, at today's rate; it's
    /// converted at its own day's once saved.
    private var conversion: String? {
        guard draft.currencyCode != group.currencyCode,
              let total = draft.total,
              let amount = rates?.rates?.amount(of: total, in: group.currencyCode),
              let converted = Money(rounding: amount, currencyCode: group.currencyCode)
        else { return nil }
        return String(localized: "About \(converted.formatted()) in this squabble", comment: "Bill form: under the currency; the amount in the squabble's own currency.")
    }

    /// The squabble's own currency and every one the server can convert from.
    private var currencies: Set<String> {
        (rates?.rates?.currencyCodes ?? []).union([group.currencyCode, draft.currencyCode])
    }

    private var titleField: some View {
        // The hint is drawn here rather than as the field's prompt: UIKit lays its placeholder
        // out again inside the keyboard's animation as the field lets go, and it dropped to the
        // bottom of the sheet and slid back up.
        TextField(text: Binding(get: { draft.title }, set: { draft.setTitle($0) })) { EmptyView() }
        .background(alignment: .leading) {
            if draft.title.isEmpty {
                Text("What was it for?", comment: "Bill form: placeholder in the title field.")
                    .foregroundStyle(.white.opacity(0.5))
                    .accessibilityHidden(true)
            }
        }
        .accessibilityLabel(Text("What was it for?", comment: "Bill form: placeholder in the title field."))
        .focused($isTitleFocused)
        .submitLabel(.done)
        .onSubmit { isTitleFocused = false }
        // While the pad is up, the tap goes to the row below, which puts the pad away first.
        .allowsHitTesting(!isTypingAmount)
        .padding(.leading, 20)
        .padding(.trailing, draft.title.isEmpty ? 20 : 50)
        .overlay(alignment: .trailing) {
            if !draft.title.isEmpty {
                Button {
                    draft.setTitle("")
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.body)
                        .foregroundStyle(.white.opacity(0.5))
                        .frame(width: 44, height: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .padding(.trailing, 6)
                .accessibilityLabel(Text("Clear", comment: "Bill form: button in the title field that empties it, for VoiceOver."))
            }
        }
        .frame(minHeight: 56)
        .background(.white.opacity(0.08), in: .rect(cornerRadius: SquabbleMetrics.cornerRadius))
        // The field itself is only as tall as its text.
        .contentShape(.rect)
        .onTapGesture { editTitle() }
    }

    /// The keyboard slides up over the pad, which goes once it's covered.
    private func editTitle() {
        isTitleFocused = true
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(250))
            guard isTitleFocused else { return }
            // Its top row stands a little above the keyboard, so it fades rather than vanish.
            withAnimation(.easeOut(duration: 0.15)) { isTypingAmount = false }
        }
    }

    /// The other way round: the pad goes in under the keyboard, which slides away off it.
    private func typeAmount() {
        guard isTitleFocused else {
            withAnimation(.snappy) { isTypingAmount = true }
            return
        }
        isTypingAmount = true
        isTitleFocused = false
    }

    /// With something entered, the cross asks first, as a menu rather than a confirmation
    /// dialog: SwiftUI holds a sheet's dismissal until a dialog has finished going away, which
    /// left the sheet sitting there for most of a second after "Discard". A menu doesn't.
    @ToolbarContentBuilder
    private var cancelButton: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            if draft != original {
                Menu {
                    Section {
                        Button(role: .destructive) {
                            dismiss()
                        } label: {
                            Text("Discard", comment: "Create squabble: button in the cancel prompt that throws the entries away.")
                        }
                    } header: {
                        Text("Discard this bill?", comment: "Bill form: title of the prompt when cancelling with something entered.")
                    }
                } label: {
                    Image(systemName: "xmark")
                }
                .accessibilityLabel(Text("Cancel", comment: "Bill form: the cross that closes the sheet, for VoiceOver."))
            } else {
                Button(role: .cancel) { dismiss() }
            }
        }
    }

    private func bottomBar(keyboard: CGFloat) -> some View {
        VStack(spacing: 0) {
            Button {
                isTitleFocused = false
                path.append(.split)
            } label: {
                Text("Continue", comment: "Bill form: button on the first page that goes on to the split.")
            }
            .buttonStyle(.squabblePrimary)
            .disabled(!draft.canContinue)
            .padding(.horizontal, 24)
            // Room for the pad; the sheet itself makes room for the keyboard, which is about
            // as tall, so the button barely moves as one replaces the other.
            Color.clear.frame(height: max(0, (isTypingAmount ? padHeight + 14 : 0) - keyboard))
        }
        .padding(.top, 8)
        // Keeps clear air between the button and the keyboard when it's up.
        .padding(.bottom, 12)
        .frame(maxWidth: 560)
    }

    @ViewBuilder
    private var pad: some View {
        if isTypingAmount {
            CalculatorPad(showsSeparator: CurrencyPrecision.fractionDigits(for: draft.currencyCode) > 0) { key in
                draft.pressAmount(key)
            }
            .frame(maxWidth: 560)
            .padding(.bottom, 12)
            .onGeometryChange(for: CGFloat.self, of: { $0.size.height - 12 }) { padHeight = $0 }
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }

    private func save() {
        guard let bill = draft.makeBill(by: uid) else { return }
        onSave(bill, draft.isNew)
        dismiss()
    }
}
