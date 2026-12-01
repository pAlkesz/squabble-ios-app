import SwiftUI

/// Every reaction on a message or bill in one pill, as in Messenger: the most common few, then how many
/// in all. It sits on the bubble's bottom-right corner, overlapping only its bottom padding.
struct ChatReactionPill: View {
    let reactions: [String: String]
    /// Tapping shows who reacted; nil where the pill is only shown, as in the menu.
    var onTap: (() -> Void)?

    /// How far the pill is pushed below the bubble: clear of the text and the time.
    static let overhang: CGFloat = 18

    private static let emojiCount = 3

    /// Room to leave below a bubble for its pill: exactly its overhang, so the pill sits as far
    /// from the next bubble as two bubbles sit from each other.
    static func space(for reactions: [String: String]) -> CGFloat {
        reactions.isEmpty ? 0 : overhang
    }

    static func space(for message: ChatMessage) -> CGFloat {
        space(for: message.reactions)
    }

    var body: some View {
        let counts = ChatMessage.reactionCounts(of: reactions)
        let total = reactions.count
        Button {
            onTap?()
        } label: {
            HStack(spacing: 2) {
                ForEach(counts.prefix(Self.emojiCount), id: \.emoji) { reaction in
                    Text(verbatim: reaction.emoji)
                }
                if total > 1 {
                    Text(total, format: .number)
                        .foregroundStyle(.white.opacity(0.8))
                        .padding(.leading, 2)
                }
            }
            .font(.footnote)
            .padding(.horizontal, 7)
            .padding(.vertical, 4)
            // Opaque and dark, so it reads over the bubble it overlaps.
            .background(Color.reactionChip, in: .capsule)
            .overlay {
                Capsule().strokeBorder(.white.opacity(0.12), lineWidth: 1)
            }
        }
        .buttonStyle(.plain)
        // Not disabled where there's nothing to do: a disabled button greys out.
        .allowsHitTesting(onTap != nil)
        .accessibilityLabel(Text("Reactions", comment: "Chat: VoiceOver label for the pill of reactions under a message, and the title of the sheet listing them."))
        .accessibilityValue(Text(verbatim: counts.map { "\($0.emoji) \($0.count)" }.joined(separator: ", ")))
    }
}

extension View {
    /// Hangs the message's reaction pill off this bubble's bottom-right corner. With
    /// `reservesSpace`, it also makes room for it below; without, the caller does, so things
    /// aligned to the bubble's bottom (the author's avatar) stay level with the bubble.
    func reactionPill(for message: ChatMessage, reservesSpace: Bool = true, onTap: (() -> Void)? = nil) -> some View {
        reactionPill(reactions: message.reactions, reservesSpace: reservesSpace, onTap: onTap)
    }

    func reactionPill(reactions: [String: String], reservesSpace: Bool = true, onTap: (() -> Void)? = nil) -> some View {
        overlay(alignment: .bottomTrailing) {
            if !reactions.isEmpty {
                ChatReactionPill(reactions: reactions, onTap: onTap)
                    .offset(x: -10, y: ChatReactionPill.overhang)
                    .transition(.scale(scale: 0.4).combined(with: .opacity))
            }
        }
        .padding(.bottom, reservesSpace ? ChatReactionPill.space(for: reactions) : 0)
    }
}
