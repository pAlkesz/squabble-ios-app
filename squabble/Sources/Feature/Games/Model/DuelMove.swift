import Foundation

/// A hand in rock-paper-scissors. Raw values are stored: never rename one.
nonisolated enum DuelMove: String, CaseIterable, Sendable {
    case rock
    case paper
    case scissors

    var emoji: String {
        switch self {
        case .rock: "✊"
        case .paper: "✋"
        case .scissors: "✌️"
        }
    }

    var name: String {
        switch self {
        case .rock: String(localized: "Rock", comment: "Objection! duel: the rock hand in rock-paper-scissors.")
        case .paper: String(localized: "Paper", comment: "Objection! duel: the paper hand in rock-paper-scissors.")
        case .scissors: String(localized: "Scissors", comment: "Objection! duel: the scissors hand in rock-paper-scissors.")
        }
    }
}
