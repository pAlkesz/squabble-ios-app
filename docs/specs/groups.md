# Groups (squabbles)

**Status:** Partly built (Nov 2026).

- **Built:** creating a squabble (picture, name with presets, currency), home's tile and
  the full list, the squabble page (an empty "ready" state) and its info page (members),
  joining by invite link or QR code (sharing, the join sheet), keeping your own entry
  current, the rules for all of
  that, and the account-deletion cleanup.
- **Built since (Dec 3, 2026):** the info page as squabble settings (see "Info page"):
  rename and picture, changing the currency (`changeGroupCurrency`, chapters), totals,
  the latest transactions, members' standing, pinning, reporting a squabble, resetting the
  link, leaving, archiving and deleting (`deleteGroupData`).
- **Built since (Dec 6, 2026):** adding people from People or by handle, and invitations
  (see "Adding people").
- **Built since (Dec 7, 2026):** the members page (**Manage**): leaving and removing others
  (`removeMember`), withdrawing invitations (`withdrawInvitation`); the add-members sheet
  moved there, and the Invite tile shares the link.

In code a squabble is `SquabbleGroup` (`Feature/Groups`), because `Group` is taken by
SwiftUI.

## Summary

A **squabble** is a group of people who share bills: a trip, a flat, or a single dinner.
**Every bill belongs to a squabble.** A one-off dinner is just a small squabble. In code
and in Firestore it's called a *group*; in the UI it's a *squabble*.

## Decisions (Nov 2026)

- **Bills always belong to a group.** There are no free-floating bills between two people.
- **Accounts only: no guests.** Every member is a Squabble user with a uid. Someone
  without the app is invited with a link and joins once they've signed up. This was
  chosen over name-only guests and over "pending" placeholders, because every member then
  has a profile and payment details, reminders always reach a real person, and
  [People](people.md) never has to match people by name. The cost is accepted: a dinner
  with a friend can't be recorded until they join.
- **Invite links are part of v1.** Without guests, they're the only way to bring in
  someone new.
- **People you've squabbled with are added directly; anyone else is invited** (Dec 6, 2026,
  replacing "everyone added directly"). Someone on the adder's [People](people.md) list goes
  straight in, with no accept step, and can leave once settled. Someone found by handle who
  isn't gets an invitation to accept or decline. Adding strangers straight in was rejected:
  combined with "leave only when settled", anyone who knew your handle could add you, put a
  bill on you, and you couldn't leave.
- **Invite links work until they're reset.** Each squabble has one reusable link, which
  any member can share. Joining goes through a **callable Cloud Function**, which checks
  the code server-side.
- **Leaving or being removed is allowed only when settled.** The member's balance in that
  squabble must be zero, so totals never break. Bills they were part of stay unchanged.
  **The app enforces this check, not the server.** A tampered app could skip it, but the
  bills stay intact either way, so no money record is lost.
- **Only the creator can remove other members.** Any member can remove themselves. Removing
  someone goes through the `removeMember` function, which checks they're settled (Dec 7,
  2026), unlike leaving.
- **The creator role passes on.** If the creator leaves or deletes their account, the
  member who joined earliest becomes the creator. A squabble always has someone in charge.
- **The creator can delete or archive a squabble at any time, even with open balances.**
  With open balances, a warning lists who owes whom and asks for confirmation.
- **Archiving makes the squabble read-only for everyone** and moves it out of home's main
  list. Its balances stay visible inside it but **no longer count** towards anyone's home
  total or People amounts (decided Dec 8, 2026, reversing "archiving can't hide a debt": an
  archived squabble is one its people have put away). **Archiving can be undone:** the
  creator can reopen the squabble, and its balances count again.
- **Deleting a squabble** removes it and all its bills for everyone. This wipes open
  debts, which is why there's a confirmation step.
- **When a member deletes their account**, their entry stays as an anonymous **"Deleted
  member"**, so every bill and balance still adds up. Their name, handle, avatar and
  payment details are removed. Before deleting, the app warns users about what they still
  owe and to whom, but doesn't block them (App Review requires that deletion is always
  possible).
- **The currency can change**, by reconverting every bill at the rate of its own day; once
  there are settlements, only while everyone is settled. See "Currency" below.
- **At most 50 members** per squabble. The members map lives in one document.

## Data model (planned)

