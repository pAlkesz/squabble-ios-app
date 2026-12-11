import FactoryKit
import Foundation

/// What went on between the user and one person (docs/specs/people.md, "History"): payments
/// either way and reminders either way, across the squabbles they share, read once when their
/// page opens rather than listened to. One fetch of each squabble's latest payments and
/// reminders; older ones than that don't make the page. It also records payments and sends
/// nudges for the page, the settle-up sheet and the People list's swipes, so each nudge's level
/// counts what went before.
@MainActor
@Observable
final class PersonHistory {
    struct Payment: Identifiable, Equatable {
        let groupID: String
        let settlement: Settlement

        var id: String { "\(groupID)/\(settlement.id)" }
    }

    /// A reminder between the two, either way.
    struct Nudge: Identifiable, Equatable {
        let groupID: String
        let reminder: Reminder

        var id: String { "\(groupID)/\(reminder.id)" }
    }

    /// One line of the page's History.
    enum Entry: Identifiable, Equatable {
        case payment(Payment)
        case nudge(Nudge)

        var id: String {
            switch self {
            case .payment(let payment): "payment/\(payment.id)"
            case .nudge(let nudge): "nudge/\(nudge.id)"
            }
        }

        var groupID: String {
            switch self {
            case .payment(let payment): payment.groupID
            case .nudge(let nudge): nudge.groupID
            }
        }

        /// Not yet stamped by the server means just now.
        var date: Date {
            switch self {
            case .payment(let payment): payment.settlement.createdAt ?? .now
            case .nudge(let nudge): nudge.reminder.createdAt ?? .now
            }
        }
    }

    /// Newest first.
    private(set) var payments: [Payment] = []
    /// Reminders either way, newest first.
    private(set) var nudges: [Nudge] = []
    /// What each squabble holds between the two, for the status label and the next nudge's level.
    private(set) var records: [String: PaymentHabit.Record] = [:]
    private(set) var hasLoaded = false

    static let perSquabble = 100

    @ObservationIgnored @Injected(\.settlementRepository) private var settlementRepository
    @ObservationIgnored @Injected(\.reminderRepository) private var reminderRepository
    @ObservationIgnored private var loading: Task<Void, Never>?

    /// For a caller that acts before it can wait, like a sheet opened from a swipe: `loaded()`
    /// waits for it.
    func startLoading(groupIDs: [String], uid: String, personID: String) {
        guard loading == nil, !hasLoaded else { return }
        loading = Task { await load(groupIDs: groupIDs, uid: uid, personID: personID) }
    }

    func loaded() async {
        await loading?.value
    }

    func record(from: String, to: String, amount: Money, in groupID: String, by uid: String, with personID: String) {
        let settlement = Settlement(id: settlementRepository.newSettlementID(in: groupID), from: from, to: to, amount: amount, recordedBy: uid)
        do {
            try settlementRepository.add(settlement, in: groupID)
            add(settlement, in: groupID, uid: uid, personID: personID)
        } catch {
            AppLog.error(error, "Recording a settlement failed")
        }
    }

    /// As a squabble's own Remind: a little pettier than the user's last nudge to them there.
    func remind(_ personID: String, of amount: Money, in groupID: String, by uid: String) {
        let reminder = Reminder(
            id: reminderRepository.newReminderID(in: groupID),
            to: personID,
            amountMinor: amount.minorUnits,
            currencyCode: amount.currencyCode,
            level: nextLevel(from: uid, to: personID, in: groupID),
            createdBy: uid,
            createdAt: .now
        )
        do {
            try reminderRepository.add(reminder, in: groupID)
            add(reminder, in: groupID)
        } catch {
            AppLog.error(error, "Sending a reminder failed")
        }
    }

    func load(groupIDs: [String], uid: String, personID: String) async {
        // What this device already has shows straight away, as the chat does; the server's
        // answer replaces it. An empty cache shows nothing, rather than "nothing yet" for a moment.
        let cached = await records(in: groupIDs, cached: true)
        guard !Task.isCancelled else { return }
        if !hasLoaded, cached.values.contains(where: { !$0.settlements.isEmpty || !$0.reminders.isEmpty }) {
            apply(cached, uid: uid, personID: personID)
        }
        let fresh = await records(in: groupIDs, cached: false)
        guard !Task.isCancelled else { return }
        apply(fresh.merging(cached) { fresh, _ in fresh }, uid: uid, personID: personID)
    }

