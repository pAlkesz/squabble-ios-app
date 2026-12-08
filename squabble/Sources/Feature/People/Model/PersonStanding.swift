import Foundation

/// Where the user stands with one person across every open squabble they share
/// (docs/specs/people.md, "Where the per-person amounts come from"): what each squabble's
/// settle-up plan has them pay each other, added up in the home currency like home's total. It's
/// the plans' routing of the money, not a debt between the two: Anna can owe Bob for a dinner
/// the user paid. Archived squabbles don't count.
nonisolated struct PersonStanding: Equatable, Sendable {
    enum Direction: Equatable, Sendable {
        case owesYou
        case youOwe
        case square
    }

    /// One shared squabble: positive when the person pays the user in its plan.
    struct Share: Identifiable, Equatable, Sendable {
        let groupID: String
        let amount: Money

        var id: String { groupID }
    }

    /// Every open squabble they're both in, square ones included, in the order given.
    let shares: [Share]
    let total: HomeTotal

    var direction: Direction {
        let sign = total.headline.minorUnits != 0
            ? total.headline.minorUnits
            : total.others.first?.minorUnits ?? 0
        return sign > 0 ? .owesYou : sign < 0 ? .youOwe : .square
    }

    /// Everyone the user shares an open squabble with, by uid. One settle-up plan per squabble.
    static func standings(
        groups: [SquabbleGroup],
        uid: String,
        homeCurrencyCode: String,
        rates: ExchangeRates?
    ) -> [String: PersonStanding] {
        var shares: [String: [Share]] = [:]
        for group in groups where !group.isArchived && group.isMember(uid) {
            let plan = SettleUpPlan(balances: group.balances ?? [:])
            var amounts: [String: Int64] = [:]
            for member in group.memberIds where member != uid {
                amounts[member] = 0
            }
            for transfer in plan.transfers {
                if transfer.to == uid, transfer.from != uid {
                    amounts[transfer.from, default: 0] += transfer.amountMinor
                } else if transfer.from == uid, transfer.to != uid {
                    amounts[transfer.to, default: 0] -= transfer.amountMinor
                }
            }
            for (person, minor) in amounts {
                shares[person, default: []].append(Share(groupID: group.id, amount: Money(minorUnits: minor, currencyCode: group.currencyCode)))
            }
        }
        return shares.mapValues { shares in
            PersonStanding(
                shares: shares,
                total: HomeTotal(amounts: shares.map(\.amount), homeCurrencyCode: homeCurrencyCode, rates: rates)
            )
        }
    }
}
