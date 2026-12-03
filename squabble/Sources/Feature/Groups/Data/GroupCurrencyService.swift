/// Changing a squabble's currency goes through the `changeGroupCurrency` Cloud Function, which
/// converts every bill again (docs/specs/groups.md, "Currency"). Needs a connection.
nonisolated protocol GroupCurrencyService: Sendable {
    func changeCurrency(of groupID: String, to currencyCode: String) async throws(CurrencyChangeError)
}
