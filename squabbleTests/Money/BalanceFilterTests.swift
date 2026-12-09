import Testing
@testable import squabble

struct BalanceFilterTests {
    @Test func eachFilterKeepsItsSide() {
        #expect(BalanceFilter.unsettled.matches(5) && BalanceFilter.unsettled.matches(-5))
        #expect(!BalanceFilter.unsettled.matches(0))
        #expect(BalanceFilter.youOwe.matches(-1) && !BalanceFilter.youOwe.matches(1))
        #expect(BalanceFilter.owedToYou.matches(1) && !BalanceFilter.owedToYou.matches(-1))
    }

    @Test func aFilterWithNothingLeftFallsBackToAll() {
        #expect(BalanceFilter.effective(.youOwe, balances: [3, 0]) == nil)
        #expect(BalanceFilter.effective(.owedToYou, balances: [3, 0]) == .owedToYou)
        #expect(BalanceFilter.effective(nil, balances: [3]) == nil)
    }
}