    /// Every squabble at once: each server read is a round trip, and one after another the
    /// status label took one per shared squabble to show.
    private func records(in groupIDs: [String], cached: Bool) async -> [String: PaymentHabit.Record] {
        let loads = groupIDs.map { groupID in (groupID, Task { await record(in: groupID, cached: cached) }) }
        var records: [String: PaymentHabit.Record] = [:]
        for (groupID, load) in loads {
            records[groupID] = await load.value
        }
        return records
    }

    private func apply(_ records: [String: PaymentHabit.Record], uid: String, personID: String) {
        self.records = records
        payments = records
            .flatMap { groupID, record in
                record.settlements
                    .filter { !$0.isDeleted && $0.involves(uid) && $0.involves(personID) }
                    .map { Payment(groupID: groupID, settlement: $0) }
            }
            .sorted { ($0.settlement.createdAt ?? .now) > ($1.settlement.createdAt ?? .now) }
        nudges = records
            .flatMap { groupID, record in
                record.reminders
                    .filter { ($0.createdBy == uid && $0.to == personID) || ($0.createdBy == personID && $0.to == uid) }
                    .map { Nudge(groupID: groupID, reminder: $0) }
            }
            .sorted { ($0.reminder.createdAt ?? .now) > ($1.reminder.createdAt ?? .now) }
        hasLoaded = true
    }

    private func record(in groupID: String, cached: Bool) async -> PaymentHabit.Record? {
        do {
            if cached {
                async let settlements = settlementRepository.cachedSettlements(in: groupID, limit: Self.perSquabble)
                async let reminders = reminderRepository.cachedReminders(in: groupID, limit: Self.perSquabble)
                return try await PaymentHabit.Record(settlements: settlements.items, reminders: reminders.items)
            }
            async let settlements = settlementRepository.settlements(in: groupID, before: .distantFuture, limit: Self.perSquabble)
            async let reminders = reminderRepository.reminders(in: groupID, before: .distantFuture, limit: Self.perSquabble)
            return try await PaymentHabit.Record(settlements: settlements.items, reminders: reminders.items)
        } catch {
            if !cached, !Task.isCancelled {
                AppLog.error(error, "Loading a person's history failed")
            }
            return nil
        }
    }

    /// Adds what the user just recorded or sent here, so the page and the next nudge's level
    /// count it without reading again.
    func add(_ settlement: Settlement, in groupID: String, uid: String, personID: String) {
        records[groupID, default: PaymentHabit.Record(settlements: [], reminders: [])].settlements.append(settlement)
        if settlement.involves(uid), settlement.involves(personID) {
            payments.insert(Payment(groupID: groupID, settlement: settlement), at: 0)
        }
    }

    func add(_ reminder: Reminder, in groupID: String) {
        records[groupID, default: PaymentHabit.Record(settlements: [], reminders: [])].reminders.append(reminder)
        nudges.insert(Nudge(groupID: groupID, reminder: reminder), at: 0)
    }

    /// Payments and nudges together, newest first.
    func timeline(limit: Int) -> [Entry] {
        let entries = payments.prefix(limit).map(Entry.payment) + nudges.prefix(limit).map(Entry.nudge)
        return Array(entries.sorted { $0.date > $1.date }.prefix(limit))
    }

    func habit(uid: String, personID: String, owed: [String: Int64]) -> PaymentHabit? {
        guard hasLoaded else { return nil }
        let withOwed = records.map { groupID, record in
            var record = record
            record.owedMinor = owed[groupID] ?? 0
            return record
        }
        return PaymentHabit(records: withOwed, uid: uid, personID: personID)
    }

    func nextLevel(from uid: String, to personID: String, in groupID: String) -> Int {
        let record = records[groupID]
        return Reminder.nextLevel(from: uid, to: personID, reminders: record?.reminders ?? [], settlements: record?.settlements ?? [])
    }
}
