# People

**Status:** Partly built (Dec 2026). **Built:** the list, the functions that keep it, adding
people to a squabble from it, the People tab and the first part of a person's page (Dec 8,
2026). **Draft:** the rest of a person's page (settling up, reminders, history, status label,
"Squabble with them").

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

- **Adding people to a squabble** (**+** on a squabble's members page): the invite link, then
  people, with a handle lookup when searching. This is the main use.
- **Home search:** results across squabbles and people.
- **The People tab** and **a person's page** (below).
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

**Built** Dec 8, 2026 (`PeopleView`). A bare list of names would be thin. Sorted by money, it
shows what no squabble page can: where you stand with one person across every squabble you
share.

- **The People tab**, the third of the tab bar (Home · Squabbles · People, see
  [Home](home.md#tabs)), on the quiet slate backdrop the squabbles list uses: the page has
  many balances and no single one.
- **Three sections:** **Owes you** and **You owe**, biggest first, each header with its
  total in the home currency, then **All square**, by `lastSharedAt`. An empty section isn't
  shown. Someone who shares no open squabble with you any more is square.
- Each row (`PersonRow`): avatar, display name, handle, and the amount (or nothing when
  square), tinted in its mood like a squabble row.
- A line under the list, while anyone owes either way, says the amounts follow each
  squabble's settle-up plan and can differ from who paid for what.
- Tapping a row pushes the person's page.
- **Empty:** the thinking bird (`SquabblePlaceholder`), "No people yet".
- Nothing shows until the list's first answer, so a returning user never sees the empty state
  flash.

## A person's page (Dec 2026)

Proposed Dec 6, 2026. **Built** Dec 8, 2026 (`PersonPageView`): where you stand. The rest is
**Draft**.

- **Who they are:** avatar, name and handle.
- **Where you stand** (built): "Anna owes you" / "You owe Anna" over the total with them, or
  "All square", then **Squabbles together**: every open squabble you share, with the amount in
  each ("Owes you 12 €", "You owe 5 €", "All square"), each row pushing that squabble. The
  same plan line as the list sits under it. The backdrop glows from the corner, as a
  squabble's page does, in the mood of the total with them. Someone no longer on the list
  shows "They're gone".

Not built yet (Draft):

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
shared squabbles and converted to the home currency like home's total (`PersonStanding`,
`HomeTotal(amounts:)`). The plan uses the fewest payments, so it can change as bills are
added, and it may route money differently from who paid what: Anna can owe Bob for a dinner
you paid. The screen presents the amount as the plan's, not as a debt between the two of you.

- **Archived squabbles don't count** (Dec 8, 2026), as on home.
- **The sections needn't add up to home's total:** what a deleted account still owes or is
  owed in a squabble belongs to nobody on the list, so it shows on home and in the squabble
  but not here.
- **No extra reads:** the balances come from the squabbles listener the tabs already keep
  (`GroupsStore`), so the People tab and a person's page read nothing of their own beyond the
  People list.

## Decided (Dec 8, 2026)

- **The plan's amounts get a short footnote** on the People tab and a person's page, rather
  than wording in the headers.
- **The People screen is a tab** of a new tab bar, not a home tile ([Home](home.md#tabs)).

## Open questions

- What the history shows, and the thresholds behind each status label.
- "Squabble with them" when several two-person squabbles with them exist: open the most
  recently active one, or ask?
