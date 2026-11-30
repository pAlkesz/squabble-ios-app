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
    @State private var isConfirmingDiscard = false
    /// The pad is up for the amount; off while the title has the system keyboard.
    @State private var isTypingAmount: Bool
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
    }

    private var amountPage: some View {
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
        .navigationTitle(draft.isNew
            ? Text("Add a bill", comment: "Squabble page: button at the bottom that adds a bill.")
            : Text("Edit bill", comment: "Bill form: title when editing."))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { cancelButton }
        .safeAreaBar(edge: .bottom) { bottomBar }

    }

    private var amountReadout: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            CalculatorReadout(expression: draft.amount, placeholder: "0", isActive: isTypingAmount)
                .font(.system(size: 60, weight: .bold, design: .rounded))
                .minimumScaleFactor(0.35)
            Text(verbatim: draft.currencyCode)
                .font(.title2.weight(.semibold))
                .foregroundStyle(.white.opacity(0.6))
                .fixedSize()
        }
        .frame(maxWidth: .infinity)
        .contentShape(.rect)
        .onTapGesture {
            isTitleFocused = false
            withAnimation(.snappy) { isTypingAmount = true }
        }
        .accessibilityAddTraits(.isButton)
    }

    private var currencyChip: some View {
        Button {
            isTitleFocused = false
            path.append(.currency)
        } label: {
            HStack(spacing: 8) {
                CurrencyFlag(option: CurrencyOption(code: draft.currencyCode), size: 24)
                Text(verbatim: draft.currencyCode)
                    .font(.body.weight(.semibold))
                Image(systemName: "chevron.down")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(.white.opacity(0.7))
            }
            .padding(.leading, 8)
            .padding(.trailing, 14)
            .padding(.vertical, 8)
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
        TextField(
            "Title",
            text: Binding(get: { draft.title }, set: { draft.setTitle($0) }),
            prompt: Text("What was it for?", comment: "Bill form: placeholder in the title field.")
                .foregroundStyle(.white.opacity(0.5))
        )
        .focused($isTitleFocused)
        .submitLabel(.done)
        .onSubmit { isTitleFocused = false }
        // While the pad is up, the tap goes to the row below, which puts the pad away first.
        .allowsHitTesting(!isTypingAmount)
        .padding(.horizontal, 20)
        .frame(minHeight: 56)
        .background(.white.opacity(0.08), in: .rect(cornerRadius: SquabbleMetrics.cornerRadius))
        // The field itself is only as tall as its text.
        .contentShape(.rect)
        .onTapGesture { editTitle() }
    }

    /// The pad goes first and the keyboard comes a moment later: swapped in one update, the
    /// button stayed under the keyboard instead of riding up above it.
    private func editTitle() {
        guard isTypingAmount else {
            isTitleFocused = true
            return
        }
        isTypingAmount = false
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(50))
            isTitleFocused = true
        }
    }

    @ToolbarContentBuilder
    private var cancelButton: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button(role: .cancel) {
                if draft != original { isConfirmingDiscard = true } else { dismiss() }
            }
            .confirmationDialog(
                Text("Discard this bill?", comment: "Bill form: title of the prompt when cancelling with something entered."),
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

    private var bottomBar: some View {
        VStack(spacing: 14) {
            Button {
                isTitleFocused = false
                path.append(.split)
            } label: {
                Text("Continue", comment: "Bill form: button on the first page that goes on to the split.")
            }
            .buttonStyle(.squabblePrimary)
            .disabled(!draft.canContinue)
            .padding(.horizontal, 24)
            if isTypingAmount {
                CalculatorPad(showsSeparator: CurrencyPrecision.fractionDigits(for: draft.currencyCode) > 0) { key in
                    draft.pressAmount(key)
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .padding(.top, 8)
        // Keeps clear air between the button and the keyboard when it's up.
        .padding(.bottom, 12)
        .frame(maxWidth: 560)
    }

    private func save() {
        guard let bill = draft.makeBill(by: uid) else { return }
        onSave(bill, draft.isNew)
        dismiss()
    }
}
