import SwiftUI

/// The create and edit sheets' name field, with the preset chips under it.
struct SquabbleNameField: View {
    let name: String
    let selectedPreset: SquabblePreset?
    let onChange: @MainActor (String) -> Void
    let onChoose: (SquabblePreset) -> Void
    var isFocused: FocusState<Bool>.Binding

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            field
            presets
        }
    }

    private var field: some View {
        HStack(spacing: 12) {
            TextField(
                "Name",
                text: Binding(get: { name }, set: onChange),
                prompt: Text("Name your squabble", comment: "Create squabble: placeholder in the name field.")
                    .foregroundStyle(.white.opacity(0.5))
            )
            .focused(isFocused)
            .submitLabel(.done)
            .onSubmit { isFocused.wrappedValue = false }
            if !name.isEmpty {
                Button {
                    onChange("")
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.white.opacity(0.5))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Clear name", comment: "Create squabble: VoiceOver label for the button that empties the name field."))
            }
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 54)
        .background(.white.opacity(0.08), in: .rect(cornerRadius: SquabbleMetrics.cornerRadius))
    }

    private var presets: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(SquabblePreset.allCases, id: \.self) { preset in
                    let isSelected = selectedPreset == preset
                    Button {
                        withAnimation(.snappy) { onChoose(preset) }
                    } label: {
                        Text(verbatim: "\(preset.emoji) \(preset.name)")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(isSelected ? Color.backdropDeep : .white)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(isSelected ? Color.white : Color.white.opacity(0.08), in: .capsule)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
        }
        .scrollIndicators(.hidden)
        // Chips run to the screen edges while lining up with the field above.
        .contentMargins(.horizontal, 16, for: .scrollContent)
        .padding(.horizontal, -16)
    }
}
