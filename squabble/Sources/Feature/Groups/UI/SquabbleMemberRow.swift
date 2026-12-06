import SwiftUI

/// A member on a squabble's info page: their avatar, name and where they stand ("Owes 12 €",
/// "Settled up" with a check on the avatar). With a balance, tapping opens who they pay or who
/// pays them, from the fewest-payments plan, as indented rows like Revolut's. A payment the
/// user is owed gets a Remind button; one the user owes, Settle up.
struct SquabbleMemberRow: View {
    let member: GroupMember
    let group: SquabbleGroup
    let me: String?
    let plan: SettleUpPlan
    @Binding var isExpanded: Bool
    /// Sends the debtor a nudge about the amount.
    let onRemind: (_ debtor: String, _ amount: Money) -> Void
    /// Opens Settle up with the payment to the creditor picked.
    let onSettleUp: (_ creditor: String) -> Void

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
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(transfers, id: \.self) { transfer in
                        transferRow(transfer)
                    }
                }
                .padding(.bottom, 4)
                .transition(.reveal)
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
                        .font(.callout.weight(.semibold))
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
                        .font(.footnote)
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

    /// One payment in the plan, from the other person's side: "Owes 12 €" for whoever pays
    /// this member, "Is owed 12 €" for whoever they pay.
    private func transferRow(_ transfer: SettleUpPlan.Transfer) -> some View {
        let otherPays = transfer.to == member.id
        let other = otherPays ? transfer.from : transfer.to
        let amount = Money(minorUnits: transfer.amountMinor, currencyCode: group.currencyCode)
        let canAct = me != nil && !group.isArchived
        return HStack(spacing: 10) {
            Image(systemName: otherPays ? "arrow.turn.left.up" : "arrow.turn.down.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.white.opacity(0.45))
                .frame(width: 20)
                .accessibilityHidden(true)
            AvatarView(BillText.avatar(of: other, in: group), size: 30)
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: BillText.name(of: other, in: group, me: me))
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                Text(verbatim: Self.standing(of: other, paying: otherPays, amount: amount.formatted(), me: me))
                    .font(.footnote)
                    .monospacedDigit()
                    .foregroundStyle(.white.opacity(0.65))
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            if canAct, transfer.to == me {
                actionButton(Text("Remind", comment: "Settle up: button that sends the person who owes a cheeky reminder in the chat.")) {
                    onRemind(transfer.from, amount)
                }
                .accessibilityHint(Text("Sends them a nudge in the chat", comment: "Settle up: VoiceOver hint on Remind."))
            } else if canAct, transfer.from == me {
                actionButton(Text("Settle up", comment: "Settle up: the composer's button and the title of its sheet.")) {
                    onSettleUp(transfer.to)
                }
            }
        }
        .padding(.leading, 40)
        .padding(.trailing, 16)
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
    }

    private func actionButton(_ title: Text, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            title
                .font(.footnote.weight(.semibold))
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(.white.opacity(0.14), in: .capsule)
        }
        .buttonStyle(.plain)
    }

    private static func standing(of uid: String, paying: Bool, amount: String, me: String?) -> String {
        let isMe = uid == me
        if paying {
            return isMe
                ? String(localized: "Owe \(amount)", comment: "Squabble info: under 'You', what the user owes altogether.")
                : String(localized: "squabbleInfo.memberOwes", defaultValue: "Owes \(amount)", comment: "Squabble info: under a member's name, what they owe altogether.")
        }
        return isMe
            ? String(localized: "Are owed \(amount)", comment: "Squabble info: under 'You', what the user is owed altogether.")
            : String(localized: "Is owed \(amount)", comment: "Squabble info: under a member's name, what they're owed altogether.")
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
        let amount = Money(minorUnits: abs(balance.minorUnits), currencyCode: balance.currencyCode).formatted()
        if balance.minorUnits != 0 {
            return Self.standing(of: member.id, paying: balance.minorUnits < 0, amount: amount, me: me)
        }
        if group.isInvolved(member.id) {
            return String(localized: "Settled up", comment: "Squabble row: the user's balance in the squabble is exactly zero.")
        }
        return member.handle?.description
    }
}
