import SwiftUI

/// A member on a squabble's info page: their avatar, name and where they stand ("Owes 12 €",
/// "Settled up" with a check on the avatar). With a balance, tapping opens who they pay or who
/// pays them, from the fewest-payments plan.
struct SquabbleMemberRow: View {
    let member: GroupMember
    let group: SquabbleGroup
    let me: String?
    let plan: SettleUpPlan
    @Binding var isExpanded: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(.snappy) { isExpanded.toggle() }
            } label: {
                header
            }
            .buttonStyle(.plain)
            .disabled(transfers.isEmpty)
            if isExpanded, !transfers.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(transfers, id: \.self) { transfer in
                        transferLine(transfer)
                    }
                }
                .padding(.leading, 74)
                .padding(.trailing, 16)
                .padding(.bottom, 14)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .clipped()
    }

    private var header: some View {
        HStack(spacing: 14) {
            AvatarView(member.avatar, size: 44)
                .overlay(alignment: .bottomTrailing) {
                    if isSettled {
                        Image(systemName: "checkmark")
                            .font(.caption2.weight(.heavy))
                            .foregroundStyle(.white)
                            .frame(width: 20, height: 20)
                            .background(Color.accent, in: .circle)
                            .overlay { Circle().strokeBorder(Color.backdropDeep, lineWidth: 2) }
                            .offset(x: 4, y: 4)
                            .accessibilityHidden(true)
                    }
                }
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(verbatim: BillText.name(of: member.id, in: group, me: me))
                        .font(.body.weight(.semibold))
                        .lineLimit(1)
                    if member.id == group.createdBy {
                        Text("Started it", comment: "Squabble page: tag on the row of whoever created (and runs) the squabble.")
                            .font(.caption.weight(.bold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(.white.opacity(0.14), in: .capsule)
                    }
                }
                if let standing {
                    Text(verbatim: standing)
                        .font(.subheadline)
                        .monospacedDigit()
                        .foregroundStyle(.white.opacity(0.65))
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            if !transfers.isEmpty {
                Image(systemName: "chevron.down")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.5))
                    .rotationEffect(.degrees(isExpanded ? 180 : 0))
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .contentShape(.rect)
    }

    private func transferLine(_ transfer: SettleUpPlan.Transfer) -> some View {
        let isPaying = transfer.from == member.id
        let other = isPaying ? transfer.to : transfer.from
        let amount = Money(minorUnits: transfer.amountMinor, currencyCode: group.currencyCode).formatted()
        let name = BillText.nameInPhrase(of: other, in: group, me: me)
        return HStack(spacing: 10) {
            AvatarView(BillText.avatar(of: other, in: group), size: 24)
            Group {
                if isPaying {
                    Text("Pays \(name) \(amount)", comment: "Squabble info, a member's row opened: they should pay someone; the receiver's name ('you' for the user), then the amount.")
                } else {
                    Text("Gets \(amount) from \(name)", comment: "Squabble info, a member's row opened: someone should pay them; the amount, then the payer's name ('you' for the user).")
                }
            }
            .font(.subheadline)
            .monospacedDigit()
        }
    }

    private var transfers: [SettleUpPlan.Transfer] {
        let (paying, receiving) = plan.transfers(involving: member.id)
        return paying + receiving
    }

    private var balance: Money {
        group.balance(of: member.id)
    }

    private var isSettled: Bool {
        balance.minorUnits == 0 && group.isInvolved(member.id)
    }

    /// The user's own row reads as a reply to "You" ("Owe 12 €"), as in Revolut's.
    private var standing: String? {
        let isMe = member.id == me
        let amount = Money(minorUnits: abs(balance.minorUnits), currencyCode: balance.currencyCode).formatted()
        if balance.minorUnits < 0 {
            return isMe
                ? String(localized: "Owe \(amount)", comment: "Squabble info: under 'You', what the user owes altogether.")
                : String(localized: "squabbleInfo.memberOwes", defaultValue: "Owes \(amount)", comment: "Squabble info: under a member's name, what they owe altogether.")
        }
        if balance.minorUnits > 0 {
            return isMe
                ? String(localized: "Are owed \(amount)", comment: "Squabble info: under 'You', what the user is owed altogether.")
                : String(localized: "Is owed \(amount)", comment: "Squabble info: under a member's name, what they're owed altogether.")
        }
        if group.isInvolved(member.id) {
            return String(localized: "Settled up", comment: "Squabble row: the user's balance in the squabble is exactly zero.")
        }
        return member.handle?.description
    }
}
