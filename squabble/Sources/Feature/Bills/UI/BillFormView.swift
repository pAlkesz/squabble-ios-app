import SwiftUI
// The keyboard notification's name only.
import UIKit

/// Adds or edits a bill, in two pages like a payment: how much and what for, worked out on the
/// calculator pad, then who paid and how it's split (`BillSplitView`). A new bill is its own
/// sheet; an edit is pushed inside the bill's details (`isPushed`), as on Revolut, and goes back
/// to them once saved. A new bill is dated the day it's added.
struct BillFormView: View {
    let group: SquabbleGroup
    let uid: String
    /// Pushed onto another stack rather than a sheet of its own: no stack of its own, and a
    /// back button that asks before throwing changes away.
    var isPushed = false
    let onSave: (Bill, _ isNew: Bool) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(RatesStore.self) private var rates: RatesStore?
    @State private var draft: BillDraft
    /// What the sheet opened with, so it can tell whether anything would be lost.
    @State private var original: BillDraft
    @State private var isPickingCurrency = false
    @State private var isSplitting = false
    @State private var isConfirmingDiscard = false
    @State private var isScanning = false
    /// A receipt waiting for the user to agree to replace the items already on the form.
    @State private var replacingReceipt: ScannedReceipt?
    /// The pad is up for the amount; off while the title has the system keyboard.
    @State private var isTypingAmount: Bool
    @State private var padHeight: CGFloat = 0
    /// The page's height with no keyboard up, to tell how far the keyboard reaches.
    @State private var fullPageSize: CGSize = .zero
    @State private var isKeyboardUp = false
    @FocusState private var isTitleFocused: Bool

    init(draft: BillDraft, group: SquabbleGroup, uid: String, isPushed: Bool = false, onSave: @escaping (Bill, _ isNew: Bool) -> Void) {
        self.group = group
        self.uid = uid
        self.isPushed = isPushed
        self.onSave = onSave
        _draft = State(initialValue: draft)
        _original = State(initialValue: draft)
        // Up from the start, an edit's too, as on Revolut.
        _isTypingAmount = State(initialValue: true)
        // A scanned receipt with a title goes straight on to who had what.
        _isSplitting = State(initialValue: draft.isNew && draft.mode == .items && draft.canContinue)
    }

    var body: some View {
        if isPushed {
            pages
                .navigationBarBackButtonHidden()
        } else {
            NavigationStack { pages }
                .tint(.white)
                .interactiveDismissDisabled(hasChanges)
        }
    }

    /// A scanned receipt counts as entered, even untouched.
    private var hasChanges: Bool {
        draft != original || (draft.isNew && !draft.items.isEmpty)
    }

    private func use(_ receipt: ScannedReceipt) {
        withAnimation(.snappy) { draft.apply(receipt) }
        if draft.canContinue {
            isTitleFocused = false
            isSplitting = true
        }
    }

