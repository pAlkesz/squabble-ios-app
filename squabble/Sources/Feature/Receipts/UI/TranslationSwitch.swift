import SwiftUI

/// The pill at the top of a translated receipt's names: says what they are and flips between
/// the translation and the receipt's own words (docs/specs/receipt-scanning.md, "Translating").
struct TranslationSwitch: View {
    /// The receipt's language, when known.
    let language: String?
    @Binding var showsTranslation: Bool

    var body: some View {
        Button {
            withAnimation(.snappy) { showsTranslation.toggle() }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "translate")
                    .foregroundStyle(.white.opacity(0.7))
                Text(verbatim: description)
                    .foregroundStyle(.white.opacity(0.7))
                    .lineLimit(1)
                Text(verbatim: "·")
                    .foregroundStyle(.white.opacity(0.4))
                Text(verbatim: action)
                    .fontWeight(.semibold)
                    .foregroundStyle(.white)
                    .lineLimit(1)
            }
            .font(.subheadline)
            .padding(.horizontal, 14)
            .frame(minHeight: 36)
            .background(.white.opacity(0.08), in: .capsule)
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .contentTransition(.opacity)
    }

    private var description: String {
        guard showsTranslation else {
            return String(localized: "As printed", comment: "Receipt translation pill: the names are shown as printed on the receipt.")
        }
        guard let language else {
            return String(localized: "Translated", comment: "Receipt translation pill: the names are translated; the receipt's language is unknown.")
        }
        return String(localized: "Translated from \(AppLanguage.name(of: language))", comment: "Receipt translation pill: the names are translated; the receipt's language, like Italian.")
    }

    private var action: String {
        showsTranslation
            ? String(localized: "Show original", comment: "Receipt translation pill: switches to the names as printed.")
            : String(localized: "Translate", comment: "Receipt translation pill: switches back to the translated names.")
    }
}
