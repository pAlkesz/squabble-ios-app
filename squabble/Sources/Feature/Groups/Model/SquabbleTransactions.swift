import FactoryKit
import Foundation
import Observation

/// The info page's latest bills and payments, newest first, kept live while it's open. Two
/// small listeners rather than the chat's, which may not be up (docs/specs/groups.md, "Info page").
@Observable
final class SquabbleTransactions {
    enum Item: Identifiable, Equatable {
        case bill(Bill)
        case settlement(Settlement)

        var id: String {
            switch self {
            case .bill(let bill): bill.id
            case .settlement(let settlement): settlement.id
            }
        }

        var date: Date {
            switch self {
            case .bill(let bill): bill.createdAt ?? .now
            case .settlement(let settlement): settlement.createdAt ?? .now
            }
        }
    }

    static let shownCount = 3
    /// Deleted ones come back too and are dropped here, so ask for a few more than are shown.
    private static let fetchCount = 10

    private(set) var bills: [Bill] = []
    private(set) var settlements: [Settlement] = []

    @ObservationIgnored @Injected(\.billRepository) private var billRepository
    @ObservationIgnored @Injected(\.settlementRepository) private var settlementRepository
    let groupID: String

    init(groupID: String) {
        self.groupID = groupID
    }

    var latest: [Item] {
        let items = bills.filter { !$0.isDeleted }.map(Item.bill) + settlements.filter { !$0.isDeleted }.map(Item.settlement)
        return Array(items.sorted { $0.date > $1.date }.prefix(Self.shownCount))
    }

    func bill(id: String) -> Bill? {
        bills.first { $0.id == id }
    }

    func settlement(id: String) -> Settlement? {
        settlements.first { $0.id == id }
    }

    func observe() async {
        async let bills: Void = observeBills()
        async let settlements: Void = observeSettlements()
        _ = await (bills, settlements)
    }

    func save(_ bill: Bill) {
        perform("Editing a bill failed") { try billRepository.update(bill, in: groupID) }
    }

    func delete(_ bill: Bill, by uid: String) {
        perform("Deleting a bill failed") { try billRepository.delete(bill, by: uid, in: groupID) }
    }

    func delete(_ settlement: Settlement, by uid: String) {
        perform("Deleting a payment failed") { try settlementRepository.delete(settlement, by: uid, in: groupID) }
    }

    private func observeBills() async {
        do {
            for try await page in billRepository.latestBills(in: groupID, limit: Self.fetchCount) {
                bills = page.items
            }
        } catch {
            guard !Task.isCancelled else { return }
            AppLog.error(error, "Info page bills listener failed")
        }
    }

    private func observeSettlements() async {
        do {
            for try await page in settlementRepository.latestSettlements(in: groupID, limit: Self.fetchCount) {
                settlements = page.items
            }
        } catch {
            guard !Task.isCancelled else { return }
            AppLog.error(error, "Info page payments listener failed")
        }
    }

    private func perform(_ context: String, _ write: () throws -> Void) {
        do {
            try write()
        } catch {
            AppLog.error(error, context)
        }
    }
}
