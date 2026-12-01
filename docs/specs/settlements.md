# Settling up

**Status:** Draft (Dec 1, 2026). Depends on [Bills](bills.md) and [Chat](chat.md).

## Summary

A **settlement** records that money changed hands outside the app: "I sent Béla 62,50 €".
It counts against the balances like a bill in reverse, shows in the chat as its own entry,
and is how a squabble gets back to zero. The app never moves money. At most it shows the
other person's payment details or opens their payment link.

## Already decided

From earlier specs, gathered here:

- **Settle up sits at the right of the chat composer** (Nov 2026, [Chat](chat.md#decisions)):
  a small labelled button, shown only when there's something to settle and hidden while
  typing, so Send has the space. Add a bill is on the left for that reason.
- **Either side can record a settlement**, the payer or the receiver, and it counts right
  away, with no confirmation step (Nov 2026, [Bills](bills.md#decisions)). Like bills, any
  member can delete a wrong one.
- **Always in the squabble's current currency** ([Bills](bills.md#exchange-rates)). One
  written offline before a currency change is converted like a bill.
- **Suggestions keep transfers few:** greedy, the largest debtor pays the largest creditor
  ([Bills](bills.md#balances)).
- **Bills stay editable after settling up, with a warning** (Dec 1, 2026,
  [Bills](bills.md#decisions)), built together with settlements.
- **Changing the currency with settlements** closes the chapter, only while everyone is at
  zero ([Groups](groups.md#currency)).
- **Chat entry:** a "Marked as paid" pill, the amount large, "To <name>"; tapping it opens
  a details sheet like a bill's ([Chat](chat.md)). Revolut refs
  `design/local/revolut/20`, `32` (local only).

## Data model

As planned in [Bills](bills.md#data-model-planned):

```
groups/{gid}/settlements/{id}
  from: uid, to: uid, amountMinor, currency, date, createdBy, createdAt,
  updatedBy?, deletedAt?, reactions?: { uid: emoji }
  frozen?, chapter?                       ← written only by the function
```

- `from` paid `to`; they're different members, and the person recording it is one of them.
- `currency` is the squabble's; `amountMinor` is above zero and at most 10^12.
- `date` is the day it's recorded, like a bill's.
- Deleting keeps the document, marked `deletedAt`, like a bill: the chat says who deleted it.
- `updateBalances` also triggers on settlements: a balance is what someone paid − their
  shares + settlements paid − settlements received. The app bumps the group's `updatedAt`
  and `lastActivity` in the same batch, as for bills.
- Rules: the same shape checks as bills, reactions as for bills, and nothing in a closed
  chapter or an archived squabble.
- Settlements involve real people's money, so `deleteUserData` keeps them: they belong to
  the squabble, like bills.

## Decisions (Dec 1, 2026)

- **The button shows only when the user's own balance isn't zero** in the current chapter,
  and never in an archived squabble. Showing it whenever anyone owes would offer it to
  someone already square, who has nothing to settle.
- **Suggestions are always the fewest-transfers plan** over the whole squabble, with no
  setting. Balances are kept as one net number per member, not who owes whom, so this is
  the natural source; it may tell someone to pay a member they never shared a bill with.
  Rejected: Revolut's per-group "Smart settle" switch (ref `21`), which would need pairwise
  debts the app doesn't keep.
- **Any amount, to anyone, with a warning.** The suggested amount can be lowered for a
  partial payment, and a "Someone else" row records a payment to a member outside the
  suggestions. When an amount would take either person past zero, the app says so before
  saving, but allows it.
- **Only the payer or the receiver records a payment.** Nobody changes two other people's
  balances.
- **No editing:** a wrong settlement is deleted (leaving a trace, like a deleted bill) and
  recorded again. It's one amount between two people, so an edit adds little and would need
  a history of its own.
- **All of the receiver's payment details** show on the pay page: each IBAN with a copy
  button, each link opening its provider, with the amount filled in where the provider's
  link supports it (PayPal.me does; Revolut and Wise are checked when building).
- **Reaching zero gets a small celebration:** a one-off moment, like a "SETTLED" stamp with
  a heavy haptic, after which the bar says "You're settled up". Reduce Motion skips the
  motion.
- **The other person learns of it from the chat entry only**, for now. A push needs Firebase
  Messaging, not yet approved; it'll come for messages, bills and payments together.
- **Wording:** the button is "Settle up" / "Rendezzük". Entries read like Revolut's: a
  "Marked as paid" / "Kifizetve" pill, the amount large, then "You paid Béla" or
  "Anna paid Béla". Money records stay plain; the jokes live in empty states and prompts.

## Flow

1. **Settle up** in the composer opens a sheet: "Settle up" with the user's standing.
2. **If the user owes:** the transfers the plan has for them, "Pay Béla 62,50 €", each with
   the person's avatar. **If they're owed:** "Anna pays you 30 €" rows, for recording money
   they received. Below them, **Someone else**, to pick any member.
3. Tapping a row pushes a page: the other person, the amount (prefilled, editable on the
   bill form's `CalculatorPad`), and for a payment, the receiver's payment details from
   their `members` entry. Then **Mark as paid** (or **Mark as received**).
4. The sheet closes; a settlement entry appears in the chat (pending until synced, like a
   bill) and the balances update once the function has run. If the user's balance is now
   zero, the celebration plays.

## Open questions

None at the product level. Whether Revolut and Wise links can carry an amount is checked
when building.
