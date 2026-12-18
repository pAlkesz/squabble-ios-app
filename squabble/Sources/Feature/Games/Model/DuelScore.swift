import Foundation

/// How a player did: right answers, and the time taken over all three.
nonisolated struct DuelScore: Equatable, Sendable {
    let correct: Int
    let milliseconds: Int

    /// "12.4 s".
    var formattedTime: String {
        Duration.milliseconds(milliseconds).formatted(.units(allowed: [.seconds], width: .narrow, fractionalPart: .show(length: 1)))
    }
}
