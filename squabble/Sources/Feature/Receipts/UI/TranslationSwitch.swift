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
            // The capsule takes the new label's width, animated, while the old label fades out
            // and the new one fades in, each where it sits: the words don't slide.
            label(for: showsTranslation)
                .hidden()
                .overlay {
                    ZStack {
                        label(for: showsTranslation)
                            .id(showsTranslation)
                            // Out quickly, then in: the two labels barely overlap.
                            .transition(.asymmetric(
                                insertion: .opacity.animation(.easeOut(duration: 0.18).delay(0.1)),
                                removal: .opacity.animation(.easeIn(duration: 0.1))
                            ))
                    }
                    .fixedSize()
                }
                .padding(.horizontal, 14)
                .frame(minHeight: 36)
                .background(.white.opacity(0.08), in: .capsule)
                .clipShape(.capsule)
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
    }

    private func label(for showsTranslation: Bool) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "translate")
                .foregroundStyle(.white.opacity(0.7))
            Text(verbatim: description(showsTranslation))
                .foregroundStyle(.white.opacity(0.7))
                .lineLimit(1)
            Text(verbatim: "·")
                .foregroundStyle(.white.opacity(0.4))
            Text(verbatim: action(showsTranslation))
                .fontWeight(.semibold)
                .foregroundStyle(.white)
                .lineLimit(1)
        }
        .font(.subheadline)
    }

    private func description(_ showsTranslation: Bool) -> String {
        guard showsTranslation else {
            return String(localized: "As printed", comment: "Receipt translation pill: the names are shown as printed on the receipt.")
        }
        guard let language else {
            return String(localized: "Translated", comment: "Receipt translation pill: the names are translated; the receipt's language is unknown.")
        }
        return String(localized: "Translated from \(AppLanguage.name(of: language))", comment: "Receipt translation pill: the names are translated; the receipt's language, like Italian.")
    }

    private func action(_ showsTranslation: Bool) -> String {
        showsTranslation
            ? String(localized: "Show original", comment: "Receipt translation pill: switches to the names as printed.")
            : String(localized: "Translate", comment: "Receipt translation pill: switches back to the translated names.")
    }
}
