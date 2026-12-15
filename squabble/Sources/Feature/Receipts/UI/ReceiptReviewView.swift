import SwiftUI

/// What the reader made of the receipt, to check before it goes anywhere: every line and extra
/// can be fixed, the total is what the ticked ones come to, and the receipt's own total shows
/// only when the lines don't match it
/// (docs/specs/receipt-scanning.md, "The flow", "Adding up").
struct ReceiptReviewView: View {
    @Binding var review: ReceiptReview
    let onUse: () -> Void

    /// Which row's amount has the pad.
    @State private var editing: String?
    @FocusState private var focusedName: String?
    @State private var showsTranslation = true
    /// The row being edited, as it was before: a name left blank goes back to it.
    @State private var rowBeforeEditing: ReceiptReview.Row?
    @State private var closePadForKeyboard: Task<Void, Never>?

    private let appLanguage = AppLanguage.current

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if review.isTranslatable(into: appLanguage) {
                    TranslationSwitch(language: review.language, showsTranslation: $showsTranslation)
                        .frame(maxWidth: .infinity)
                }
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
                    printedTotalRow
                }
            }
            .padding(16)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .scrollEdgeEffectStyle(.soft, for: [.top, .bottom])
        .scrollDismissesKeyboard(.interactively)
        .keepsEditedRowVisible(focusedName ?? editing)
        .foregroundStyle(.white)
        .navigationTitle(Text("Look right?", comment: "Receipt review: title of the page, asking the user to confirm what was read."))
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaBar(edge: .bottom) { bottomBar }
        // From the pad to a name: the pad stays until the keyboard starts coming up, then goes
        // with it. Closing it at once dropped Done to the bottom, and the keyboard, a moment
        // later, pushed it back up.
        .onChange(of: focusedName) { _, name in
            guard name != nil, editing != nil else { return }
            closePadForKeyboard?.cancel()
            closePadForKeyboard = Task {
                // A hardware keyboard never shows one.
                try? await Task.sleep(for: .milliseconds(400))
                guard !Task.isCancelled else { return }
                withAnimation(.snappy) { editing = nil }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { note in
            guard editing != nil, focusedName != nil else { return }
            closePadForKeyboard?.cancel()
            let duration = (note.userInfo?[UIResponder.keyboardAnimationDurationUserInfoKey] as? Double) ?? 0.25
            withAnimation(.easeOut(duration: max(duration, 0.2))) { editing = nil }
        }
        .onChange(of: editing) { left, _ in
            // Once the pad moves on, a sum is worked out and only its result stays; a blank is 0.
            if let left { review.settleAmount(of: left) }
        }
        // A row is left once neither its name nor its amount is being edited: moving from a new
        // line's name to its amount doesn't count.
        .onChange(of: focusedName ?? editing) { left, now in
            if let left {
                withAnimation(.snappy) { review.settleName(of: left, before: rowBeforeEditing) }
            }
            rowBeforeEditing = now.flatMap(review.row)
        }
    }

    // MARK: - Status

    /// What's off, right above Done, the way the split page says what stops a bill; nothing when
    /// it all adds up.
    private var hint: String? {
        if let problem = review.problem, let text = Self.text(for: problem) { return text }
        return nil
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
            checkbox(row)
            quantityMenu(row)
                .opacity(row.isIncluded ? 1 : 0.35)
                .disabled(!row.isIncluded)
            nameField(row, placeholder: Text("Item", comment: "Receipt review: placeholder in an item line's name."))
            amountButton(row)
        }
        .padding(.leading, 12)
        .padding(.trailing, 16)
        .frame(minHeight: 52)
        .editableRow(row.id)
        .contextMenu { deleteButton(row) }
    }

    private func extraRow(_ row: ReceiptReview.Row) -> some View {
        HStack(spacing: 10) {
            checkbox(row)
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
            .opacity(row.isIncluded ? 1 : 0.35)
            .disabled(!row.isIncluded)
            amountButton(row)
        }
        .padding(.leading, 12)
        .padding(.trailing, 16)
        .frame(minHeight: 52)
        .editableRow(row.id)
        .contextMenu { deleteButton(row) }
    }

    /// Ticked by default; unticked, the line is crossed out and left off the bill.
    private func checkbox(_ row: ReceiptReview.Row) -> some View {
        Button {
            withAnimation(.snappy(duration: 0.2)) {
                if editing == row.id { editing = nil }
                if focusedName == row.id { focusedName = nil }
                review.toggleIncluded(of: row.id)
            }
        } label: {
            Image(systemName: row.isIncluded ? "checkmark.circle.fill" : "circle")
                .font(.title3)
                .foregroundStyle(row.isIncluded ? AnyShapeStyle(Color.accent) : AnyShapeStyle(.white.opacity(0.35)))
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 28, height: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("On the bill", comment: "Receipt review: the tick that keeps a line on the bill, for VoiceOver."))
        .accessibilityAddTraits(row.isIncluded ? .isSelected : [])
    }

    @ViewBuilder
    private func nameField(_ row: ReceiptReview.Row, placeholder: Text) -> some View {
        let shown = review.shownName(of: row, in: appLanguage, translated: showsTranslation)
        if row.isIncluded {
            editableName(row, shown: shown, placeholder: placeholder)
        } else {
            Text(verbatim: shown)
                .strikethrough()
                .foregroundStyle(.white.opacity(0.4))
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func editableName(_ row: ReceiptReview.Row, shown: String, placeholder: Text) -> some View {
        // Only a real edit renames: that drops the translations, as the user's words become the name.
        TextField(text: Binding(get: { shown }, set: { if $0 != shown { review.setName($0, of: row.id) } }), prompt: placeholder.foregroundStyle(.white.opacity(0.4))) {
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
            // The category icon, then the quantity ("2 × Beer", as on the Items tab), both opening
            // the menu. A single one goes without a chip when there's an icon, so the name keeps
            // its room; without an icon a faint 1× keeps the menu in reach.
            HStack(spacing: 6) {
                if let category = row.category {
                    ItemCategoryIcon(category: category, size: 28)
                }
                if row.quantity > 1 || row.category == nil {
                    Text(verbatim: "\(row.quantity)×")
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(row.quantity > 1 ? Color.white : Color.white.opacity(0.45))
                        .padding(.horizontal, 8)
                        .frame(minWidth: 36, minHeight: 28)
                        .background(row.quantity > 1 ? Color.accent.opacity(0.45) : Color.white.opacity(0.08), in: .capsule)
                }
            }
            .contentShape(.rect)
        }
        .accessibilityLabel(Text("Quantity \(row.quantity)", comment: "Receipt review: how many of an item, for VoiceOver."))
    }

    @ViewBuilder
    private func amountButton(_ row: ReceiptReview.Row) -> some View {
        if !row.isIncluded {
            // The same text the readout shows, struck through.
            let amount = row.amount.isEmpty ? "–" : row.amount.display() + CurrencySymbol.suffix(for: review.currencyCode)
            Text(verbatim: (row.isDeduction ? "−" : "") + amount)
                .font(.body.weight(.semibold))
                .monospacedDigit()
                .strikethrough()
                .foregroundStyle(.white.opacity(0.4))
                .fixedSize()
        } else {
            amountLabel(
            id: row.id,
            expression: row.amount,
            prefix: row.isDeduction ? "−" : "",
            isUnreadable: review.minorUnits(of: row) == nil
        )
        }
    }

    /// What the ticked lines come to: the bill's total, never typed.
    private var totalRow: some View {
        HStack {
            Text("To pay", comment: "Receipt review: label of the total, what the ticked lines come to.")
                .foregroundStyle(.white.opacity(0.7))
            Spacer(minLength: 8)
            Text(verbatim: review.billTotal?.formatted() ?? "–")
                .font(.body.weight(.semibold))
                .monospacedDigit()
                .contentTransition(.numericText())
                .animation(.snappy, value: review.billTotal)
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 52)
    }

    /// The receipt's printed total, only when every line, ticked or not, doesn't come to it:
    /// a line misread or missed shows here, without stopping anything.
    @ViewBuilder
    private var printedTotalRow: some View {
        if let printed = review.printedTotal, let difference = review.difference, difference.minorUnits != 0 {
            Divider().overlay(.white.opacity(0.08)).padding(.leading, 16)
            HStack {
                Text("The receipt says", comment: "Receipt review: label of the total printed on the receipt, shown when the lines don't come to it.")
                    .foregroundStyle(.white.opacity(0.7))
                Spacer(minLength: 8)
                Text(verbatim: printed.formatted())
                    .font(.body.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(Color.nudge)
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 52)
            .transition(.opacity)
        }
    }

    private func amountLabel(id: String, expression: AmountExpression, prefix: String, isUnreadable: Bool) -> some View {
        let isEditing = editing == id
        return Button {
            closePadForKeyboard?.cancel()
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
            if editing == nil, let hint {
                Text(verbatim: hint)
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.8))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)
                    .transition(.opacity)
            }
            Button(action: onUse) {
                Text("Done", comment: "Receipt review: puts the checked lines into the bill.")
            }
            .buttonStyle(.squabblePrimary)
            .disabled(review.problem != nil)
            .padding(.horizontal, 24)
            if let editing {
                CalculatorPad(
                    showsSeparator: CurrencyPrecision.fractionDigits(for: review.currencyCode) > 0,
                    closesWithEquals: true,
                    hasPendingSum: expression(of: editing)?.hasOperator == true
                ) { key in
                    press(key, on: editing)
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .padding(.top, 8)
        .padding(.bottom, 12)
        .frame(maxWidth: 560)
        .animation(.snappy, value: hint)
    }

    private func expression(of id: String) -> AmountExpression? {
        review.row(id)?.amount
    }

    private func press(_ key: AmountExpression.Key, on id: String) {
        // "=" with nothing to work out closes the pad, and shows as a hide-keyboard key.
        if key == .equals, expression(of: id)?.hasOperator != true {
            withAnimation(.snappy) { editing = nil }
        } else {
            review.press(key, on: id)
        }
    }

    /// Nil for unreadable amounts, which the status line already counts.
    private static func text(for problem: ReceiptReview.Problem) -> String? {
        switch problem {
        case .unreadable:
            nil
        case .nothingToSplit:
            String(localized: "Nothing to split yet. Add a line.", comment: "Receipt review: above Done when there are no lines or the total is zero.")
        case .tooLarge:
            String(localized: "That's more than one bill can hold. Split it into two.", comment: "Receipt review: above Done when the receipt is too big for a bill.")
        }
    }
}
