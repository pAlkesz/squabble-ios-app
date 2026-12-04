import SwiftUI

/// Every bill and payment in a squabble, newest first and grouped by day, pushed from See all
/// under the info page's Transactions card. Pages of 50 load as the end scrolls into view.
struct SquabbleTransactionsView: View {
    let groupID: String

    @Environment(GroupsStore.self) private var groups
    @Environment(AuthSession.self) private var session
    @State private var transactions: SquabbleTransactions
    @State private var opened: SquabbleTransactions.Item?

    init(groupID: String) {
        self.groupID = groupID
        _transactions = State(initialValue: SquabbleTransactions(groupID: groupID, limit: SquabbleTransactions.pageSize))
    }

    var body: some View {
        Group {
            if let group = groups.group(id: groupID) {
                content(group)
            } else if groups.hasLoaded {
                SquabbleUnavailableView()
            }
        }
        .foregroundStyle(.white)
        .navigationTitle(Text("Transactions", comment: "Squabble info: header above the latest bills and payments."))
        .navigationBarTitleDisplayMode(.inline)
        .task(id: transactions.limit) { await transactions.observe() }
    }

    private func content(_ group: SquabbleGroup) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 24) {
                ForEach(days, id: \.day) { section in
                    VStack(alignment: .leading, spacing: 8) {
                        SquabbleSectionHeader(Text(verbatim: ChatTimeline.dayTitle(for: section.day)))
                        VStack(spacing: 0) {
                            ForEach(section.items) { item in
                                Button {
                                    opened = item
                                } label: {
                                    SquabbleTransactionRow(item: item, group: group, me: session.user?.id, showsTimeOnly: true)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.vertical, 6)
                        .background(.white.opacity(0.08), in: .rect(cornerRadius: SquabbleMetrics.cornerRadius))
                    }
                }
                if transactions.hasMore {
                    ProgressView()
                        .tint(.white)
                        .frame(maxWidth: .infinity)
                        // A new view once more have arrived, so it asks again if still in sight.
                        .id(transactions.all.count)
                        .onAppear { transactions.loadMore() }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 32)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
        }
        .scrollEdgeEffectStyle(.soft, for: .top)
        .transactionDetails($opened, in: transactions, group: group, uid: session.user?.id)
    }

    private var days: [(day: Date, items: [SquabbleTransactions.Item])] {
        let calendar = Calendar.current
        var result: [(day: Date, items: [SquabbleTransactions.Item])] = []
        for item in transactions.all {
            let day = calendar.startOfDay(for: item.date)
            if result.last?.day == day {
                result[result.count - 1].items.append(item)
            } else {
                result.append((day, [item]))
            }
        }
        return result
    }
}
