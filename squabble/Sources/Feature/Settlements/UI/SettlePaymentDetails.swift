import SwiftUI

/// The receiver's payment details on the settle-up sheet, as a row of chips: a bank account
/// copies its number, a link opens with the amount where the provider takes one.
struct SettlePaymentDetails: View {
    /// `nil` while they load.
    let methods: [PaymentMethod]?
    /// Filled into links whose provider takes one; without it they open plain.
    let amount: Money?
    var title = Text("Send it to", comment: "Settle up: heading over the receiver's payment details.")

    @Environment(\.openURL) private var openURL
    @State private var copiedID: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SquabbleSectionHeader(title)
            if let methods, !methods.isEmpty {
                chips(methods)
            } else if methods == nil {
                // A chip's height, so the sheet doesn't change size when they arrive.
                ProgressView()
                    .tint(.white)
                    .frame(height: 44)
                    .padding(.horizontal, 16)
            } else {
                Text("No payment details. Ask them, or pay in cash and hope for a receipt.", comment: "Settle up: the receiver has no payment details.")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.6))
                    .padding(.horizontal, 16)
            }
        }
        .sensoryFeedback(.success, trigger: copiedID) { _, new in new != nil }
    }

    private func chips(_ methods: [PaymentMethod]) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(methods) { method in
                    Button {
                        use(method)
                    } label: {
                        chip(for: method)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(verbatim: "\(chipTitle(for: method)), \(method.displayValue)"))
                    .accessibilityHint(hint(for: method))
                }
            }
            .padding(.horizontal, 16)
        }
        .scrollIndicators(.hidden)
        // Edge to edge, so a chip that doesn't fit runs off the sheet rather than the padding.
        .padding(.horizontal, -16)
    }

    private func chip(for method: PaymentMethod) -> some View {
        HStack(spacing: 8) {
            Image(systemName: symbol(for: method))
                .font(.subheadline)
            Text(verbatim: chipTitle(for: method))
                .font(.subheadline.weight(.semibold))
            Image(systemName: icon(for: method))
                .font(.caption.weight(.bold))
                .foregroundStyle(.white.opacity(0.7))
                .contentTransition(.symbolEffect(.replace))
        }
        .lineLimit(1)
        .padding(.horizontal, 14)
        .frame(height: 44)
        .background(.white.opacity(0.1), in: .capsule)
        .contentShape(.capsule)
    }

    private func symbol(for method: PaymentMethod) -> String {
        switch method.kind {
        case .bankAccount: "building.columns"
        case .link: "link"
        }
    }

    /// The provider, or the account's last four characters: "PayPal", "··3000".
    private func chipTitle(for method: PaymentMethod) -> String {
        switch method.kind {
        case .bankAccount(let iban, _):
            "··" + String(iban.preferredFormat().filter { $0.isLetter || $0.isNumber }.suffix(4))
        case .link(let link):
            link.provider.name
        }
    }

    private func icon(for method: PaymentMethod) -> String {
        switch method.kind {
        case .bankAccount: copiedID == method.id ? "checkmark" : "doc.on.doc"
        case .link: "arrow.up.forward"
        }
    }

    private func hint(for method: PaymentMethod) -> Text {
        switch method.kind {
        case .bankAccount: Text("Copies the account number", comment: "Settle up: VoiceOver hint on a bank account.")
        case .link: Text("Opens the payment link", comment: "Settle up: VoiceOver hint on a payment link.")
        }
    }

    private func use(_ method: PaymentMethod) {
        switch method.kind {
        case .bankAccount(let iban, _):
            UIPasteboard.general.string = iban.preferredFormat()
            copiedID = method.id
            Task {
                try? await Task.sleep(for: .seconds(1.5))
                if copiedID == method.id { copiedID = nil }
            }
        case .link(let link):
            if let url = link.url(paying: amount) { openURL(url) }
        }
    }
}
