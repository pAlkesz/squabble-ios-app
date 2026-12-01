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

## Proposed flow

1. **Settle up** in the composer opens a sheet: "Settle up" with the user's standing.
2. **If the user owes:** the transfers the plan has for them, "Pay Béla 62,50 €", each with
   the person's avatar. **If they're owed:** "Anna pays you 30 €" rows, for recording money
   they received.
3. Tapping a row pushes a page: the other person, the amount (prefilled, editable on the
   bill form's `CalculatorPad` for a partial payment), and for a payment, the receiver's
   payment details from their `members` entry: the IBAN with a copy button, links that open
   the provider. Then **Mark as paid** (or **Mark as received**).
4. The sheet closes; a settlement entry appears in the chat (pending until synced, like a
   bill) and the balances update once the function has run.

## Open questions

1. **When does the button show?** Proposed: when the user's own balance in the current
   chapter isn't zero. "Any debts in the group" would show it to someone already square,
   who has nothing to settle.
2. **Whose debts does it suggest?** Balances are kept as one net number per member, not who
   owes whom, so the greedy plan over the whole squabble is the natural source, and it may
   tell you to pay someone you never shared a bill with. Revolut asks at creation
   ("Smart settle", ref `21`). Proposed: always the simplified plan, no setting.
3. **Can a payment differ from the suggestion?** Partial payments, yes. Proposed: also
   allow paying someone not in your suggestions, from a "Someone else" row, but warn when an
   amount takes either person past zero.
4. **Recording between two other people** (Anna paid Béla, the user is neither): the
   current decision says the payer or receiver records it. Proposed: keep it that way.
5. **Edit, or only delete?** Proposed: delete and record again. A settlement is one amount
   between two people, so an edit adds little and needs its own history.
6. **Payment details:** show only the receiver's first method, or all of them? Can a link
   carry the amount? PayPal.me can; Revolut and Wise links are checked when building.
7. **Does the other person hear about it?** A push needs Firebase Messaging, a product not
   yet approved. Proposed: the chat entry only, for now.
8. **What does settled up look like?** When a settlement brings the user to zero: a small
   celebration (the bird, a stamp like the membership card's), or just the bar's "You're
   settled up".
9. **Wording**, in English and Hungarian: "Marked as paid", "Mark as received", the button
   label ("Settle up" / "Rendezzük").
