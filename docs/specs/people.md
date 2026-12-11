# People

**Status:** Built (Dec 8, 2026): the list, the functions that keep it, adding people to a
squabble from it, the People tab and a person's page. **Later:** your record against them, once
[Games](games.md) exist.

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

**Built** Dec 8, 2026 (`PeopleView`, `PeopleList`). A bare list of names would be thin; this
one shows what no squabble page can: where you stand with one person across every squabble you
share. Reworked the same day from three money sections (Owes you / You owe / All square) into
one conversation-style list, as decided with the user: the row fades already say which way the
money goes, and recency is what a long list is scanned by.

- **The People tab**, the third of the tab bar (Home · Squabbles · People, see
  [Home](home.md#tabs)), on a violet fade that is bright only at the top
  (`QuietBackdrop(tone: .people)`): its own place, with the rows' mood colours on dark.
- **The strip** at the top, while anyone owes either way: **Owed to you** and **You owe**,
  two square tiles side by side (Dec 10, 2026, `PeopleBalanceTile`, after Revolut's analytics
  cards), each washed in its side's colour (green, red) with its total in the home currency in
  that colour, a bar cut into each person's share of it, and at most three rows: first name on
  the left (cut short with "…" when long), amount right-aligned. Their avatars are the bar's
  legend: a persona's disc is the colour of its slice, a photo gets its fallback colour as a
  ring. Up to three people, all by name; with more, the biggest two, then everyone else in one
  grey slice and one row: two of their faces overlapping, as on a bill in the chat, "+3 more"
  ("+3 fő") and their amount together. So neither the bar nor the tile grows with the list. A side nobody is on isn't shown, and the
  other tile takes the full width (kept, Dec 10, 2026: the user liked it over an empty second
  tile). A debt arriving or going while the page is up animates it: the new tile fades and grows
  in as the other one makes room. Tapping a side filters the list to those people, biggest amount first; tapping it
  again, or nobody being left on that side, clears the filter.
- **Filter** (Dec 9, 2026): a filter button right of the search pill (`BalanceFilterMenu`) with
  **All**, **Unsettled** (owing either way), **You owe** and **Owed to you**; the one in force is
  ticked, choices with nobody are disabled. Each choice has an icon (arrows: either way, out,
  in); the icons are coloured (yellow for Unsettled, red for You owe, green for Owed to you), and
  while a filter is on the button shows its icon in that colour. It's the
  same filter as the strip (`BalanceFilter`): picking a side there ticks it here.
- **Pinned** people first, then **Everyone else** (that header only when some are pinned),
  each by the latest activity in an open squabble the two share, or else when they last shared
  one (`lastSharedAt`). Pins are private and roam: `users/{uid}/private/preferences.pinnedPersonIds`
  (≤ 50, like pinned squabbles); pins of people no longer listed drop the next time pins are
  written.
- Each row (`PersonRow`), like a conversation (Dec 10, 2026): avatar, display name, two lines,
  and the amount (or nothing when square), tinted in its mood like a squabble row. The first
  line is the shared squabble with the latest activity and when ("Pizza night · Tue"; a long
  name gives way, the date doesn't), the second what that activity was, as the squabble lists
  say it ("Anna: Who had the lobster?", `SquabbleRowSummary`). With none open, one line: "Last
  squabbled 3 weeks ago". How many squabbles they share is on their page. The handle is on their page; search still matches it.
- **Long press:** **Pin** / **Unpin**, **Settle up** (any balance, opening
  `PersonSettleUpSheet`) and **Remind** (when they owe you), lifting the row like a squabble
  row. Remind sends at once, as the page's does. The nudges' levels need what went on between the two, so it reads what
  their page would (`PersonHistory`) and the nudge waits for it. No swipe actions (dropped Dec
  10, 2026): they need a `List`, whose rows only fade between the pinned and other sections.
- **Search** (Revolut-style, Dec 8, 2026): a glass "Search" pill spanning the bar where the title
  would be (`ToolbarSearchField`; the tab bar already names the page, so there's no title).
  Tapping it starts the search: the filter button turns into a ✕, the hint becomes "Name or @handle", and
  results show over the page on a dark layer, the page blurred beneath (`SearchResultsLayer`), so the list below
  keeps its place and filter. Everyone at first (pinned first), then matches by display name or
  handle, ignoring case and accents (`PeopleSearch`), by recency, without the strip; rows have the same
  long press. Only the ✕ ends it. Nothing found shows the thinking bird with a magnifying
  glass: "Nobody by that name", "Suspicious. Try their @handle."
- Tapping a row pushes the person's page.
- **Empty:** the thinking bird (`SquabblePlaceholder`), "No people yet".
- Nothing shows until the list's first answer, so a returning user never sees the empty state
  flash.
- Cards like the squabbles list's (`SquabbleListCard`'s layout), not a `List`: a pin moves the
  row into the Pinned card with the same arrival animation.

## A person's page (Dec 2026)

Proposed Dec 6, 2026. **Built** Dec 8, 2026 (`PersonPageView`), top to bottom:

- **The bar:** their name, and their handle under it.
- **The face-off** (`PersonFaceOff`, Dec 10, 2026): the user's avatar ("You" under it) and
  theirs facing each other, sliding in from the sides as the page opens. Between them a
  **lane** per direction the money goes: the total that way in its mood colour, over a dashed
  line (`MoneyFlowLine`) whose dashes march from whoever owes to whoever's owed, ending in an
  arrowhead, captioned "you owe" / "owes you". Owing each other in different squabbles shows
  both lanes, you-owe on top, and **never the net**: nobody pays the difference across
  squabbles, as on the settle-up sheet. Square, the same layout with "All square", a still
  white line with no arrowhead and "nobody owes anybody", the two leaning in. Reduce Motion
  keeps everything still. Their **status label** (`PaymentHabitBadge`) sits under their avatar,
  once there's something to go on (below). The backdrop glows from the corner, as a squabble's
  page does, in the mood of the net total with them. Someone no longer on the list shows
  "They're gone".
- **The action bar** at the bottom (while anything is owed either way): **Settle up** as the
  white capsule, and beside it, while they owe the user, a round glass bell for **Remind**, as
  tall as Settle up.
- **Settle up** (while anything is owed either way): `PersonSettleUpSheet` lists each shared
  squabble's payment with them at its plan's amount in two sections, **You pay Anna** (red) and
  **Anna pays you** (green), each with its total and washed in its colour. Several on one side
  can be picked at once, for one transfer (Dec 10, 2026); the whole first side starts picked, and
  tapping a row on the other side starts over there: never both sides, as netting them ("call it
  even") would be a payment across squabbles. With several picked, "Together: …" sums them per
  currency, never converted. Their payment details show as chips under the user's side, as on a squabble's own
  sheet, while anything there is left to pay, whichever side is picked; Mark as paid / received ("Mark 2 as paid"), and Remind for what they owe, one nudge per
  picked squabble. Marking records a payment in each picked squabble's own
  ([Settling up](settlements.md)), ticks them off and picks the rest of the first side left; the
  sheet closes after the last. So the money stays exact. The list is what was
  owed when the sheet opened: balances move as the payments land, and rows shouldn't move with
  them.
- **Remind** (while they owe the user anywhere): at once, with no confirmation (a nudge is
  harmless, decided Dec 11, 2026), one reminder in each
  squabble where they owe, at that squabble's plan amount, each at the next level up from the
  user's earlier nudges there, as a squabble's own Remind does. A toast says how many went.
- **Squabble with them:** the bar's trailing button (`plus.bubble.fill`, Dec 10, 2026; it was a button
  under the standing), zooming the create sheet out of itself. It always opens the sheet, prefilled "Emma & Anna" (first names)
  in the home currency, whether or not two-person squabbles with them exist (decided Dec 8,
  2026: several are fine). The sheet is titled "Squabble with Anna" and shows a **Members** row
  under the name (both avatars, "You & Anna", and a note that they're in from the start, no
  invitation). They're in the squabble from its first write (Dec 11, 2026; they used to be added
  by `addMember` once it reached the server, so its members showed only the user for a moment),
  offline too: the rules let a new squabble hold one person off the creator's People list, and
  `setUpNewGroup` gives them what `addMember` would (payment copy, their entry from their own
  profile, an "added" line). One whose account is gone by then is taken back out.
- **Their payment details:** whichever way the money goes, read from a shared squabble's copy
  (`payments/`, as a squabble shows them; their own is owner-only), as chips that copy or open,
  without an amount. With none on file, "None on file. How convenient." Hidden only with no
  squabble shared.
- **Squabbles together:** every open squabble you share, as the squabbles list draws them
  (`SquabbleRow`: picture, name, balance, latest activity and its date, most recently active
  first; Dec 10, 2026), but the balance line is the amount with them ("Owes you 12 €",
  "You owe 5 €", "All square") and tints the row. Each row pushes that squabble.
- **History** (`PersonHistoryRow`, Dec 10, 2026): payments and nudges between the two, either
  way, as one timeline, newest first, the latest ten. Each row shows the squabble's picture with
  a badge and is washed from the left in its colour: money in green ("Anna paid you", "+10 €"),
  money out amber ("You paid Anna", "−40 €"), a nudge either way yellow with a bell, what it
  was about, and one flame per level of pettiness. Under the title the squabble and the day.
  Each row pushes its squabble.

### Status label

Decided Dec 8, 2026: **the nudges it took** (`PaymentHabit`). In each shared squabble, every
payment they made the user counts the reminders the user had sent them there since the two last
settled, either way (as a reminder's level counts them). Averaged over all their payments:

| Label | When |
| --- | --- |
| "Pays before you ask" | under half a nudge a payment |
| "Fashionably late" | under three |
| "Chronic “I’ll get you next time”" | three or more, or they still owe in a squabble where the pettiest line (level 3) has gone since they last settled, whatever came before |

No label while they've never paid the user and nothing is overdue. Deleted payments don't
count; nor does anyone else's nudging.

### Reads

The squabbles, balances and plans come from `GroupsStore` as before. History and the label
read each shared squabble's latest 100 payments and 100 reminders **once** when the page opens
(`PersonHistory`), again only if the squabbles shared change, never listening. What the device
  already has shows first (a cache read, so the page doesn't fill in late; an empty cache shows
  nothing), then the server's answer replaces it. What the user
records or sends from the page is added to it without reading again. Their payment details
listen to one shared squabble's `payments/`.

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
- **No extra reads for the amounts:** the balances come from the squabbles listener the tabs
  already keep (`GroupsStore`), so the People tab reads nothing of its own beyond the People
  list; a person's page reads only its history and their payment details (see "Reads").

## Decided (Dec 8, 2026)

- **The plan's amounts get no footnote** (Dec 10, 2026; there was one on a person's page),
  nor wording in the headers.
- **The People screen is a tab** of a new tab bar, not a home tile ([Home](home.md#tabs)).

## Open questions

None for now.