```
groups/{groupId}
  name, currency, image, createdBy, createdAt, updatedAt
  archivedAt?                            ← set by the creator; read-only for everyone
  inviteCode                             ← current invite code; reset by the creator
  balances: { uid: amountMinor }         ← written only by functions (bills.md)
  involvedIds: [uid]                     ← with the balances: who paid or shares a bill that counts
  totals?: { spentMinor, shares: { uid: amountMinor } }
                                         ← functions only, with the balances: the info page's totals
  lastActivity?: { kind, by, id, text? } ← the latest message or bill, for the lists (below)
  chapter                                ← planned; written only by functions ("Currency")
  memberIds: [uid]                       ← current members; drives the rules + home query
  members: {
    uid: { displayName, handle, avatar, joinedAt, leftAt?, removedBy?, deleted? }
  }                                      ← former and deleted members stay for history
  invited?: {
    uid: { displayName, handle, avatar, invitedBy, invitedAt }
  }                                      ← open invitations; functions only ("Adding people")
users/{uid}/invitations/{gid}            an invitation to join: { name, image, invitedBy,
                                         invitedByName, invitedByAvatar?, invitedAt,
                                         memberCount? }; the
                                         owner reads and deletes (declines), functions write
groups/{gid}/payments/{uid}              { methods } — a member's payment details; members
                                         read, functions write ("Payment details in a squabble")
groups/{gid}/bills/{billId}              see bills.md
groups/{gid}/settlements/{id}            see bills.md
groups/{gid}/reminders/{id}              see bills.md
```

- `memberIds` holds **current** members only. Leaving removes the uid from `memberIds`
  but keeps the entry in `members` (with `leftAt`), so old bills can still show who was
  involved.
- A deleted account's entry keeps its uid key with `deleted: true` and nothing else
  personal. The app shows it as "Deleted member".
- At most 50 entries in `memberIds`.

### Denormalized member data

- When users join, their current `displayName`, `handle` and `avatar` are copied into
  `members[uid]`. Payment details aren't: they go in `payments/` (below).
- **Each member keeps their own entry current** (`GroupsStore` + `OwnEntrySync`).
  Whenever home's group list or the user's profile changes, the app compares the user's entry
  in each group with their profile and rewrites only the entries that differ. This one
  mechanism covers profile edits and newly added members. The rules let a member edit only their own entry, and never its
  `joinedAt`.
- Archived squabbles are skipped (read-only), and the sync doesn't bump `updatedAt`, so
  a rename doesn't reshuffle anyone's home list.
### Payment details in a squabble