    private var pages: some View {
        amountPage
            .background { Color.backdropDeep.ignoresSafeArea() }
            .navigationDestination(isPresented: $isPickingCurrency) {
                SquabbleCurrencyPicker(
                    selection: Binding(get: { draft.currencyCode }, set: { draft.setCurrency($0) }),
                    allowed: currencies
                )
                .background { Color.backdropDeep.ignoresSafeArea() }
            }
            .navigationDestination(isPresented: $isSplitting) {
                BillSplitView(draft: $draft, group: group, me: uid, onSave: save)
                    .background { Color.backdropDeep.ignoresSafeArea() }
            }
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
            // With no keyboard anywhere near, the page is as tall as it gets: take it as it is,
            // smaller too. A first size measured mid-push (as an edit inside the bill's details)
            // came out taller than the page and pushed the pad's bottom row off the sheet.
            if !isKeyboardUp || size.width != fullPageSize.width || size.height > fullPageSize.height {
                fullPageSize = size
            }
        }
        // Only to know when the page's height can be trusted again, never to move anything.
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardDidHideNotification)) { _ in
            isKeyboardUp = false
        }
        .navigationTitle(draft.isNew
            ? Text("Add a bill", comment: "Squabble page: button at the bottom that adds a bill.")
            : Text("Edit bill", comment: "Bill form: title when editing."))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            cancelButton
            ToolbarItem(placement: .primaryAction) {
                Button {
                    isTitleFocused = false
                    isScanning = true
                } label: {
                    Image(systemName: "doc.viewfinder")
                }
                .accessibilityLabel(Text("Scan a receipt", comment: "Receipt scan: title of the sheet, and the button that opens it."))
            }
        }
        .sheet(isPresented: $isScanning) {
            ReceiptScanSheet(currencyCode: draft.currencyCode, currencies: currencies) { receipt in
                if draft.items.isEmpty { use(receipt) } else { replacingReceipt = receipt }
            }
            .presentationBackground(Color.backdropDeep)
        }
        .confirmationDialog(
            Text("Replace the items?", comment: "Bill form: title of the prompt when a new scan would replace items already on the bill."),
            isPresented: Binding(get: { replacingReceipt != nil }, set: { if !$0 { replacingReceipt = nil } }),
            titleVisibility: .visible,
            presenting: replacingReceipt
        ) { receipt in
            Button(role: .destructive) {
                use(receipt)
            } label: {
                Text("Replace them", comment: "Bill form: puts the new scan's items in place of the old ones.")
            }
            Button(role: .cancel) {} label: {
                Text("Keep the old ones", comment: "Bill form: keeps the items already on the bill.")
            }
        } message: { _ in
            Text("This bill already has items, and who had what goes with them.", comment: "Bill form: why replacing the items matters.")
        }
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
            isPickingCurrency = true
        } label: {
            HStack(spacing: 6) {
                CurrencyFlag(option: CurrencyOption(code: draft.currencyCode), size: 18)
                Text(verbatim: draft.currencyCode)
                    .font(.subheadline.weight(.semibold))
                // Forward, not down: it pushes the list rather than dropping a menu.
                Image(systemName: "chevron.forward")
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
        // The hint, and the title while the field isn't being edited, are drawn here and
        // UIKit's own are hidden: as the field lets go, UIKit lays its text out again inside
        // the keyboard's animation, and it dropped to the bottom of the sheet and slid back up.
        TextField(text: Binding(get: { draft.title }, set: { draft.setTitle($0) })) { EmptyView() }
        .foregroundStyle(isTitleFocused ? .white : .clear)
        .background(alignment: .leading) {
            Group {
                if draft.title.isEmpty {
                    Text("What was it for?", comment: "Bill form: placeholder in the title field.")
                        .foregroundStyle(.white.opacity(0.5))
                } else if !isTitleFocused {
                    Text(verbatim: draft.title)
                        .lineLimit(1)
                }
            }
            .accessibilityHidden(true)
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
        // Before the keyboard moves anything: its notice arrives after the page has shrunk.
        isKeyboardUp = true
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

    private func leave() {
        if hasChanges { isConfirmingDiscard = true } else { dismiss() }
    }

    @ToolbarContentBuilder
    private var cancelButton: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Group {
                if isPushed {
                    Button {
                        leave()
                    } label: {
                        Image(systemName: "chevron.backward")
                    }
                    .accessibilityLabel(Text("Back", comment: "Bill form: the button that goes back to the bill's details, for VoiceOver."))
                } else {
                    Button(role: .cancel) { leave() }
                }
            }
            .confirmationDialog(
                draft.isNew
                    ? Text("Discard this bill?", comment: "Bill form: title of the prompt when cancelling with something entered.")
                    : Text("Discard your changes?", comment: "Bill form: title of the prompt when leaving an edit with something changed."),
                isPresented: $isConfirmingDiscard,
                titleVisibility: .visible
            ) {
                Button(role: .destructive) {
                    dismiss()
                } label: {
                    Text("Discard", comment: "Create squabble: button in the cancel prompt that throws the entries away.")
                }
                Button(role: .cancel) {} label: {
                    Text("Keep editing", comment: "Create squabble: button in the cancel prompt that goes back to the sheet.")
                }
            }
        }
    }

    private func bottomBar(keyboard: CGFloat) -> some View {
        VStack(spacing: 0) {
            Button {
                isTitleFocused = false
                isSplitting = true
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
        // Pushed, the details take it off their own stack: its dismiss closed the whole sheet.
        if !isPushed { dismiss() }
    }
}
