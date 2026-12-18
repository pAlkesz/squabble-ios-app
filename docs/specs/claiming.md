# Claiming items

**Status:** Built (Dec 16, 2026). Depends on [Bills](bills.md) and
[Receipt scanning](receipt-scanning.md), whose itemized bills (`items`, split `byItem`) it builds
on. Code: `BillClaims`, `BillClaimView` and the split page's **Let everyone pick** in
`Feature/Bills`; the claim nudge in `Feature/Reminders`; `functions/src/claims.ts`.

## Summary

Whoever adds an itemized bill can decide who had what on the split page's Items tab, or post it
**open** and leave the picking to everyone: each member opens the bill on their own phone and
ticks what they had. The shares follow the claims as they come in, and the bill closes once every
item has someone.

## Decisions (Dec 16, 2026)

- **Claimed items count straight away; unclaimed ones stay on the payer** until someone claims
  them, with their part of tax, tip or a discount. Nobody owes for what they haven't claimed, and
  the payer is never owed for something nobody has said they had. Rejected: counting nothing
  until the bill closes, which would leave the payer out of pocket on the balances meanwhile.
- **Each member claims for themselves; the payer can claim for anyone** (they have the receipt,
  and can tidy up after someone who won't). Rejected: only yourself (someone who never opens the
  app would block it), and anyone for anyone.
- **It closes on its own once every item has someone.** The payer (or whoever posted it) can close
  it early, and then **whatever's unclaimed stays on the payer**, as it already was: closing early
  moves no money, it only stops the claiming. Rejected: leftovers among everyone who claimed
  something, or the whole squabble; closing only by hand.
- **A closed bill is an ordinary itemized bill**, editable on the split page by anyone like every
  bill, so someone who shared a plate after it closed adds themselves there.
- **Nudging:** anyone can ask the stragglers from the open bill, which posts a card in the chat
  naming everyone who hasn't claimed anything or said they had nothing.
- **An open bill far up the chat** (Dec 18, 2026, planned): anyone with a share who hasn't
  answered gets it in the [waiting on you](chat.md#waiting-on-you-planned) bar above the
  composer, until they answer or the bill closes. Nudging still posts its card for everyone.
- **The chat card** shows it's up for grabs, the reader's share so far and how many items are
  claimed, until it closes; then it's a normal bill card.

## Posting

- On a **new** bill's Items tab, **Let everyone pick** (a glass button above Add bill) saves it as
  an open bill. Whatever is ticked already goes in as claims (the payer's own lines, say); nothing
  has to be ticked. Add bill stays, for deciding everything now.
- Only from the Items tab, so only with items (a scanned receipt).

## Claiming

- Tapping an open bill's card, or a claim nudge, opens the **claim page** (`BillClaimView`), a
  sheet: the total, who paid, a progress bar with "7 of 12 items claimed · Waiting for Béla and
  Cili", and the items as on the Items tab (`BillItemsSplit`, same rows, units and translations),
  without the Everyone button: a tap claims the item for the reader or lets it go. Sharing an
  item is two people claiming it. What everyone comes to so far is under the items.
- The payer gets the people strip (`BillClaimStrip`) above the items, to claim for anyone.
- The bottom button is **I had nothing** (or "Béla had nothing", for the payer picking Béla)
  until that person has an answer, then **Done**. Ticking something is an answer too.
- The bar's menu: **Nudge the stragglers** (while anyone but the reader hasn't answered),
  **Close the bill** (payer or poster; "Close it now? Anything nobody claimed stays on Anna.
  Nobody can claim after this."), **Delete** (anyone, as for every bill).
- In an archived squabble, or a closed chapter, the page is read-only.

## The money

- An item's people are whoever claimed it, or the payer while nobody has. Then it's the usual
  `byItem` split (bills.md, "Modes"): each item equally among its people, the rest of the total
  in proportion to what each person had, by the leftover cents rule.
- The people, for the leftover cents' order, are the payer and everyone who claimed something,
  rotated by the bill's id (`BillSplit.rotated`). Shares at zero are left out.
- `BillClaims` (Swift) and `claims.ts` (the functions) must give the same shares: they share test
  vectors (`BillClaimsTests`, `test/claims.test.mjs`).

## Data model

```
groups/{gid}/bills/{billId}
  …as any bill, split: byItem, items: [ { id, name, amountMinor, sharedBy: [], … } ]
  open?: true                         ← while it's being claimed; only ever removed
  claims?: { uid: [itemId] }          ← each member writes only their own key; [] = "I had nothing"
  shares                              ← kept by `updateBalances` while open
groups/{gid}/reminders/{id}
  kind: "claims", billId, toIds: [uid], createdBy, createdAt, reactions?   ← a claim nudge
```

- Claims are a map keyed by uid, not the items' `sharedBy`: the rules can check that a write
  touches only `claims.{your uid}`, and two people claiming at once, or offline, write different
  fields, so neither overwrites the other.
- `updateBalances` works the shares out from the claims in the same transaction as the balances
  (and the bill's `frozen` conversion, when it's in another currency). When every item has
  someone, or `open` is gone, it **closes** the bill: the claimers go into the items' `sharedBy`
  (the payer on any left), the final `shares` are stored, and `open` and `claims` are removed.
- The app works the shares out itself when it reads an open bill, so a claim shows at once.
- The squabble lists say "You asked who had what in “Bar Pepito”" for a nudge
  (`lastActivity.kind: claimsNudged`, with the bill's title). Claims themselves aren't activity.
- A claim nudge is a reminder with no amount: it counts nowhere a debt nudge does (pettiness
  levels, payment habits, a person's history).
- **No currency change while a bill is open** (`changeGroupCurrency` refuses with "claiming"): its
  shares are still moving, and claims couldn't follow it into a closed chapter.

## Security rules

- Creating: `open` only as `true`, only with `split: byItem` and at least one item; `claims` only
  on an open bill, keyed by members, at most 60.
- A claim changes only `claims`, only on an open bill in the current chapter: the writer's own key
  (a list of at most 200 ids), or, for the payer, anyone's who is a member. Which ids a list holds
  is the function's to check; it ignores ids not on the bill, non-members and anything not a list.
- Closing: the payer or the poster removes `open`, with `updatedBy` and `updatedAt`, nothing else.
- While open, no full edit; a full edit never changes `claims` or adds `open`. Deleting and
  reacting work as on any bill.
- A claim nudge: a member, for an open bill, naming 1–60 current members, as themselves.

## Offline

- Claims, closing and nudges are fire-and-forget writes to the local cache, like every write;
  the card shows "not sent yet" while they wait, and the shares already show the claim.
- A claim that reaches the server after the bill closed is refused by the rules and dropped. The
  same claim on a still-open bill merges with everyone else's, since each writes their own key.