**Dec 7, 2026.** Each member's payment details are in `groups/{gid}/payments/{uid}`
(`{ methods }`), not in their entry: people with an open invitation read the group document
for the read-only look inside, and must not see where everyone gets paid. Members read them
(the Settle up sheet listens while it's open, `GroupPaymentRepository`); nobody invited does,
and only the Cloud Functions write them, from the member's own `users/{uid}/private/payment`:

- `updatePaymentCopies`: an edit to it is copied into every squabble the user is in (from the
  document as it is then, so a retry never puts back an older copy).
- `setUpNewGroup`: a new squabble's creator (the app writes the squabble, offline too), and the
  person it was made with from their page, if any.
- `addMember`, `acceptInvitation`, `joinGroup`: whoever joins, in the same transaction.
- `membersLeft`: whoever is out of `memberIds` (left, removed, deleted) loses theirs.
- Until Dec 7, 2026 they were copied into the member entries; a one-off function moved them
  that day and was deleted, and the rules no longer take `payment` on an entry. The app deletes a leftover
  one whenever it rewrites its entry.

- A stale copy is acceptable: it's only a display name or avatar, and it heals the next
  time that member opens the app.

## Creating a squabble

**People aren't part of creating** (Nov 2026, like Revolut): the sheet asks only for a
picture, a name and a currency, and the squabble starts with its creator alone. People
are added afterwards from the squabble. The one exception is "Squabble with them" on a person's
page, which starts it with that person in it too (people.md).

1. Tap `+` on home. The "Create squabble" sheet zooms out of the button.
2. **Picture** (optional; a big circle at the top, the same crop as everywhere else):
   - a photo from the library or camera (prepared on the device as a 512 px square JPEG)
   - or a **drawing** (`SquabbleArtwork`, playful takes on the `person.3` symbol: the trio
     and the suits so far, more coming) on a **gradient background** (`SquabbleBackground`, ten of them).
     A random one is preselected.
3. **Name**, 1–50 characters, **not unique**. Preset chips under the field fill in a name
   (the emoji only decorates the chip): Trip 🏝️, Flat 🛋️, Dinner 🍝, Party 🎉, Family 👨‍👩‍👧,
   Us two 💑 (`SquabblePreset`). A chip shows as selected while the field holds its
   name. Tapping one leaves the picture alone.
4. **Squabble currency**, defaulting to the home currency.
5. Tap **Squabble Up** (the white button at the bottom; a nod to the song).
   - Without a photo, it's a single document write, so it works offline.
   - With a photo, the photo is uploaded first, which needs a connection. Offline, the
     app says so before trying, and the user can remove the photo to create the squabble
     straight away.
   - Once it's created, a five-second sting plays (`squabble-created.caf`, the clip the user
     supplied, with a fade over its last 1.4 s so it doesn't end abruptly; Dec 16, 2026),
     through `SquabbleCreatedSoundPlayer`. It uses the ambient audio session, so it mixes with
     other audio and stays quiet when the phone is on silent. Only a successful create plays it.
   - The new squabble's page opens, and the **Add members** sheet ("Adding people") opens
     over it once, so people get added from the start (Dec 7, 2026). Closing it leaves the
     empty squabble with its invite link.
6. **Cancelling** (✕): an untouched sheet closes straight away, by ✕ or a swipe down. Once
   anything is entered, swiping no longer closes it (too easy to do by accident while
   typing or scrolling) and ✕ asks before discarding.

## Squabble pages

Laid out like Revolut's group pages (Nov 2026):

- **List** (`SquabbleListView`, the **Squabbles tab**, Dec 8, 2026; home's tile title and "See
  all" switch to it): a `+` in the bar that zooms the create sheet out of itself, and every squabble in one card, most recently active first. Each row has a 56 pt picture, the name and, on the right on the name's line, when it was last active (`ActivityDate`: the time today, the
  weekday within the last week, then the date, with the year only for earlier years).
  Under the name (`SquabbleRowSummary`, Nov 2026): the latest thing that happened ("You: …",
  "Anna: …", "Anna added “Dinner”", edited, deleted, "deleted a message"); before anything has,
  "Invite people to the squabble" while the user is alone, else "No messages yet. Say hello!".
  Laid out as in Revolut's lists (Nov 2026): the name, then the balance in white, then the
  message in the secondary colour; the date has a column of its own on the name's baseline, so
  no line runs under it (an amount on the message's right crowded long messages out).
  The balance is a sentence with the amount in its mood colour
  (`BalanceMood`): "You owe 30,00 €", "You're owed 355,00 €", or "Settled up" in the neutral
  (petrol) colour at exactly zero. "Settled up" only once the user paid or shares a bill that
  counts (`SquabbleGroup.isInvolved`, from `involvedIds`); before that, or with no bills, the
  line isn't there, so zero never reads as settling something that never was. Squabbles
  whose balances predate `involvedIds` count everyone once they have bills. When there are
  bills but none involves the user, the bar on the squabble's page says "You're not in any
  bills". A
  non-zero balance also tints the row (an inset rounded card fading from the left in the
  mood's colour) — an experiment that replaced a ring around the picture. Home's tile uses the
  same rows with a 48 pt picture. **Empty** (no open squabbles and no invitations): the
  thinking bird (`SquabblePlaceholder`), "No squabbles yet", and a white **Start a squabble**
  button opening the create sheet. Nothing shows before the first answer.
- **Last activity** is written by whoever acts, in the same batch as the message or bill and
  the `updatedAt` bump, so it shows offline at once and costs no extra read. It stores what
  happened (kind, uid, message or bill id, text or title capped at 120 characters), never a
  sentence, so each reader sees it in their own language. Bills and payments also carry their
  money as numbers (Dec 2, 2026: amount, currency, payer, and a bill's shares or a payment's
  receiver), so the row reads "You owe 12,00 € for “Dinner”", "You lent 15,00 € for “Taxi”",
  "You got 10,00 € from Anna" or "You paid 40,00 € to Anna", money first so a cut-off line still
  shows it; a bill the user isn't on says who paid how much ("Béla paid 7,40 € for “Coffee”").
  Older activity without money reads as before. Deleting the message it quotes rewrites it to "deleted a message" without bumping `updatedAt`; account deletion does the
  same for the user's. Reactions and joins don't count. Squabbles from before it existed
  show the placeholder until their next message or bill. Rules: only `updatedAt` (to now)
  and `lastActivity` (`by` = the caller, a known kind, these keys only, text ≤ 400, the money
  fields as numbers and a currency code).
- **Squabble** (`SquabbleView`): the name in the bar with the user's standing under it, the
  picture on the right of the bar, and the chat with its composer below (see [Chat](chat.md)).
  Before any message (membership lines don't count), the middle says "Your squabble is ready", with the invite link under
  it and a card of what to do next.
- **Info** (`SquabbleInfoView`, from the picture in the bar): see "Info page" below.

## Info page

**Built (Dec 3, 2026).** Laid out like Revolut's group settings (`SquabbleInfoView`), top to
bottom, in cards with `SquabbleMetrics.cornerRadius`; section titles are big and bold, as in
Revolut's, rather than the small uppercase headers elsewhere.

Laid out tight like Revolut's, with Revolut-sized text (rows in callout and footnote, not
body), section headers in the app's usual style (`SquabbleSectionHeader`), and each prompt
pointing at the row that asked for it.

- **Header:** the 88 pt picture, the name, the invite link. The name scrolls under the bar,
  and the bar's title fades in once it has passed.
- **Three tiles** in a row (icon over a one-line label, so all three line up):
  - **Invite** opens the system share sheet with the invite link and a line of text
    ("Join … on Squabble. Bring your wallet."). Until the link is known (never made, and
    offline) it opens the invite sheet instead, which can retry. Adding people by name or
    handle is on the members page (decided Dec 7, 2026: it was an **Add** tile for a day).
  - **Edit** opens a sheet for the name (presets as on creation) and the picture (photo or
    drawing, the same picker as creation). Any member can, as the rules already allow.
    A photo needs a connection, as at creation.
  - **Currency** shows the currency's flag over its code and opens the currency picker (the
    currencies with rates, with a close button). Picking one asks right there, over the open
    list, what will happen (bills converted again, or the books closed when there are
    payments); cancelling leaves the list open for another pick, confirming closes it and the
    change goes through `changeGroupCurrency` (see "Currency"). The prompt names the currency
  in full ("Switch to British Pound?") and its button is a red **Switch**. With payments and open
    balances the prompt says to settle up first instead. Needs a connection: offline, it
    says so instead of opening.
  - All three are disabled on an archived squabble.
- **Totals card**, as far below the tiles as one section is from the next, each line with a small green icon: **Total spent by the group** (every counted bill, in the squabble's
  currency) and **Total spent by you** (your own shares of them, not what you paid out).
  Settlements aren't spending and don't count. Both cover the current chapter. Kept by the
  balance functions (`totals` below), never added up on the device. Hidden for a squabble
  with bills whose totals the server hasn't counted yet, rather than showing a wrong zero.
  Squabbles from before totals were backfilled once (Dec 4, 2026, by a temporary scheduled
  function, since deleted), so this is only a fallback.
- **Transactions**, only once there are bills or payments: the latest three of either,
  newest first, as rows with an icon or the payer's avatar, the title ("Dinner", "Anna paid
  you"), the time and the user's part ("You lent 12,00 €", "You owe 4,00 €"), and the amount
  on the right, on the same line as the title (as in Revolut's). No colours for lent or owed:
  they clashed with the balance-tinted backdrop (tried Dec 2026). A bill or payment opens its
  details sheet. Read with two `limit(10)` listeners while the page is open (deleted ones
  come back too), merged on the device. With more than three, **See all** closes the card
  and pushes **Transactions**: every bill and payment grouped by day ("Today", "Yesterday",
  the weekday, then the date), with the time on each row, 50 at a time as the end scrolls
  into view. Only what's newer than both lists' oldest is shown, so a page boundary never
  shows them out of order.
- **Members · N**, the first five, then **See all**, which opens the rest in the same card
  (however many); with each row's standing under the name: "Owes 12,00 €", "Is owed
  30,00 €", "Settled up" with a check badge on the avatar (only once they're involved, as on
  the list rows), and "You" in place of the user's name. A member with a balance has a
  chevron: tapping the row expands who they pay or who pays them, from `SettleUpPlan`, as
  indented rows like Revolut's: a corner arrow, the other person's avatar and name, and
  their side ("Owes 14,00 €", "Is owed 14,00 €"). Several can be open at once; the rows are
  uncovered in place from the top as the card grows, fully opaque (a slide-and-fade showed
  them see-through behind the row above). A payment to the user gets a **Remind** button,
  which posts the same escalating reminder as the settle-up sheet's (level from the latest
  20 reminders; offline it starts polite) and says "Nudge sent". A payment the user owes
  gets **Settle up**, opening the settle-up sheet with that payment picked; marking it paid
  records the payment and stamps "SETTLED" at zero, as from the chat.
  **Manage**, a green link on the right of the header, pushes the members page ("Members
  page"). Open invitations show there, not here.
- **Settings card:**
  - **Pin to favourites** / **Unpin from favourites** (see "Pinning").
  - **Reset invite link** (creator only, with a confirmation; calls `resetInvite`).
  - **Report an issue** (see "Reporting a squabble"); no chevron, since it opens a sheet.
- **Last card, in red, each row with an icon on a faint red disc:** **Leave squabble**; for
  the creator also **Archive squabble** (or **Reopen squabble** once archived, in white) and
  **Delete squabble**. See "Leaving, archiving,
  deleting".

### Pinning

- Per user and private: `users/{uid}/private/preferences.pinnedGroupIds` (≤ 50 ids). It
  roams with the account and is wiped with it.
- Only the full list shows pins (decided Dec 2026): a **Pinned** section at the top, then the
  rest, each most recently active first. Long-pressing an open squabble there gives a menu
  with **Pin to favourites** / **Unpin from favourites**; home's tile has no menu. Home's tile stays the 3 most recently active.
- **Search** (Dec 8, 2026): a glass "Search" pill in the full list's bar in place of a title,
  from the edge to the filter and `+` (`ToolbarSearchField`). Tapping it swaps both for a ✕, the hint
  becomes "Squabble name", and the results show over the page (`SearchResultsLayer`, as on
  People): one card of everything still going by activity, invitations included, narrowed by
  name, ignoring case and accents (`SquabbleSearch`). Nothing found shows the thinking bird with a
  magnifying glass: "No squabble by that name", "Peaceful, for once. Enjoy it while it lasts."
- **Filter** (Dec 9, 2026): a filter button between the search pill and the `+`, each in its
  own glass (`ToolbarSpacer`) (`BalanceFilterMenu`, as on People): **All**, **Unsettled**, **You owe**, **Owed to you**, by the
  user's balance in each squabble. It narrows both cards; invitations, which have no balance,
  show under All only. Choices with nothing are disabled, and a filter left with nothing falls
  back to All.
- A pin to a squabble the user is no longer in is ignored, and dropped the next time the
  pins are written.

### Reporting a squabble

App Review 1.2 again, for an abusive name or picture, and a way to flag wrong numbers.
**Report an issue** opens the chat's report sheet with **Calculation error or bug**
(`technical`, squabbles only) first, then the same reasons as a message, and writes a
`reports` document without a message: `{ groupId, name, image, reason, note?, reportedBy,
createdAt }`, the name and picture copied so the report survives a later edit. Same toast,
same rules (members of that squabble, as themselves, create-only).

For **Calculation error or bug** and **Something else** (message reports too), a field
under the reasons takes an optional note: trimmed, at most 500 characters, stored as
`note` only when not empty. The rules allow `note` only with those two reasons.

### Leaving, archiving, deleting

- **Leave:** only when the user's balance is exactly zero; otherwise an alert says to settle
  up first, without listing the debts (the members card shows them). Not offered while
  archived. Confirmed first, naming who takes over for the creator. One write: the uid leaves
  `memberIds`, `members[uid].leftAt` is set and, for the creator, `createdBy` passes on
  ("Creator succession"). The last member leaving deletes the squabble instead. The page
  pops back to wherever the squabble was opened from (home, the Squabbles tab or a person's page).
- **Archive** (creator): confirmed first; the prompt says its balances drop out of everyone's total, without
  listing them, and that the squabble moves to the account page. Sets
  `archivedAt`; the composer gives way to an "Archived" note, the tiles are disabled, and
  **Reopen** clears it. Archived squabbles are out of home's tile and the full list, which
  stay the squabbles still going (decided Dec 6, 2026): the account page has an **Archived
  squabbles** row, with their count, while there are any, pushing a list of them
  (`ArchivedSquabblesView`). Their balances don't count on home (Dec 8, 2026).
- **Delete** (creator): confirmed first; with balances open, the prompt adds one line saying
  they go too (no list: it read badly in a prompt). The app deletes the
  group document (offline too); `deleteGroupData`, a Firestore delete trigger with retries
  on, then deletes its messages, bills, settlements and reminders, its photo, and its
  `invites/{code}` (decided Dec 2026 over a callable, which would need a connection).
  Reports about it stay.

## Members page

**Built Dec 7, 2026** (`SquabbleMembersView`, after Revolut's). Pushed from **Manage** on the
info page: a large "Members" title, **+** in the bar (zooms the add-members sheet out of
itself; not while archived), then one card of every current member: avatar, name ("You" for the user), the
"Started it" tag on the creator, the handle. On the right:

- **The user's own row:** a leave button (door icon). Same rules and prompt as **Leave
  squabble** on the info page ("Leaving, archiving, deleting").
- **Everyone else's, for the creator only:** a remove button (bin icon). Someone who still owes
  or is owed gets the "Not so fast" alert instead; otherwise a confirmation ("Remove Anna from
  …?": the squabble leaves their list, their bills stay, they can be added back), then the
  **`removeMember`** callable. Needs a connection.
- No buttons on an archived squabble.

Below, an **Invited** card lists open invitations, dimmed, with "Invited, thinking about it".
Whoever sent an invitation, and the creator, get a withdraw button (✕) on it: a confirmation,
then the **`withdrawInvitation`** callable, which deletes `users/{uid}/invitations/{gid}` and
`invited.{uid}` together (needs a connection; refused while archived; one already answered
or withdrawn is a no-op). It disappears from their home; they can be invited again.

**`removeMember`** (creator only) does what leaving does, for someone else: the uid leaves
`memberIds` and their entry gets `leftAt`. It refuses anyone but the creator, removing
yourself (that's leaving), an archived squabble, and a member whose balance isn't zero (the
server checks this, unlike leaving). Removing someone already gone does nothing. A function
rather than a rule: a rule can't tell which member's entry it should check. They stay on
People lists, so adding them back puts them straight in.

## Adding people

**Built Dec 6, 2026; laid out like Revolut's since Dec 7.** **+** on the members page opens
`AddMembersSheet`, zoomed out of the **+** on the dark `backdropDeep` sheet background: a
large "Add members" title (it collapses into the bar, centred, on scroll), "Invite anyone,
even if they're not on Squabble yet" under it as content rather than a bar subtitle, a glass
search field (`SquabbleSearchField`, "Name or @handle"), then sections with the app's
`SquabbleSectionHeader`:

- **Share with anyone** (hidden while searching): round **Show QR** (the invite sheet),
  **Copy link** and **Share** (the system share sheet) buttons. Copy and Share wait for the
  link.
- **An exact handle lookup** when the search is a valid handle nobody on the list has.
- **Your People list** ([People](people.md)), current members left out, filtered by the
  search (`PeopleSearch`).

Tapping a person calls the **`addMember`** callable (needs a connection; the sheet says so
offline). The adder can't write someone else's entry (only their own) or read their payment
details, so the server does it:

- **On the adder's People list:** added straight in, with an entry built like `joinGroup`'s
  (profile copied, `joinedAt` now, payment details into `payments/`). An open invitation for them goes.
- **Not on it:** an **invitation**: `users/{uid}/invitations/{gid}` for them, holding a copy
  of the squabble's name and picture (they can't read the group) and the inviter's name and
  avatar, and `invited.{uid}` on the group so members see who's pending. Inviting again is a
  no-op.
- Refused: the adder isn't a current member, the squabble is archived, it's full (members
  and open invitations together are at most 50), or the person has no profile.
- Rows show **Added** or **Invited** once done; open invitations show at the end of the info
  page's member list as "Invited".

**Where invitations show** (Dec 7, 2026; like a chat app's message requests):

- **Home's Invitations tile**, above the squabbles, while there are any, laid out like the
  squabbles tile: the newest three, with a chevron by the title and "See all" pushing the
  invitations page. Home's own squabbles tile leaves them out, so nothing shows twice.
- **The invitations page** (`SquabbleInvitationsView`): every open invitation, newest first, on
  a muted purple backdrop (`QuietBackdrop(tone: .invitations)`). A row opens the invitation, as
  on home. **Select** turns the rows into checkboxes (with Select all / Deselect all, each its own
  toolbar item so the bar morphs between them), and Decline and Join at the bottom answer all the selected
  ones: joining calls `acceptInvitation` for each in turn, as it needs the server, and any that
  fail (deleted, full, offline) stay selected and are listed in an alert; declining asks first
  ("Decline 3 invitations?") and then goes through the cache, offline too. Once none are left
  (answered here, or joined from an invitation's own page and come back) the page stays, with a
  "No invitations" empty state (the shared `SquabblePlaceholder`) and selection mode closed, rather than popping itself: going
  back to it and then jumping home felt broken.
- **The full squabbles list**, among the squabbles, in time order: an invitation sorts by
  when it arrived (`invitedAt`), a squabble by its last activity, so a new one lands near the
  top and one left unanswered sinks. Pinned stays above it all, and an invitation can't be
  pinned.
- **The row** (`SquabbleInvitationRow`): the picture with an envelope badge, the name, "Zoli
  wants you in", and when it arrived on the right. One line each, no buttons. In the full list
  it also sits on a dashed outline where a squabble's row has its balance tint, the same shape
  and fading out to the right the same way, so it reads as not joined yet among the squabbles.
  Home's Invitations tile has no outline: everything on it is an invitation.

**Opening an invitation: a read-only look inside** (Dec 7, 2026, after Messenger's message
requests). The row pushes the squabble's own page (`SquabbleView`), with the chat history, bills
and payments, but nothing can be done in it: no tapping or long-pressing entries, no swiping to
reply, and the picture in the bar doesn't open the info page. The bar's subtitle says who
invited them. In place of the composer: **Decline** and **Join** side by side. Joining turns
the same page into the normal squabble, with no new push. Unlike Messenger, writing a message
doesn't join.

- **Invited people can read the squabble** (rules: `memberIds` or a key of `invited`), its
  messages, bills, settlements and reminders, and write nothing. Decided Dec 7, 2026, reversing
  the earlier "invitation only" page. Not the members' payment details: those moved out of the
  group document the same day so this look inside doesn't show them ("Payment details in a
  squabble").
- The page listens to the group document itself while open (the "my groups" query is by
  `memberIds`). When the invitation goes (withdrawn, or declined on another device) the
  rules stop the reads and the page says "This invitation is gone".
- **While it loads** (Dec 8, 2026) the page is never blank: the bar shows the name, who invited
  them and the picture from the invitation itself, the chat's hopping bird stands in the middle,
  and Decline and Join are already there. The bar is one toolbar for the whole page, fed by the
  invitation until the squabble arrives: given separately by the loading view and the chat, its
  items were dropped on the swap mid-push and faded in after it, so the name and picture showed
  late. (A `Group` would not do: it hands its modifiers to each branch.) Only the server's answer can say the squabble is gone:
  offline, the cache has nothing (it was never read), so the bird stays, and after a while says
  the server can't be reached, as the chat does; the squabble appears once it gets through.
  Before, the cache's empty answer showed "This invitation is gone" after a dark wait.
- **An empty squabble** shows what members see, "This squabble is ready" over the same invite
  link and card of what to do next, but the link can't be tapped (it was a bare "Nothing's
  happened in here yet", too bland).
- **Joining animates in place:** Decline and Join blur into the composer, and the bar's "Zoli
  wants you in" cross-fades into the user's standing.

- **Join** calls **`acceptInvitation`** (needs a connection), which adds them as `joinGroup`
  does and deletes the invitation, then opens the squabble. Refused when archived or full;
  an invitation whose squabble is gone is deleted and says so.
- **Decline** deletes the invitation document, which works offline, and goes back.
- Every step shows in the squabble's chat as a membership line ([Chat](chat.md#membership-lines)):
  invited, joined, declined, withdrawn.
- **`invitationGone`**, a delete trigger on `users/{uid}/invitations/{gid}`, takes
  `invited.{uid}` off the group, however the invitation went (accepted, declined, the
  account deleted).
- The squabble's copy on an invitation isn't kept current: a rename after inviting shows
  the old name until they join. Accepted as minor.
- Deleting a squabble (`deleteGroupData`) deletes its open invitations.
- **Withdrawing** an invitation: on the members page (above).
- **Not yet:** a push to the invited person (waits for
  Firebase Messaging): they see it next time they open the app.

## Picture

- Stored on the group as `image`: `{kind: artwork, artwork, background}` or
  `{kind: photo, path, url}`. Squabbles made before drawings (Nov 2026) have
  `{kind: emoji, emoji, color}`, which is still shown but no longer offered or allowed by
  the rules.
- **Drawings replaced emojis** (Nov 2026). The backgrounds are a palette of their own,
  gradients rather than the avatar colours, so a squabble never looks like a person.
  Drawings ship as transparent 600 px PNGs in `Assets.xcassets/SquabbleArt`, framed to
  fill the disc with the figures running off its bottom, and only the id is stored.
  Framing: the figures are cropped from whatever space the source has around them and
  scaled to about 1.15–1.3× the disc's width (whichever puts the heads at a similar size
  to the others), with their base 4% below the disc so it never shows as a line. Ids are
  shape-checked by the rules, and an app that doesn't know one shows the first drawing on
  the stored background, so new drawings need no rules deploy. Never rename an id.
- **Always shown as a circle** (`SquabbleImageView`): on home's row, on the squabble
  page, and on the create sheet. What you see when choosing is exactly what everyone
  gets.
- Groups saved without an `image`, or with one this app can't read, show the first
  drawing on `SquabbleBackground.default(for: groupID)`.
- **Photos live at `groupImages/{uploader uid}/{random}.jpg`.** They're filed by
  uploader, not by squabble, so the Storage rules can check ownership without reading
  Firestore, and the upload can happen before the squabble exists.
  - A photo belongs to the squabble: deleting the uploader's account leaves it.
  - Deleting the squabble deletes it (done in `deleteUserData` when a squabble is left
    empty; the same goes for squabble deletion once that exists).

## Joining with an invite link

- **One link per squabble**, `https://<our domain>/join/<inviteCode>`. Any member can
  share it (share sheet or QR code). It keeps working until the creator **resets** it,
  which generates a new code and kills the old link.
- `inviteCode` is a random, unguessable string (at least 128 bits).
- **Universal links** use **Firebase Hosting on `squabble-club.web.app`**
  (Nov 2026: a second free site in the project, nicer than the default
  `squabble-9c1df.web.app`, which is still served so early links keep working; Firebase Dynamic Links is shut down). Hosting serves
  `apple-app-site-association` for `/join/*` and a small "get the app" page for people
  without it. Moving to a custom domain later means keeping a redirect for old links.

**Sharing** (Nov 2026, like Revolut's): under the name on the info page, and under the title
on the empty squabble page, sits the **shortened link with a QR symbol**
(`https://squabble-club.web.app/…kPIR`). Tapping either opens the **invite sheet**: a QR code
of the link (the squabble's picture in its centre, so the code uses high error correction),
the squabble's name, a line on what the link does, and a white **Share link** button. The QR
code is drawn on the device (Core Image), so it works offline once the squabble has a code.
Without a code (offline before one exists) it says **Invite people** and the sheet can
retry. A blurred overlay was tried instead of the sheet and dropped.

**Resetting** (the creator's way to shut out a link that got to the wrong people; people
already in stay in) works on the server but has no button yet: it moves to the squabble's
settings.

- **Made at creation** (Nov 2026): the `createInviteForNewGroup` trigger makes the code when the
  squabble reaches the server, so the link is normally there before anyone looks. Not a call
  from the app: that would race the squabble's own write. Squabbles without one (older ones,
  or opened before the trigger ran) still get it from `createInvite` when a page shows the link.
- `inviteCode` is minted by the server, never by the app, so the rules never have to vouch for it. It's stored on
  the group (members see it offline from then on) and in `invites/{code}` → `groupId`,
  which only the functions read. `resetInvite` (creator only) replaces both.

**Flow:**

1. The recipient opens the link. Without the app they land on the "get the app" page;
   once installed they open the link again. Opened before signing in, the code waits
   (`InviteInbox`) through sign-in and onboarding, and shows once home is up (after the
   membership welcome).
2. The app shows the squabble's picture, name and member count (`previewInvite`), and the
   user taps **Join the squabble**. Someone already in gets **Open squabble**.
3. The app calls the **`joinGroup` callable function** with the code. It:
   - finds the group by `inviteCode`
   - refuses if the code is unknown/reset, the group is archived, or it already has
     50 members
   - otherwise adds the caller to `memberIds` and copies their profile into `members[uid]`,
     with the server's `joinedAt`, and their payment details into `payments/{uid}`, and bumps
     `updatedAt`
   - does nothing if the caller is already a member
4. Joining needs a connection. The app opens the squabble once home's listener has it.

Showing the name before joining also needs the server, since a non-member can't read
the group. The same function can answer a "preview" call with only the name and member
count.

## Currency

**Decided Nov 2026** (replaces converting at current rates): the group's `currency` is the
one its balances are kept and settled in. Each bill keeps its original currency and
amounts, plus a conversion frozen at the rate of its own day (see
[Bills](bills.md#exchange-rates)).

Any member of an open squabble can change the currency. It goes through a callable
function, `changeGroupCurrency`, and needs a connection:

- **No settlements in the current chapter:** every bill in it is reconverted **from its
  original amount** at its own `rateDate`, and the balances are recomputed. Changing back
  restores the earlier numbers exactly. If any bill can't be converted, nothing changes.
- **With settlements:** allowed only while **every balance is exactly zero**. Reconverting
  would use different rates for a debt and its payment and reopen it. Instead the chapter
  is **closed**: its bills and settlements keep their old currency and become read-only
  history, and a new `chapter` starts at zero in the new currency. Otherwise the app says
  who still has to settle.

Rules around it:

- The function does it all in one step as far as members can see: it refuses to start
  while any bill is still converting, and a bill written during the change is frozen in
  the new currency afterwards.
- Closing a chapter stamps `chapter` on every bill and settlement in it (in the same
  transaction); an entry without one belongs to the current chapter. So one made offline
  before the change lands in the new chapter rather than being lost, and an offline edit to
  a closed chapter is refused by the rules. The app hides edit and delete on closed entries.
- `updateBalances` retries when the currency changed between fetching a bill's rate and its
  transaction, so the bill is frozen in the new currency.
- Entries in a closed chapter can't be edited or deleted: that would move balances that
  are no longer kept.
- "Settled" everywhere (leaving, removing) means a zero balance in the current chapter;
  closed chapters are zero by definition.

## Rules

**Deployed:** read, create, updating your own entry (Nov 2026); renaming and the picture,
leaving, archiving and reopening, deleting, and closed chapters (Dec 3, 2026); invitations
and People lists (Dec 6, 2026). Removing others and withdrawing invitations go through `removeMember` and
`withdrawInvitation` (Dec 7, 2026), not rules.

- At creation, the picture is shape-checked: a drawing id of the right shape on a known
  background,
  and a photo's path must be in the creator's own `groupImages/` folder.
- At creation, the rules check the shape of the creator's own entry only. Rules can't
  loop over the other entries; those are copies of public profiles, written by the
  creator, which the members then overwrite themselves.

- **Read** the group and its subcollections: uids in `memberIds`, and people with an open
  invitation (a key of `invited`), who can't write anything.
- **Create:** `createdBy == auth.uid`, the creator is in `memberIds`, and there are at
  most 50 members.
- **Update by a member** (not allowed while `archivedAt` is set):
  - edit their own `members[uid]` entry
  - remove themselves (the app checks they're settled): out of `memberIds`, their entry
    kept with `leftAt` set to now and nothing else changed; a creator leaving hands
    `createdBy` to someone who stays
  - rename the group or change its picture (a new photo must be in the caller's own
    `groupImages/` folder; its currency changes only through `changeGroupCurrency`)
- **Creator only:** set (to now) or clear `archivedAt`, also while archived; reset
  `inviteCode`; and delete the group, archived or not. Removing others is the
  `removeMember` function's, not a rule's. The last member
  may delete it too, by leaving.
- **No `inviteCode` reads for non-members.** Joining only happens through `joinGroup`,
  which runs as the Admin SDK, so the rules never let a non-member write.
- **Adding others goes through `addMember` and `acceptInvitation`**, never a member's
  write: the rules don't allow adding uids, and `invited` is written by functions only.
- **Invitations:** the owner reads and deletes `users/{uid}/invitations/*`; nobody writes
  them from the app.

## Creator succession

When the creator leaves or deletes their account, `createdBy` moves to the remaining
member with the earliest `joinedAt`:

- **Leaving:** the app makes this change in the same write that removes the creator.
- **Account deletion:** `deleteUserData` makes it.

If no members remain, the group is deleted.

## Account deletion

`deleteUserData` must also, for every group whose `memberIds` contains the uid:

- remove the uid from `memberIds`
- replace `members[uid]` with `{ deleted: true }`
- hand `createdBy` on if the user was the creator (see "Creator succession" above)
- strip their name and avatar from invitations they sent that are still open

The Cloud Function runs with admin rights, so the security rules don't constrain it.
Before deletion, the app shows the user's open balances as a warning (see
[Sign-in](auth.md#deleting-the-account)).

## Open questions

None at the product level. Links last until the creator resets them (Nov 2026), unlike
Revolut's 72 hours: a squabble's link is shared in a group chat once and reused.
