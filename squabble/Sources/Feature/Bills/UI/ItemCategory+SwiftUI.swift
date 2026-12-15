import SwiftUI

extension ItemCategory {
    var systemImage: String {
        switch self {
        case .food: "fork.knife"
        case .drinks: "waterbottle.fill"
        case .alcohol: "wineglass.fill"
        case .coffee: "cup.and.saucer.fill"
        case .sweets: "birthday.cake.fill"
        case .groceries: "basket.fill"
        case .household: "house.fill"
        case .clothing: "tshirt.fill"
        case .transport: "car.fill"
        case .stay: "bed.double.fill"
        case .entertainment: "ticket.fill"
        case .health: "cross.case.fill"
        case .other: "tag.fill"
        }
    }

    /// The avatar palette, so the icons sit with the rest of the app's colour.
    var color: Color {
        switch self {
        case .food: .avatarCoral
        case .drinks: .avatarLagoon
        case .alcohol: .avatarPlum
        case .coffee: .avatarCocoa
        case .sweets: .avatarRose
        case .groceries: .avatarOlive
        case .household: .avatarSlate
        case .clothing: .avatarIndigo
        case .transport: .avatarMustard
        case .stay: .avatarTangerine
        case .entertainment: .accent
        case .health: .avatarCoral
        case .other: .avatarSlate
        }
    }

    var name: String {
        switch self {
        case .food: String(localized: "Food", comment: "Item category, for VoiceOver.")
        case .drinks: String(localized: "Drinks", comment: "Item category, for VoiceOver.")
        case .alcohol: String(localized: "Alcohol", comment: "Item category, for VoiceOver.")
        case .coffee: String(localized: "Coffee and tea", comment: "Item category, for VoiceOver.")
        case .sweets: String(localized: "Sweets", comment: "Item category, for VoiceOver.")
        case .groceries: String(localized: "Groceries", comment: "Item category, for VoiceOver.")
        case .household: String(localized: "Household", comment: "Item category, for VoiceOver.")
        case .clothing: String(localized: "Clothing", comment: "Item category, for VoiceOver.")
        case .transport: String(localized: "Transport", comment: "Item category, for VoiceOver.")
        case .stay: String(localized: "Accommodation", comment: "Item category, for VoiceOver.")
        case .entertainment: String(localized: "Entertainment", comment: "Item category, for VoiceOver.")
        case .health: String(localized: "Health", comment: "Item category, for VoiceOver.")
        case .other: String(localized: "Other", comment: "Item category, for VoiceOver.")
        }
    }
}

/// An item's category as a small coloured disc.
struct ItemCategoryIcon: View {
    let category: ItemCategory
    var size: CGFloat = 30

    var body: some View {
        Image(systemName: category.systemImage)
            .font(.system(size: size * 0.45, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(category.color, in: .circle)
            .accessibilityLabel(Text(verbatim: category.name))
    }
}
