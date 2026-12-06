# People

**Status:** Partly built (Dec 2026). **Built:** the list, the functions that keep it, and
adding people to a squabble from it. **Draft:** the People screen and a person's page, which
still have open questions.

## Summary

A list of **people you've squabbled with before**, so that adding someone to a new
squabble, or finding someone, doesn't mean typing their handle every time. It isn't a
social network: there are no friend requests, followers or feeds.

## Decisions (Nov 2026)

- **A list kept up by the server** (approach B below). Each user's list is maintained by
  Cloud Functions, so **people stay on it after you leave every squabble you shared**,
  and it can be sorted by recency.
- **No guests exist** (see [Groups](groups.md#decisions-nov-2026)), so everyone in the
  list is a real user with a uid. No matching people by name.
- **No hiding in v1.** Add it later if it's wanted.
- New people arrive by **exact handle** or an **invite link**. Contact matching stays
  deferred (see [Profile](profile.md#handles)).
- **Only people on your list are added straight in** (Dec 6, 2026). Someone found by handle
  who isn't gets an **invitation** they accept or decline, so a stranger can't drop you into
  a squabble and put a bill on you ([Groups](groups.md#adding-people)).

## Where it shows up

- **Adding people to a squabble** (the info page's **Add** tile): people first, then handle
  lookup, then the invite link. This is the main use.
- **Home search:** results across squabbles and people.
- **The People screen** and **a person's page** (below).
- **Later:** the friends leaderboard ([Games](games.md#leaderboard)).

## Data model

```
users/{uid}/people/{otherUid}
  displayName, handle, avatar
  firstSharedAt          ← when you first became members of the same squabble
  lastSharedAt           ← the last time you became members of the same squabble
```

**Rules:** only the owner can read it. **Nobody writes it from the app**: only Cloud
Functions (Admin SDK) do.

**The lists are symmetric** (Dec 6, 2026): `users/A/people/B` exists exactly when
`users/B/people/A` does, as both are always written and deleted together. So "everyone who
has A on their list" is A's own list, and no collection-group query (or its index) is needed.

## Keeping it up to date (Cloud Functions)

| Trigger | Does |
| --- | --- |
| `linkPeople`: a group's `memberIds` gains uids | For each new member *N* and each other current member *M*, write `users/M/people/N` and `users/N/people/M` from the group's member entries, setting `lastSharedAt` (and `firstSharedAt` if new) |
| `updatePeopleCopies`: a user's profile (`users/{uid}`) changes name, handle or avatar | Rewrite the copy in the list of everyone on the user's own list |
| `deleteUserData` | Delete the user's copy from the list of everyone on their own list, before their own list goes with `users/{uid}` |

- **Leaving a group removes nobody from anyone's list.** That's the point of a server-kept
  list.
- **Cost:** someone joining a squabble of *n* members takes *n* reads and 2*n* writes (at
  most about 100). A profile edit takes one write per person on the user's list.
- All triggers are safe to repeat (they set values, they don't count), so retries are
  harmless.
- **Backfill:** `functions/scripts/backfillPeople.mjs` builds the lists from the squabbles
  that existed before the triggers did, linking every pair of current members. Run once per
  project; running it again does no harm.

## Behaviour in the app

- **One listener** on `users/{uid}/people`, ordered by `lastSharedAt` (most recent
  first), in `PeopleStore`, owned by home. It works offline from the cache.
- **Search** (`PeopleSearch`): a local filter on display name and handle, ignoring case and
  diacritics. If the query is a valid handle that isn't in the list, also offer an exact
  `handles/{handle}` lookup in the same results.
- Behind a protocol-typed `PeopleRepository`, like the other data layers.
- **Privacy:** only people you've shared a squabble with are listed, using profile fields
  that are already public. Nothing new is exposed.

## The People screen (Dec 2026)

Proposed Dec 6, 2026. A bare list of names would be thin. Sorted by money, it shows what no
squabble page can: where you stand with one person across every squabble you share.

- **Three sections:** **Owes you** and **You owe**, each with the amount in the home
  currency, then **All square**, by `lastSharedAt`.
- Each row: avatar, display name, handle, and the amount (or nothing when square).
- Tapping a row pushes the person's page.

## A person's page (Dec 2026)

Proposed Dec 6, 2026.

- **Where you stand:** the total with them, and below it the amount per shared squabble
  (each row pushes that squabble).
- **Settle up with them:** one button that steps through each squabble's settle-up with
  them. Every payment is still recorded in its own squabble, at its plan's amount
  ([Settling up](settlements.md)), so the money stays exact and no cross-squabble payment
  type is needed.
- **Remind them about all of it:** one reminder per squabble where they owe you, sent in one
  go.
- **Their payment details**, to copy, as shown in a squabble.
- **History:** payments between the two of you, the squabbles you share, and how long they
  usually take to pay you back.
- **A playful status label** worked out from that history ("Pays before you ask",
  "Fashionably late", "Chronic 'I'll get you next time'"). The tone rule applies: petty, never
  mean.
- **Squabble with them:** opens the two-person squabble with them, or creates one. This stands in
  for private messages: a two-person squabble is already a chat that can hold bills, which
  keeps the "every bill belongs to a squabble" rule ([Groups](groups.md#decisions-nov-2026)).
- **Your record against them**, once [Games](games.md) exist.

### Where the per-person amounts come from

Squabbles store each member's overall balance, not who owes whom. "Anna owes you 34 €" is
therefore **what each squabble's settle-up plan (`SettleUpPlan`) says**, summed across
shared squabbles and converted to the home currency like home's total. The plan uses the
fewest payments, so it can change as bills are added, and it may route money differently
from who paid what: Anna can owe Bob for a dinner you paid. The screen has to present the
amount as the plan's, not as a debt between the two of you.

## Open questions

- Is the plan-based per-person amount clear enough, or does the person's page need to say
  "according to the settle-up plan" in so many words?
- Working out the amounts needs every shared squabble's balances. Home already listens to
  all of the user's groups, so this should cost no extra reads; confirm when building.
- What the history shows, and the thresholds behind each status label.
- "Squabble with them" when several two-person squabbles with them exist: open the most
  recently active one, or ask?
- Where the People screen lives: a home tile with "See all" (today's layout) or a tab, if
  the tab bar comes ([Home](home.md)).
