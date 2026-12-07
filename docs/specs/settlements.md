# Settling up

**Status:** Built (Dec 2, 2026). Depends on [Bills](bills.md) and [Chat](chat.md). Not yet:
converting a settlement left behind by a currency change (that comes with changing the
currency, [Groups](groups.md#currency)).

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
  updatedBy, updatedAt, deletedAt?, reactions?: { uid: emoji }
  chapter?                                ← written only by the function, once chapters exist
```

- `from` paid `to`; they're different members, and the person recording it is one of them.
- `currency` is the squabble's, which the rules check against the group; `amountMinor` is
  above zero and at most 10^12. The function counts one in another currency (which only a
  currency change could leave behind) as nothing, and logs it, until conversion is built.
- `date` is the day it's recorded, like a bill's.
- Deleting keeps the document, marked `deletedAt`, like a bill: the chat says who deleted it.
- `updateBalancesForSettlement` triggers on settlements and recounts like `updateBalances`
  (which now reads settlements too): a balance is what someone paid − their shares +
  settlements paid − settlements received. Someone who paid or got a settlement counts as
  involved (`involvedIds`), like someone on a bill. A reaction-only change recounts nothing. The app bumps the group's `updatedAt`
  and `lastActivity` in the same batch, as for bills.
- Rules: the shape above, only current members on either side, the recorder one of them,
  never edited (only deleted, by any member, or reacted to, each member their own), and
  nothing in an archived squabble. Tested in `emulator/rules/firestore.test.mjs`.
- Activity for the lists: `settlementAdded` / `settlementDeleted`, with no text, since an
  amount reads differently in every language: "Anna recorded a payment".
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
- **Only the plan's payments, at the plan's amounts** (Dec 2, 2026, replacing "any amount, to
  anyone, with a warning" from Dec 1): no partial payments, no amounts of the user's own, no
  "Someone else". Settle up is for clearing debts; anything else can wait until there's a need.
  So no amount can take anyone past zero, and there's no warning for it.
- **Only the payer or the receiver records a payment.** Nobody changes two other people's
  balances.
- **No editing:** a wrong settlement is deleted (leaving a trace, like a deleted bill) and
  recorded again. It's one amount between two people, so an edit adds little and would need
  a history of its own.
- **All of the receiver's payment details** show on the sheet: each IBAN with a copy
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

## The plan and the screens

- `SettleUpPlan` turns the stored balances into payments: the one who owes the most pays the
  one owed the most, ties by uid, so every phone agrees.
- The composer's **Settle up** (`ChatComposer`) shows while the user's balance isn't zero and
  they aren't typing. `SettleUpSheet` is the whole of it; `SettledStamp` is the celebration.
- **A list with the first one picked** (Dec 2, 2026): the sheet zooms out of the Settle up button,
  exactly as tall as what's in it (measured, so one payment isn't a half-empty sheet, and every
  receiver's details are laid out at once with only the selected one showing, so picking
  someone else crossfades them without changing the height; a long list can be dragged to full
  height), and lists the user's side of
  the plan, the payments they make first: each person, "You pay them" or "Pays you", the amount,
  and a selection circle (none when there's only one, with nothing to choose between). The first is selected, so settling is one tap; tapping another row
  selects it. Under the list, when the selection is a payment the user makes, the receiver's
  details (`SettlePaymentDetails`). At the bottom **Mark as paid**, or **Mark as received**
  with **Remind** beside it. Tried and dropped the same day: opening straight onto one payment
  with the person and amount as quiet edits, and before that a list that pushed a pay page.
- **The button stays a word** (Dec 2, 2026): "Settle up" / "Rendezzük", not an icon. No symbol
  says "record a payment" without a guess (a checkmark reads as done, arrows as transfer), it
  sits beside the + icon and needs to read as the other action, and it only shows when there's
  something to settle, so it doesn't crowd the field for long.
- Payment details on the sheet are a row of chips, one per method, scrolling sideways:
  a bank account shows its last four ("··3000") and copies its number when tapped (a tick for a
  moment, a success haptic); a link shows its provider and opens, with the amount filled in where the
  provider takes one: PayPal.me in the path ("…/12.50EUR"), Wise as `?currency=&amount=` as
  its Quick Pay links do. Revolut.me has no documented way (checked Dec 2026), so it opens
  plain. Amounts in links are written "12.50" whatever the locale (`Money.plainDecimal`).
- In the chat a payment is a `SettlementBubble` in a `ChatCardRow` (shared with bills), with the
  payer's and receiver's avatars and an arrow between them (`TransferAvatars`, Dec 2, 2026) where a
  bill shows who shares it, so the direction reads at a glance: runs,
  tail, long-press menu (reactions, Reply), swipe to reply, its own reaction pill. A reply
  quotes it as the faded bubble; elsewhere as "Marked as paid · 62,50 €". Deleted, it's a line
  like a deleted bill's: "You deleted a payment of 62,50 €". Tapping opens
  `SettlementDetailView`: the amount, who paid whom and when, Delete (confirmed: "The debt
  comes back"), then the two people, large, with an arrow from payer to receiver as in the chat.
  The sheet is as tall as its content, like the settle-up sheet.
- **Editing or deleting a bill** that two of its people settled after (a payment recorded
  later between two people on it, among those loaded) asks first, as decided in
  [Bills](bills.md#decisions).
- The celebration plays when recording takes the user's balance from non-zero to exactly zero,
  judged from the balance at that moment, without waiting for the server.

## Reminders

Built Dec 2, 2026; decided with the user the same day.

- **Remind sits beside Mark as received**, as a glass button, when the selected person owes the
  user: nudging and recording money in are both one tap.
- **Its own card in the chat**, not a text message: a `ReminderBubble` laid out like a payment,
  with a pill that escalates ("Friendly reminder", "Second reminder", "Final notice", "Final
  final notice"), the amount, a cheeky line addressed to whoever owes, who owes whom, and their
  avatars with an arrow from whoever owes to whoever's owed, as on a payment. Stored
  as what it is (`to`, amount, `level`), so every reader gets the words in their own language,
  and every phone picks the same line from the reminder's id. Reactions and replies work as on
  a payment; tapping opens nothing, and it can't be edited or deleted.
- **It escalates by itself:** `level` is how many times the sender had already nudged that person
  since a payment last went between them (among what's loaded), capped at 3. The sender picks
  nothing.
- **No limit** on how often (the user's call: the chat sorts out a spammer). The rules check the
  shape only.
- Lists say "You nudged Béla", "Anna nudged you" (`reminderSent`, the activity's `text` holding
  the nudged member's uid).
- Not yet: a push to the person nudged, which waits for Firebase Messaging like the rest.

```
groups/{gid}/reminders/{id}
  to: uid, amountMinor, currency, level: 0–3, createdBy, createdAt, reactions?: { uid: emoji }
```

## Flow

1. **Settle up** in the composer opens the sheet on the user's side of the plan, the first payment
   selected: "Anna · You pay them · 62,50 €", or "Béla · Pays you · 30 €".
2. Tapping another row selects it. For a payment the user makes, the receiver's details show under
   the list, from their copy in `payments/` (members only; [Groups](groups.md#payment-details-in-a-squabble)).
3. **Mark as paid** (or **Mark as received**) records the selected one at the plan's amount;
   **Remind** nudges the selected person instead.
4. The sheet closes; a settlement entry appears in the chat (pending until synced, like a
   bill) and the balances update once the function has run. If the user's balance is now
   zero, the celebration plays.

## Open questions

None.
