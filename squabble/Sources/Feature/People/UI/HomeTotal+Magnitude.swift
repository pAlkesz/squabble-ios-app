import Foundation

nonisolated extension HomeTotal {
    /// The amount without its sign, as rows that say which way it goes in words show it, with
    /// any currency that couldn't be converted after it: "34 € + 5 $".
    var magnitudeText: String {
        ([headline] + others)
            .filter { $0.minorUnits != 0 || others.isEmpty }
            .map { Money(minorUnits: abs($0.minorUnits), currencyCode: $0.currencyCode).formatted() }
            .joined(separator: " + ")
    }

    func mood(rates: ExchangeRates?) -> BalanceMood {
        BalanceMood(balances: [headline] + others, rates: rates)
    }
}
