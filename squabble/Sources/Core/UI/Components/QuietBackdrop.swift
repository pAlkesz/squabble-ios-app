import SwiftUI

/// For pages about money that have no balance of their own (the squabbles list): a plain
/// slate blue fade, a hue no balance mood uses, so the mood-tinted rows on it stand out. A
/// bright fade always stands for a balance. Archived squabbles get a dimmer, greyer slate, the
/// same family turned down, rather than another hue: green would clash with the owed rows.
/// Invitations get a muted purple: not squabbles yet, and no balance hue either. People get a
/// brighter violet that is only bright at the very top and deep by the list, so the rows' mood
/// colours sit on dark.
struct QuietBackdrop: View {
    enum Tone {
        case squabbles
        case archived
        case invitations
        case people
    }

    var tone = Tone.squabbles

    var body: some View {
        Group {
            if tone == .people {
                LinearGradient(
                    stops: [
                        .init(color: .peopleTop, location: 0),
                        .init(color: .peopleDeep, location: 0.45),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            } else {
                LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom)
            }
        }
        .ignoresSafeArea()
    }

    private var colors: [Color] {
        switch tone {
        case .squabbles: [.quietTop, .quietDeep]
        case .archived: [.archivedTop, .archivedDeep]
        case .invitations: [.invitationsTop, .invitationsDeep]
        case .people: [.peopleTop, .peopleDeep]
        }
    }
}

#Preview {
    QuietBackdrop()
}

#Preview("Archived") {
    QuietBackdrop(tone: .archived)
}

#Preview("Invitations") {
    QuietBackdrop(tone: .invitations)
}

#Preview("People") {
    QuietBackdrop(tone: .people)
}
