import FactoryKit
import Foundation
import Observation

/// A squabble's bills and payments, newest first, kept live while the info page or its full
/// list is open. Two listeners of their own rather than the chat's, which may not be up
/// (docs/specs/groups.md, "Info page"). The full list asks for more by raising `limit`, which
/// restarts the listeners (the view keys its task on it).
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
    /// Deleted ones come back too and are dropped here, so the info page asks for a few more
    /// than it shows: enough to know there are more than three.
    static let previewLimit = 10
    static let pageSize = 50

    private(set) var limit: Int
    private(set) var bills: [Bill] = []
    private(set) var settlements: [Settlement] = []
    private var isBillsPageFull = false
    private var isSettlementsPageFull = false

    @ObservationIgnored @Injected(\.billRepository) private var billRepository
    @ObservationIgnored @Injected(\.settlementRepository) private var settlementRepository
    @ObservationIgnored @Injected(\.reminderRepository) private var reminderRepository
    let groupID: String

    init(groupID: String, limit: Int = previewLimit) {
        self.groupID = groupID
        self.limit = limit
    }

    var latest: [Item] {
        Array(all.prefix(Self.shownCount))
    }

    var hasMoreThanShown: Bool {
        all.count > Self.shownCount
    }

    /// Everything loaded, newest first. Bills and payments are fetched separately, so a full page
    /// of one ends where the other may still have older ones: only what's newer than both cut-offs
    /// is in order, and the rest waits for the next page.
    var all: [Item] {
        let items = bills.filter { !$0.isDeleted }.map(Item.bill) + settlements.filter { !$0.isDeleted }.map(Item.settlement)
        let cutoffs = [
            isBillsPageFull ? bills.compactMap(\.createdAt).min() : nil,
            isSettlementsPageFull ? settlements.compactMap(\.createdAt).min() : nil,
        ].compactMap { $0 }
        let cutoff = cutoffs.max() ?? .distantPast
        return items.filter { $0.date >= cutoff }.sorted { $0.date > $1.date }
    }

    var hasMore: Bool {
        isBillsPageFull || isSettlementsPageFull
    }

    func loadMore() {
        guard hasMore else { return }
        limit += Self.pageSize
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

    /// Records that `from` paid `to`, today, as Settle up in the chat does.
    func recordSettlement(from: String, to: String, amount: Money, by uid: String) {
        let settlement = Settlement(id: settlementRepository.newSettlementID(in: groupID), from: from, to: to, amount: amount, recordedBy: uid)
        perform("Recording a payment failed") { try settlementRepository.add(settlement, in: groupID) }
    }

    /// Nudges `debtor` about `amount` in the chat, a little pettier than the user's last nudge
    /// to them. The level comes from the latest reminders; without them (offline, say) it
    /// starts polite.
    func remind(_ debtor: String, of amount: Money, by uid: String) async {
        let recent = (try? await reminderRepository.reminders(in: groupID, before: .distantFuture, limit: 20).items) ?? []
        let reminder = Reminder(
            id: reminderRepository.newReminderID(in: groupID),
            to: debtor,
            amountMinor: amount.minorUnits,
            currencyCode: amount.currencyCode,
            level: Reminder.nextLevel(from: uid, to: debtor, reminders: recent, settlements: settlements),
            createdBy: uid,
            createdAt: .now
        )
        perform("Sending a reminder failed") { try reminderRepository.add(reminder, in: groupID) }
    }

    private func observeBills() async {
        do {
            for try await page in billRepository.latestBills(in: groupID, limit: limit) {
                bills = page.items
                isBillsPageFull = page.isFull
            }
        } catch {
            guard !Task.isCancelled else { return }
            AppLog.error(error, "Info page bills listener failed")
        }
    }

    private func observeSettlements() async {
        do {
            for try await page in settlementRepository.latestSettlements(in: groupID, limit: limit) {
                settlements = page.items
                isSettlementsPageFull = page.isFull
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
