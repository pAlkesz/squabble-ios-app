# Bills & splitting

**Status:** Partly built (Nov 2026). Depends on [Groups](groups.md).

- **Built:** manual bills (add, edit, delete) in two pages with a calculator pad (see "The bill
  form"), split by amount, percent or shares, in any currency the ECB publishes, converted at
  the rate of the bill's day (`frozen`); their chat cards and details, balances kept by
  `updateBalances`, the rules, and balances on home, the squabbles list and the squabble page.
- **Built since:** reactions and replies on bills; settlements and settle-up suggestions,
  with the "Already settled up" warning ([Settling up](settlements.md), Dec 2, 2026).
- **Built since:** `chapter` and changing a squabble's currency, and the totals
  ([Groups](groups.md#currency), Dec 3, 2026).
- **Built since:** itemized bills, split by item, filled in by scanning a receipt
  ([Receipt scanning](receipt-scanning.md), Dec 11, 2026). Items can't be typed in by hand yet.
- **Built since:** open bills, posted with their items for everyone to claim their own
  ([Claiming items](claiming.md), Dec 16, 2026).

## Summary

A **bill** records that someone paid for something and how it's split among the members
of a squabble. Settling up has its own spec, [Settling up](settlements.md). Balances, settle-up suggestions and reminders are all computed from bills
and settlements. Bills are first entered by hand; AI receipt parsing comes later and fills
in the same form.

## Decisions

- **Money is exact.** Amounts are integer minor units (`Int64`) plus an ISO currency code
  in Firestore, and `Decimal` in models. Never `Double`.
- **Every split adds up to the exact total.** Leftover cents are assigned
  **deterministically**, so the same input always gives the same shares on every device.
- Items are **embedded** in the bill document (they're always read with it).
- **Any member can edit or delete any bill** (Nov 2026), so anyone can fix a mistake.
  Every change records who made it (`updatedBy`), and the bill shows "edited by …", so
  edits are never silent.
- **Deleting keeps the bill** (Nov 2026), marked `deletedAt`: it counts for nothing, and the
  chat says who deleted it. A hard delete would wipe a debt without a trace.
- **A squabble with one member can have bills** (Nov 2026). They can be edited to include
  people once those join.
- **One payer per bill in v1** (Nov 2026). If two people paid, enter two bills.
  `paidBy` stays a single member id for now; it can become a map later.
- **A bill can be in a different currency from its squabble's** (Nov 2026; built Nov 30). The
  bill form has a currency picker, defaulting to the squabble's currency. The original amounts
  are never rewritten; a converted copy in the squabble's currency is **frozen** at the
  rate of the bill's day (see "Exchange rates"). Converting at each day's current rate was
  rejected: a debt paid off in another currency would reopen when rates moved.
- **Balances are kept by a Cloud Function** on the group document (Nov 2026; see
  "Balances"). Rejected: the app adjusting them (rules can't check the sums) and adding up
  every bill on the phone (reads grow with history).
- **Exchange rates are the ECB's daily reference rates**, fetched by a scheduled Cloud
  Function (Nov 2026), filled in for other currencies from a wider free source (Nov 30, 2026).
  See "Exchange rates" below.
- **Either side can record a settlement**, payer or receiver, and it counts right away,
  with no confirmation step (Nov 2026). Like bills, any member can delete a wrong one.
- **Bills stay editable after settling up, with a warning** (Dec 1, 2026). A settlement is its
  own record of money that changed hands; balances come from every bill and settlement, so
  fixing a wrong bill afterwards reopens a small balance, which is right. Freezing would make
  honest mistakes unfixable. Editing or deleting a bill dated before a settlement between any
  two people on it first asks, in the usual confirmation dialog: "Already settled up" — "Anna
  and Béla settled up after this bill. Changing it means someone owes again." with **Change it
  anyway** / Cancel (delete: **Delete anyway**). Built Dec 2, 2026.
- **HUF is split in whole forints** (Nov 2026). See "Currency precision" below.
- **A bill is dated the day it's added** (Nov 30, 2026): the form has no date. An edit keeps
  the bill's day.
- Order of building: manual bills and the split algorithm → settlements (moved ahead of AI
  parsing, Dec 2026) → reminders (with settling up, Dec 2026) → AI parsing.

## Data model (planned)

```
groups/{gid}/bills/{billId}
  title, date, currency, totalMinor, paidBy: uid,
  split: equally | exactly | percent | shares | byItem,
  weights?: { uid: int }   ← percent (hundredths of a percent, adding up to 10,000) or shares,
                             as entered, so an edit opens as it was
  createdBy, createdAt, updatedBy, updatedAt, deletedAt?
  reactions?: { uid: emoji }                              ← each member writes only their own,
                                                            and never with an edit; the balance
                                                            function ignores a reaction-only change
  items: [ { id, name, amountMinor, sharedBy: [uid], line? } ]   ← split byItem only; a
                                                            receipt line's units share `line`
  shares: { uid: amountMinor }                            ← the result; sums to totalMinor
  frozen?: { currency, forDate, rateDate, perEuro: { code: text }, totalMinor, shares }
                                                          ← written only by the function
  chapter?                                                ← written only by the function
  open?, claims?: { uid: [itemId] }                       ← an open bill, see claiming.md
groups/{gid}/settlements/{id}
  from: uid, to: uid, amountMinor, currency, date, createdBy, createdAt
  frozen?: { currency, rate, rateDate, amountMinor }, chapter?   ← written only by the function
groups/{gid}/reminders/{id}
  to: uid, amountMinor, currency, level, createdBy, createdAt   ← see settlements.md#reminders
rates/latest, rates/{yyyy-MM-dd}                          ← written only by functions
  base: "EUR", date, rates: { code: Decimal-as-string }
```

- `shares` is stored, not recomputed on read, so balances never shift if the algorithm
  changes later.
- A total is above zero and at most 10^12 minor units (so sums stay exact on the server too);
  a title is 1–50 characters.
- The rules can't add up a map, so **`updateBalances` skips a bill whose shares don't match its
  total**, or names someone who was never a member. A bill in another currency counts only
  once it has a `frozen` conversion that matches it (see "Frozen conversions").
- `date` is the day of the bill or payment, a calendar day defaulting to today and never
  in the future.
- `frozen` and `chapter` are never written by the app; the rules refuse them.
- With the balances, `updateBalances` stores **`involvedIds`**: everyone who paid or has a
  share above zero in a bill that counts (not deleted, not skipped), sorted. A member at zero
  in it is settled up; one who isn't has nothing to settle (Nov 2026).
- Bills and settlements in an **archived** squabble are read-only (see
  [Groups](groups.md)).

## Splitting

### Modes

The split page has three tabs; everyone is ticked to begin with, and unticking someone leaves
them out.

- **Amount:** **equally** among those ticked, until someone's amount is typed in; then the rest
  of the total is shared equally among the others (stored as `exactly`, with the shares).
  Typed amounts that leave nothing or too much for the others say so and can't be saved.
- **Percent:** typed percentages, two decimals at most; the rest of 100% is shared equally
  among the others (in hundredths, by the leftover rule below). They must make exactly 100%.
  The total is then split in proportion.
- **Shares:** one share each until changed, whole numbers; the total is split in proportion.
  Not everyone can be at zero.
- **Reset** goes back to equally among everyone.
- **Items** (only on a bill with items, from a scan): each item is split equally among the
  people who had it, picked person first (Dec 15, 2026; receipt-scanning.md, "Who had what");
  Add bill waits until every item has someone. Another tab splits the total its own way and drops the items. Reset unticks them all. Tax and tip are
  spread proportionally to each person's item subtotal.
  - Tax and tip are whatever the total has beyond the items; a discount is the same thing,
    negative.
  - Someone whose subtotal is zero (or whose sign is opposite to the bill's) gets none of it.
    If nobody has a subtotal, it's split equally.

### Leftover cents rule

When an amount doesn't divide evenly:

1. Work out each exact share with integers, as a quotient and a remainder (`BillSplit`).
   Not `Decimal`, which can't hold a third exactly and could misjudge a tie.
2. Give everyone their share **truncated towards zero**, in minor units.
3. Hand out the remaining minor units **one each**, largest fractional remainder first.
   Ties are broken by the order the people are given in. **Equal splits rotate it by bill**
   (Nov 2026): sorted by uid, starting from a person picked by the bill's id, so leftovers
   don't always land on the same people yet every phone agrees. Always the list order, and
   the payer absorbing it, were rejected.
4. Check: the shares add up exactly to `totalMinor`.

**Negative amounts** (refunds, discounts) are split by size and then given back their
sign, so a refund's shares mirror the charge's exactly.

Example: €10.00 between 3 people → 334, 333, 333 cents.

### Currency precision

- Minor units follow the currency's ISO 4217 exponent (EUR 2, JPY 0), never a fixed 100.
- **Override: HUF uses 0 decimals.** ISO says 2, but there are no fillér coins and nobody
  writes them. Entry, splits, storage and display all use whole forints, and leftover
  forints are handed out by the rule above.
- ISO exponents and overrides live in one small table (`CurrencyPrecision`), not the
  system's: it has other exponents for some currencies, and the server must agree. Add a currency there only
  when its subunit is genuinely unused.

## The bill form

A sheet from the chat's composer (see [Chat](chat.md)), zooming out of its + (an edit opens
normally), in two pages, after Revolut's (Nov 30,
2026). The reference screenshots are `design/local/revolut/40`–`45`.

1. **Amount:** the total typed on the app's own **calculator pad** (+ − × ÷ = over the
   digits, no system keyboard), worked out exactly with `Decimal` and rounded once to the
   currency's precision. One operation at a time, like a calculator: "12+2" shows "12+2=14"
   (just "12+" until there's a number after the operator), and another operator carries on
   from the result ("14+"), so the line stays short. The currency's symbol always comes after
   ("12 €", "12 Ft"), left off while a sum waits for its next number ("14+"); it's all in white (only the empty "0" is dimmed), keys roll in and out
   rather than pop, and the caret follows the last key typed, taking no room. Once the pad
   goes, a sum collapses to its result; so does a person's on the split page when the pad
   moves on. Below it a **currency chip** (flag, code) pushes the currency list, and the title
   field ("What was it for?", the system keyboard, with a clear button). The pad is shown as the
   page's keyboard (`padKeyboard`, iOS's own input view, at its own height), so moving between
   the two swaps keyboards like the system's own and Continue moves only by the difference; the
   split page's pad works the same way.
   **Continue** needs an amount and a title. With anything entered, ✕ asks first ("Discard
   this bill?"). The confirmation dialog delays the sheet's closing until it has gone; a menu
   was tried and rejected (Nov 30, 2026), the delay accepted.
2. **Split bill** (inline title, like the first page): a card with the title, "Paid by …" (pushes
   "Who paid?", the members in a card like the split page's, searchable by name or handle,
   you first, with avatars; the payer
   ticked and in green; a page rather than a menu or popover so a big squabble still reads
   well). It and the currency chip end in a forward chevron, since both push a page and the
   total; the **Amount / Percent / Shares** tabs, with one glass pill that swells on the tap
   and slides to the new tab; everyone with a tick, their avatar, a line saying
   who owes whom ("Owes you", "Paid …") and their value, underlined. Tapping a value brings the
   pad up for it; "=" with nothing to work out puts it away. **Reset** in the bar appears once
   anything differs from equally among everyone. At the bottom, a round button ticks or
   unticks everyone, and **Add bill** saves, with what's wrong said above it.

## Exchange rates

The ECB's daily reference rates, through Frankfurter (free, no API key, with historical
rates), for the ~30 currencies it publishes; the rest (about 130 more ISO currencies) from
[fawazahmed0's currency-api](https://github.com/fawazahmed0/exchange-api) (public domain, no
key, daily history since 2024, via jsDelivr with a Cloudflare mirror; added Nov 30, 2026).
The ECB wins wherever both have a currency, and both are taken for the ECB's day, so
`rateDate` means the same thing either way. Crypto and metals are dropped. Only Cloud
Functions fetch them.

**Frozen conversions**

- When a bill or settlement is written, `updateBalances` stores its amount in the squabble's
  currency in `frozen` (only for a bill in another currency), then counts it. It recomputes
  `frozen` from the rates it holds whenever the amounts change, so it can't drift from the
  bill; one that doesn't match its bill is not trusted.
- The rate is the one for the **bill's day**: the latest published on or before `date`
  (weekends and holidays have none). `rateDate` records which, and is reused whenever the
  bill is edited or reconverted; only changing `date` picks a new one. So the numbers
  never drift, and changing the squabble's currency and back restores them exactly.
- The total is converted with exact decimal arithmetic and rounded to the target's
  precision, half away from zero. The shares are then split from the converted total in
  proportion to the original shares, by the leftover cents rule with ties broken by uid,
  so they add up exactly.
- Until `frozen` exists (offline, or the rates are unreachable and the function is
  retrying), the bill's details say "Converting to …"; once it does, "Counts as … in this
  squabble". It counts only in a provisional
  balance, and only if it's in the squabble's currency.
- Settlements are always entered in the squabble's current currency. One written offline
  before a currency change is converted like a bill.
- **Missing rates:** the bill form offers only the currencies in `rates/latest` (about 160),
  plus the squabble's own. A bill's day fetches the wide source only when a currency it needs
  isn't the ECB's; a day it has nothing for (before 2024) leaves such a bill unconverted.
  If the wide source is down, `rates/latest` keeps the currencies it gave last time; while typing, it shows what the amount comes to in
  the squabble's currency at the latest rates ("About …").
- `rates/{date}` caches the days looked up, past days only: today's may not be published yet.
  A day Frankfurter has nothing for (before 1999) leaves the bill unconverted rather than
  retrying forever; failing to reach it retries. The Swift and TypeScript money code share
  test vectors, including the HUF override.

**Display conversions**

- **Built (Nov 2026):** the scheduled `updateRates` function looks every six hours and writes
  `rates/latest` when there are newer rates (the ECB publishes once a working day). An answer
  that looks wrong is refused, so it never replaces good rates. Any signed-in user can read it; apps
  listen to that one document, which works offline with the last rates.
- It's used only for home's total and its mood, replacing `BalanceMood`'s rough table (see
  [Home](home.md#balance-mood)). Those results are never stored. A balance whose currency
  has no rate is shown separately instead of guessed.

## Balances

- A member's balance in a group = what they paid − their shares + settlements paid −
  settlements received, using the **frozen** amounts of the current chapter (see
  [Groups](groups.md#currency)).
- **Stored in `groups/{gid}.balances`** (`{ uid: amountMinor }`, in the group's currency).
  A function triggered by bill and settlement writes recomputes them from scratch in a
  transaction, rather than adding changes up, so retries and out-of-order events are
  harmless. The app can't write `balances`; it
  does bump the group's `updatedAt` in the same batch as any bill write, as messages do, and
  sets its `lastActivity` (added, edited or deleted, with the title).
  Members at zero are left out, and there's no `balances` until the first bill.
- The balances in a group add up to exactly zero.
- **Totals** (Dec 3, 2026): in the same write, `totals` keeps what the current chapter's
  counted bills add up to and each member's share of them, for the info page
  ([Groups](groups.md#info-page)). Existing squabbles get them from a one-off backfill.
- Home reads `balances` from its existing group listener. A provisional balance that
  includes the user's own unsynced bills is planned; until then a bill added offline changes
  balances once it syncs.
- **Settle-up suggestions:** keep the number of transfers small (greedy: the largest
  debtor pays the largest creditor).
- **Home total:** the user's net across all open groups (archived ones left out, Dec 8,
  2026), converted into the home currency.

## Reminders

Built with settling up: see [Settling up](settlements.md#reminders). A reminder is a card in the
chat whose line gets pettier with each nudge, written in each reader's language; a push
notification waits for Firebase Messaging.

## Open questions

None at the product level (currencies and balance storage settled Nov 2026) for manual bills, splitting, balances and settlements.
AI parsing has its own draft spec: [Receipt scanning](receipt-scanning.md).
