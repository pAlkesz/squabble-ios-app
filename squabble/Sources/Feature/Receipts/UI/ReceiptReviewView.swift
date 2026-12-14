import SwiftUI

/// What the reader made of the receipt, to check before it goes anywhere: every line, the
/// extras and the total can be fixed, and the page says whether it all adds up
/// (docs/specs/receipt-scanning.md, "The flow", "Adding up").
struct ReceiptReviewView: View {
    @Binding var review: ReceiptReview
    let reader: ReceiptReaderKind
    let canTryOther: Bool
    let isReading: Bool
    let onTryOther: () -> Void
    let onUse: () -> Void

    /// Which amount has the pad: a row's id, or `totalID`.
    @State private var editing: String?
    @FocusState private var focusedName: String?
    @State private var showsTranslation = true

    private static let totalID = "total"
    private let appLanguage = AppLanguage.current

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if review.isTranslatable(into: appLanguage) {
                    TranslationSwitch(language: review.language, showsTranslation: $showsTranslation)
                        .frame(maxWidth: .infinity)
                }
                status
                section(Text("What was bought", comment: "Receipt review: header above the item lines.")) {
                    ForEach(review.lines) { row in
                        lineRow(row)
                    }
                    addLineButton
                }
                if !review.extras.isEmpty {
                    section(Text("Extras", comment: "Receipt review: header above service charge, tip, discounts and rounding.")) {
                        ForEach(review.extras) { row in
                            extraRow(row)
                        }
                    }
                }
                section(Text("Total", comment: "Receipt review: header above the receipt's total.")) {
                    totalRow
                }
                Text("Read by \(ReceiptScanView.name(of: reader))", comment: "Receipt review: which reader read it; its name.")
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.5))
            }
            .padding(16)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .scrollEdgeEffectStyle(.soft, for: [.top, .bottom])
        .scrollDismissesKeyboard(.interactively)
        .foregroundStyle(.white)
        .navigationTitle(Text("Check the lines", comment: "Receipt review: title of the page."))
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaBar(edge: .bottom) { bottomBar }
        .onChange(of: focusedName) { _, name in
            if name != nil { withAnimation(.snappy) { editing = nil } }
        }
        .onChange(of: editing) { left, _ in
            // Once the pad moves on, a sum is worked out and only its result stays.
            guard let left else { return }
            if left == Self.totalID {
                if review.total.hasOperator { review.pressTotal(.equals) }
            } else if (review.lines + review.extras).first(where: { $0.id == left })?.amount.hasOperator == true {
                review.press(.equals, on: left)
            }
        }
    }

    // MARK: - Status

    private var status: some View {
        let (icon, color, text) = statusLine
        return HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(color)
            Text(verbatim: text)
                .font(.subheadline)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(16)
        .background(.white.opacity(0.08), in: .rect(cornerRadius: SquabbleMetrics.cornerRadius))
        .animation(.snappy, value: text)
    }

    private var statusLine: (String, Color, String) {
        if review.unreadableCount > 0 {
            return ("exclamationmark.triangle.fill", Color.nudge, String(localized: "\(review.unreadableCount) amounts I couldn't read. Tap them to fix.", comment: "Receipt review: how many amounts couldn't be read."))
        }
        guard let difference = review.difference else {
            return ("questionmark.circle.fill", .white.opacity(0.7), String(localized: "No total on it, so the lines' sum is the total.", comment: "Receipt review: the receipt had no total."))
        }
        guard difference.minorUnits != 0 else {
            return ("checkmark.circle.fill", Color.accent, String(localized: "It all adds up. Still, check the names: swapped lines add up too.", comment: "Receipt review: the lines add up to the total."))
        }
        let gap = Money(minorUnits: abs(difference.minorUnits), currencyCode: difference.currencyCode).formatted()
        return ("exclamationmark.triangle.fill", Color.nudge, String(localized: "I'm \(gap) off. Check the lines, or go ahead anyway: the difference is spread like a tip.", comment: "Receipt review: the lines don't add up to the total; by how much."))
    }

    // MARK: - Rows

    private func section<Content: View>(_ title: Text, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SquabbleSectionHeader(title)
            VStack(spacing: 0) {
                content()
            }
            .padding(.vertical, 4)
            .background(.white.opacity(0.08), in: .rect(cornerRadius: SquabbleMetrics.cornerRadius))
        }
    }

    private func lineRow(_ row: ReceiptReview.Row) -> some View {
        HStack(spacing: 10) {
            nameField(row, placeholder: Text("Item", comment: "Receipt review: placeholder in an item line's name."))
            quantityMenu(row)
            amountButton(row)
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 52)
        .contextMenu { deleteButton(row) }
    }

    private func extraRow(_ row: ReceiptReview.Row) -> some View {
        HStack(spacing: 10) {
            nameField(row, placeholder: Text("Extra", comment: "Receipt review: placeholder in an extra's label."))
            Button {
                review.toggleDeduction(of: row.id)
            } label: {
                Image(systemName: row.isDeduction ? "minus" : "plus")
                    .font(.caption.weight(.bold))
                    .frame(width: 30, height: 30)
                    .background(.white.opacity(0.12), in: .circle)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(row.isDeduction
                ? Text("Comes off the total", comment: "Receipt review: an extra that's taken off, like a discount, for VoiceOver.")
                : Text("Adds to the total", comment: "Receipt review: an extra that's added, like a service charge, for VoiceOver."))
            amountButton(row)
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 52)
        .contextMenu { deleteButton(row) }
    }

    private func nameField(_ row: ReceiptReview.Row, placeholder: Text) -> some View {
        let shown = review.shownName(of: row, in: appLanguage, translated: showsTranslation)
        // Only a real edit renames: that drops the translations, as the user's words become the name.
        return TextField(text: Binding(get: { shown }, set: { if $0 != shown { review.setName($0, of: row.id) } }), prompt: placeholder.foregroundStyle(.white.opacity(0.4))) {
            placeholder
        }
        .focused($focusedName, equals: row.id)
        .submitLabel(.done)
        .lineLimit(1)
    }

    private func quantityMenu(_ row: ReceiptReview.Row) -> some View {
        Menu {
            Picker(selection: Binding(get: { row.quantity }, set: { review.setQuantity($0, of: row.id) })) {
                ForEach(1...20, id: \.self) { count in
                    Text(verbatim: "× \(count)").tag(count)
                }
            } label: {
                Text("How many", comment: "Receipt review: the menu that sets how many of an item there were.")
            }
        } label: {
            Text(verbatim: "× \(row.quantity)")
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(.white.opacity(row.quantity > 1 ? 1 : 0.5))
                .padding(.horizontal, 10)
                .frame(height: 30)
                .background(.white.opacity(0.1), in: .capsule)
        }
        .accessibilityLabel(Text("Quantity \(row.quantity)", comment: "Receipt review: how many of an item, for VoiceOver."))
    }

    private func amountButton(_ row: ReceiptReview.Row) -> some View {
        amountLabel(
            id: row.id,
            expression: row.amount,
            prefix: row.isDeduction ? "−" : "",
            isUnreadable: review.minorUnits(of: row) == nil
        )
    }

    private var totalRow: some View {
        HStack {
            (review.readTotal == nil
                ? Text("Not on the receipt", comment: "Receipt review: in place of the total when none was read.")
                : Text("To pay", comment: "Receipt review: label of the total."))
                .foregroundStyle(.white.opacity(0.7))
            Spacer(minLength: 8)
            amountLabel(id: Self.totalID, expression: review.total, prefix: "", isUnreadable: false)
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 52)
    }

    private func amountLabel(id: String, expression: AmountExpression, prefix: String, isUnreadable: Bool) -> some View {
        let isEditing = editing == id
        return Button {
            focusedName = nil
            withAnimation(.snappy) { editing = isEditing ? nil : id }
        } label: {
            Group {
                if isEditing || !expression.isEmpty {
                    CalculatorReadout(
                        expression: expression,
                        placeholder: "0",
                        suffix: CurrencySymbol.suffix(for: review.currencyCode),
                        isActive: isEditing
                    )
                } else {
                    Text(verbatim: isUnreadable ? "?" : "–")
                }
            }
            .overlay(alignment: .leading) {
                if !prefix.isEmpty, !expression.isEmpty {
                    Text(verbatim: prefix).offset(x: -12)
                }
            }
            .font(.body.weight(.semibold))
            .monospacedDigit()
            .foregroundStyle(isUnreadable ? Color.nudge : .white)
            .padding(.vertical, 6)
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(isUnreadable ? Color.nudge : .white.opacity(isEditing ? 0.9 : 0.4))
                    .frame(height: 1)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .fixedSize()
    }

    private func deleteButton(_ row: ReceiptReview.Row) -> some View {
        Button(role: .destructive) {
            withAnimation(.snappy) {
                if editing == row.id { editing = nil }
                review.remove(row.id)
            }
        } label: {
            Label {
                Text("Remove line", comment: "Receipt review: context menu action that deletes a line.")
            } icon: {
                Image(systemName: "trash")
            }
        }
    }

    private var addLineButton: some View {
        Button {
            withAnimation(.snappy) {
                let id = review.addLine()
                editing = nil
                focusedName = id
            }
        } label: {
            Label {
                Text("Add a line", comment: "Receipt review: adds an empty item line.")
            } icon: {
                Image(systemName: "plus")
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Color.accent)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16)
            .frame(minHeight: 48)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Bottom

    private var bottomBar: some View {
        VStack(spacing: 12) {
            if let problem = review.problem, editing == nil {
                Text(verbatim: Self.text(for: problem))
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.8))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)
            }
            if canTryOther, editing == nil {
                SquabbleGlassButton(
                    title: LocalizedStringResource("Read it again with the other one", comment: "Receipt review: reads the same photo with the other reader, to compare."),
                    systemImage: "arrow.triangle.2.circlepath",
                    isLoading: isReading,
                    action: onTryOther
                )
                .padding(.horizontal, 24)
            }
            Button(action: onUse) {
                Text("Use these", comment: "Receipt review: puts the checked lines into the bill.")
            }
            .buttonStyle(.squabblePrimary)
            .disabled(review.problem != nil)
            .padding(.horizontal, 24)
            if let editing {
                CalculatorPad(showsSeparator: CurrencyPrecision.fractionDigits(for: review.currencyCode) > 0) { key in
                    press(key, on: editing)
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .padding(.top, 8)
        .padding(.bottom, 12)
        .frame(maxWidth: 560)
    }

    private func press(_ key: AmountExpression.Key, on id: String) {
        let expression = id == Self.totalID ? review.total : (review.lines + review.extras).first { $0.id == id }?.amount
        // "=" with nothing to work out closes the pad, as Done would.
        if key == .equals, expression?.hasOperator != true {
            withAnimation(.snappy) { editing = nil }
        } else if id == Self.totalID {
            review.pressTotal(key)
        } else {
            review.press(key, on: id)
        }
    }

    private static func text(for problem: ReceiptReview.Problem) -> String {
        switch problem {
        case .unreadable(let count):
            String(localized: "Fix the \(count) amounts marked first.", comment: "Receipt review: above Use these while amounts can't be read; how many.")
        case .nothingToSplit:
            String(localized: "Nothing to split yet. Add a line.", comment: "Receipt review: above Use these when there are no lines or the total is zero.")
        case .tooLarge:
            String(localized: "That's more than one bill can hold. Split it into two.", comment: "Receipt review: above Use these when the receipt is too big for a bill.")
        }
    }
}
