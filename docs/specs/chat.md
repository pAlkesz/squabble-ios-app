# Squabble chat

**Status:** Partly built (Nov 2026). Built: text messages, day headers, runs, replies,
reactions, copy, delete, report, the composer, paging, rules and account-deletion cleanup.
Bill and payment entries, their details sheets, reactions and replies on them, Add a bill,
Settle up ([Settling up](settlements.md)), and the standing in the bar, and membership lines
(Dec 7, 2026).

## Summary

Every squabble's page is a **chat timeline**, like Revolut's group page: messages from
members, and every bill, settlement and membership event as an entry in the same stream,
newest at the bottom. The composer sits at the bottom.

## Timeline

- **Entries, oldest at the top:** text messages, GIFs, bills, settlements, and system
  lines ("Anna joined", "Pál started the squabble"). Day separators ("Today", "Tue",
  "Sep 30") break it up.
- **Own messages on the right**, others on the left with the author's avatar; consecutive
  entries from one author (messages and the bills and payments they added, same day, at most 5 minutes
  apart) group together into a run: the avatar and a curled tail (`ChatBubbleShape`, as in
  Revolut's chat) on the last bubble only, the name on the first message, and again on a
  message right after a bill, since the card doesn't say who added it. A deleted bill or
  payment breaks a run (Nov 2026).
- **Bill entries** are cards (`BillBubble` in a `ChatCardRow`), on the right when the user added them: a pill with
  the user's side of it ("You owe Anna", "You lent", "You're not in this one"), that amount
  large, "<payer> paid <total> · <title>", the avatars of everyone sharing it (24 pt, at most
  five circles: past five, four and a "+N" for the rest), and the time. Padded like a
  message bubble: 12 pt across, 8 pt top and bottom, as measured on Revolut's;
  the chip sits 8 pt from the corner, like theirs (`ChatBubble.contentInsets`).
  A deleted bill looks like a deleted message (Dec 1, 2026): a bubble on its adder's side with
  "You deleted “Dinner”" in quiet italics and the time; no menu, swipe or details.
- **A reply to a bill** shows the whole bill bubble, faded, as its quote, overlapped by the reply exactly like a
  text quote and, like one, without its time (while the bill is
  loaded; otherwise, and in the composer's banner, its title and total, "Dinner · 25,00 €"), by
  whoever added it; tapping the quote scrolls to the bill. A bill card takes taps through a
  button, with the long press alongside: a tap gesture there made the scroll view wait on it
  through the reply swipe, and scrolls that began on a bill stalled (Dec 1, 2026).
- **Delete confirmation** points at the message's bubble: the dialog sits on the bubble itself.
- **Settlement entries** (Dec 2, 2026): a "Marked as paid" pill with a green tick, the amount
  large, "You paid Béla" / "Anna paid you" / "Anna paid Béla", and the time; in runs with
  messages and bills, like a bill card. Details in [Settling up](settlements.md).
- **Empty:** the ready state ("Your squabble is ready", the invite link, next steps).
  Membership lines alone count as empty (Dec 8, 2026): a new squabble's lone "Zoli started the
  squabble" (and an invitation's "invited" line) gave way to the ready state, so they're held back
  until something is posted, then show in their place in the timeline.
- The bar shows the name and, under it, the user's standing ("You're settled up", "You
  owe 12 €", "You're owed 30 €").

### Membership lines

**Built Dec 7, 2026.** Small centred lines between the bubbles, with a symbol, written by the
Cloud Functions that make the change (never the app), in each reader's language:

| Event | Written by | Line |
| --- | --- | --- |
| `invited` | `addMember`, someone not on the adder's People list | "Emma invited Zoli Stranger" |
| `added` | `addMember`, someone on it; or `setUpNewGroup`, for the person a squabble was made with from their page | "Emma added Anna Example" |
| `joined` | `acceptInvitation`, `joinGroup` (link) | "Zoli Stranger joined" |
| `declined` | `invitationGone`, when the invitation went unanswered | "Zoli Stranger passed. Their loss." |
| `withdrawn` | `withdrawInvitation` | "Emma took back Zoli Stranger's invitation" |
| `removed` | `removeMember` | "Emma showed Anna Example the door" |
| `started` | `setUpNewGroup`, when the app's new squabble reaches the server; dated with it, so it's the first line | "Emma started the squabble. Someone had to." |
| `left` | `membersLeft`, a trigger: leaving is the app's own write (it works offline) | "Béla Example left. Right before the bill, probably." |
| `objection` | `objectToBill`; carries `duelId`, and its text follows the duel's state ([Games](games.md#where-it-shows-on-the-bill-and-one-quiet-line)) | "Anna challenged “Dinner”. The bill held." (a challenge; the stored kind keeps its old name) |

- "You" stands in for the reader ("You invited…", "Emma invited you").
- Stored in `messages` as `kind: event` with `event`, `authorId` (who did it), `subjectId` and
  `subjectName` (a copy: someone invited but never a member has no entry to read a name from).
  `deleteUserData` blanks `subjectName` on the lines about a deleted account (a collection-group
  query on `subjectId`), which then read "Someone".
- They don't change `lastActivity`, take no reactions or replies, and break runs like a
  deleted bill does. An app that doesn't know an event skips the line.
- `membersLeft` tells leaving from removal by the entry: leaving sets only `leftAt`,
  `removeMember` also `removedBy` (and writes its own line); a deleted account sets neither. Its
  line id comes from the event, so a retry doesn't write a second one. The last one out deletes
  the squabble, so there's no line.

## Interactions

- **Long press on a message:** `ChatMessageMenu`, our own rather than the system context
  menu, which can't hold a large, separate emoji bar (Nov 2026). The page blurs; the message
  stays where it was (moved only as far as it takes to fit): the menu draws an exact copy of
  it, name, tail and reaction pill included, never faded or scaled, and the original is hidden
  in the list meanwhile, so only one is ever visible; on closing the original comes back first, under
  the copy, and the menu goes a moment later, so no frame shows neither (the blur covers the bar and the composer,
  so the original itself can't sit above it). When the menu needs room, the copy glides from
  the original to where it fits and back onto wherever the original is when it closes, a large reaction bar sits above it
  (❤️ 😂 😮 😢 🙄 👍, yours highlighted, and a **+** that opens `EmojiPickerSheet`: every
  emoji in Unicode's groups, no skin tones, searchable by English name, from the bundled
  `Emoji.json` generated from Unicode's emoji-test.txt; the emoji keyboard was tried first and
  dropped for a sheet) and the actions below it, laid out like an iOS menu (symbol first, no dividers): **Reply**,
  **Copy** (once the menu has closed, a "Copied to clipboard" toast on glass floats up above
  the composer for two seconds and is announced to VoiceOver; `SquabbleToast`), **Delete** (own messages, confirmed: "Message deleted" stays in place) or
  **Report** (others' messages: opens `ChatReportSheet`, below). The bar and the actions are separate pieces of
  Liquid Glass, and grow out of the message's edge as they fade in, shrinking back into it
  before whatever was chosen happens (Reduce Motion: fades only). Tapping outside closes it; VoiceOver reaches it
  through a "React or reply" action. **On a bill** (Dec 1, 2026) the same menu lifts its card,
  with the reactions and **Reply** only: deleting and editing are on its details. A tap still
  opens the details.
  - **Nothing under it moves** (Dec 1, 2026): the page's keep-the-reading-position correction
    is off while the menu is open or opening. The lazy list measured an estimated row (often
    below the screen) just as the menu opened, the correction scrolled by that much, and the cover
    then slid up from below with the copy out of place, so the menu looked different each time.
  - **With the keyboard up** (Dec 2026): opening the menu puts the keyboard away, but the page
    holds its bottom where it was (ignoring the keyboard, padded by the room it took, measured
    against the inset last seen while not typing), so the pressed message doesn't move. Cancelling
    brings the keyboard back into that room (so do Reply and Try again); after any other action it
    stays away and the room closes, animated, once the menu has gone. The page puts the keyboard
    away itself rather than letting the menu do it, or UIKit hands focus back to the field when the
    menu closes. A tap that opens a refused message's menu comes only once it's sure it isn't a
    long press, after the page's tap-to-dismiss has already sent the keyboard off, so the page
    remembers the keyboard as it was at that tap. Without the keyboard nothing is held.
- **Tap a bill or settlement:** a full-height sheet with its details, laid out like Revolut's
  (Dec 1, 2026; refs `design/local/revolut/47`–`49`), on the bill form's dark background: the
  total large, the title and the day and time smaller, the bill icon with the payer's avatar
  on its corner; white **Delete** and **Edit** chips (any member, any time, per
  [Bills](bills.md)); a "People in split · N" section title like the info page's, then the payer
  first, then you, each with their part and what it means for you ("You're owed" in green,
  "You owe Anna" in red, others' quiet). No "added by"/"edited by" lines: the chat already
  says. **Edit** pushes the bill form inside the sheet (refs `46`), with the pad up and a back
  button that asks before discarding changes; saving comes back to the details.
- **Something new at the end** (a message, a bill, the line saying you joined) fades in while
  the rows above make way, rather than appearing in one frame. Only once the chat is live:
  catching up from the cache isn't news, and older pages land at the top.
- **Tap a message:** nothing.
- **Reactions:** on messages and bills alike (a bill's in its own `reactions` map, which an
  edit never touches); one emoji per person per entry; choosing your own again in the long-press
  menu removes it, once the menu has closed (so the copy still matches the message). A pill
  coming or going pops in, and the rows around it make room smoothly; the animation sits on
  the scroll view, so the shift the bottom-pinned list makes above a growing row is animated too. Message times are `.caption`, bills' too. Shown as one dark pill (`ReactionChip`, opaque so it reads over the
  bubble) on the bubble's bottom-right corner whoever wrote it, as in Messenger: the three
  most common emoji, then the total when there's more than one, overlapping only the
  bubble's bottom padding, with the same faint ring whoever reacted. The room it needs (just its overhang, so the gap
  under a pill matches the gap between bubbles) is left below the row, so the author's avatar stays level with the bubble. Tapping the pill opens
  `ChatReactionsSheet`: who reacted with what, yours first, and tapping yours takes it back
  (Nov 2026).
- **Replies** quote the original (author and up to 120 characters), laid out like Messenger's
  (Nov 2026, `ChatReplyHeader`): above the reply a "↩ Anna replied to Béla" line ("You
  replied to …", "… replied to you", "… replied to themselves", "You replied to yourself"),
  then the quote as a faded bubble the reply overlaps; the reply keeps its usual colour, cutting
  the quote away beneath it, and doesn't repeat the author's name inside, as the line says it.
  The user's own bubbles are a brighter white than everyone else's (`ChatBubble.fill`), and a quote
  has no fill at all, only a faint outline (Dec 2, 2026), so it can't pass for someone's message;
  three fills alone were still too close. Considered and not chosen: green own bubbles.
  Tapping the quote scrolls to the original if it's loaded. A reply being written shows above the field with a ✕
  ("Replying to Anna", or "Replying to yourself"), fading and sliding in and out as it comes and goes, the list moving with it.
- **Swipe to reply** (Nov 2026): swiping a message towards the middle of the screen, as in
  Messenger (others' to the right, your own to the left), slides the row with the finger and
  grows a reply arrow in the gap; past 60 pt the arrow fills and the phone ticks, beyond it the
  row drags with resistance, and letting go there starts a reply exactly like the menu's
  **Reply** (keyboard up). Then, or short of it, the row springs back. Bills too (Dec 1, 2026),
  not deleted ones or deleted messages; also a "Reply" VoiceOver action. It's a UIKit pan
  (`ReplySwipeGesture`, a `UIGestureRecognizerRepresentable`) that only begins on a mostly
  sideways swipe the right way, and the scroll view and iOS 26's swipe back from anywhere wait
  for it to fail; a SwiftUI `DragGesture` would take vertical scrolls too. A swipe from the
  screen's edge (where the finger went down, within 24 pt) is left to the system's back
  gesture, as is a right swipe on your own messages or between rows.

## Decisions

- **Settle up goes at the right of the composer** (Nov 2026, planned with settlements): a
  small labelled button, shown only when there's something to settle and hidden while
  typing, so Send has the space. The flow is in [Settling up](settlements.md).
- **Add a bill lives in the composer** (Nov 2026; on the left, leaving the right free for a
  future Settle up shortcut): a button at the left of the message
  field, like iMessage's `+`. Revolut stacks a full-width button above the field, which
  doubles the bottom bar; the bar at the top is the hardest place to reach for the app's
  main action.
- **The bill form is a sheet, not a pushed page** (Nov 2026): a bill is a draft with Cancel
  and Save, which a back swipe would lose. Its further pages (split, currency, who paid) are
  pushed inside the sheet's own stack, never a sheet on a sheet. The chat behind stays still:
  it doesn't follow the sheet's keyboard, and if the composer had the keyboard, it gets it
  back when the sheet goes.
- **No GIFs in v1** (Nov 2026). Emoji come with the system keyboard. GIFs (GIPHY's API,
  no SDK) can come later.
- **No push notifications in v1** (Nov 2026). They need Firebase Cloud Messaging and an
  APNs key; they'll come once, for messages and reminders together.

## Composer

- A text field ("Type a message…") with the system keyboard, emoji included, and the
  **Add a bill** button at its left.
- Messages are trimmed and capped at 2,000 characters; the field grows to five lines and
  the send button appears once there's text.
- Sending is a fire-and-forget write: the message shows straight away, marked "not sent
  yet" while `hasPendingWrites` (offline). Offline isn't a failure: Firestore keeps the write,
  across launches too, and sends it once it can, so there's no timeout.
- **A message the server refuses** (Dec 2026; the rules, say) is taken back out of Firestore's
  cache, so the app keeps its own copy (`ChatMessage.isFailed`) in the timeline where it was
  written. `ChatOutbox`, app-wide, holds each of the user's messages from sending until the
  server has it (its copy wins over the cache's, so a refusal never blinks the row out and back),
  and keeps refused ones after the squabble's page closes, though not after the app quits. It shows with "Not sent. Tap to try again." under it in red, fading and dropping in as the
  refusal comes back (not when the row is merely drawn again). The bubble and that line are one
  item (4 pt apart, with 10 pt below before the next message): tapping or long-pressing either
  opens the long-press menu without the reaction bar, its actions just **Try again** (same id,
  so it can't arrive twice) and **Delete** (unconfirmed: nobody saw it). While it's tried again
  the line reads "Sending…", so the row keeps its height; it goes once the server has it. A last message that fails scrolls its line into view. No reply swipe on it. A refusal that comes after the page has closed is only logged.

### Waiting on you

**Built** (Dec 18, 2026; `WaitingOnYou`, `WaitingOnYouBar`). Things in a squabble that wait on the reader can sit far up the chat,
where nobody scrolls. Rather than moving them down (that would rewrite the timeline's history,
change a bill's date and break paging), a bar above the composer points at them, for the reader
only. One bar for every feature, so they don't each grow their own banner.

- **What it lists**, for the reader only:
  - A challenge duel where it's their move: the payer who hasn't played ("Anna challenges
    “Dinner” · Your move"), or a challenger with questions left ("Finish your challenge on “Dinner”").
  - The result of a duel they played that they haven't opened ("The duel over “Dinner” is over").
  - An open bill they share in with no answer from them yet, items or "I had nothing" ("Pick
    what you had in “Bar Pepito”"). [Claiming items](claiming.md).
- **Order:** duels with a clock (your move) first, oldest deadline first; then open bills, oldest
  first; then verdicts. The bar shows the first one; with more, it says "+2" and tapping that
  opens a menu of them all.
- **Tapping** an item opens what it's about (the duel sheet, or the bill's details, where its
  items are picked).
- **Leaving:** an item goes when it's done (played, answered, bill closed, duel over). Things to
  do have no ✕: the bar is the app being petty about it ("still waiting…"). A verdict goes once
  it's been opened, or with its ✕.
- **Where:** a glass strip directly above the composer, in the reply banner's slot. While a reply
  is being written the reply banner takes the slot and the bar steps aside; it comes back after.
  Slides and fades in and out with the list moving, like the reply banner (Reduce Motion: fades).
- Not in a read-only squabble (an invitation, archived) nor while the composer is hidden.
- **Data:** worked out on the device from two small listeners per squabble page, never from the
  loaded chat (the thing may be older than what's loaded): the squabble's open bills
  (`open == true`) and its latest 200 duels, newest first (the same listener marks the bills'
  cards and writes the quiet lines); a verdict is news for 7 days, and seen ones are in the duel's
  `seenBy`. Both are scoped queries, so they cost a read per change, not per open.
- **Later:** the same count as a dot on the squabble's row in the lists, and push notifications
  once Messaging is approved.

## Data model (planned)

```
groups/{gid}/messages/{messageId}
  authorId, createdAt,
  kind: text | gif | event,
  text?,                                   ← kind text
  event?, subjectId?, subjectName?         ← kind event, functions only (Membership lines)
  gif?: { provider, id, url, width, height } ← kind gif, later; only the id and display URL
  replyTo?: { id, authorId, preview }       ← denormalized, so a reply never needs a read
  reactions: { uid: emoji }
  deletedAt?                               ← soft delete: shown as "Message deleted"
```

- Bills and settlements stay in their own collections (see [Bills](bills.md)); the
  timeline merges them on the device by `createdAt` (`ChatEntry.merged`), showing only as far
  back as both have been loaded, so nothing turns up later in the middle. Their reactions live on the bill or
  settlement document in the same `reactions` map.
- **Reads cost money:** one listener per collection on the **latest 50** entries;
  older ones load in pages of 50 with `getDocuments` as the user scrolls up (`ChatStore`).
  Messages the live page moves past stay on screen. If it jumps ahead with a possible gap
  (a long time offline), the timeline starts over from it. Only the server can say where a
  chat begins, never the cache. A page loads once the scroll settles near the top, and the
  list stays on the message it was on, as in Messenger, where only the scroll indicator moves:
  the scroll view keeps its offset from the top, so whenever the content grows or shrinks the
  view keeps its distance from the bottom instead: when the page lands, even mid-scroll, and
  while at rest for 1.5 s after, as the lazy stack swaps the new rows' estimated heights for
  measured ones (that second step, missing at first, still moved the list ~5 cm on a phone).
  Only then (Dec 1, 2026): correcting any change at rest also caught rows measured below the
  screen, where nothing needs keeping, and the list jumped as a fast scroll came to rest.
  Not when a message arrives at the bottom (it scrolls there) or a reaction pill changes
  (Nov 2026; scrolling to the old first entry afterwards, and animating the reaction pills'
  room on any change of the message set, both made the list swing). While there may be older
  entries, the timeline's first row is a spinner (44 pt, held so the list doesn't jump as it
  comes and goes), scrolling with the messages. Not pull-to-refresh: that means "reload" and takes a deliberate pull, while
  older pages should just arrive (as in Messenger).
- **A squabble just created** may not have reached the server when its page opens, so the rules
  refuse its chat and bills. Until it has (`SquabbleGroup.isAwaitingServer`), that isn't a
  failure: the page shows as empty, and starts listening again once it's there.
- **An empty cache isn't an empty chat** (Nov 2026): when the squabble has a `lastActivity`
  but the phone's cache answers with nothing (it hasn't seen those messages yet), the page
  shows `ChatLoadingView`, the logo bird hopping on the spot with the receipt swinging in its
  beak (`HoppingBirdView`; Reduce Motion: a slow pulse), rather than the "ready" state,
  for as long as it takes, offline too, until the server answers or the user writes
  something. The bird fades in after 0.3 s, so a quick answer never flashes it; after
  `ChatStore.serverPatience` (2 s) a line under it owns up to the wait, and after
  `unreachableAfter` (12 s) it says the server can't be reached and the messages will turn up
  once it answers. Never an error: offline only means waiting, and Firestore keeps trying. The timeline then
  fades in (0.3 s) instead of popping up, while the bird fades out over it from however far it
  had got (it sits over the loading switch, not in it); a chat the cache answers at once just
  appears. Cut off instead, a load just past the bird's delay blinked it away mid-fade and then
  faded the messages in, one flash too quick to read (Dec 8, 2026).
- **Load errors** (Dec 2026), the server refusing rather than being slow: with nothing cached,
  `ChatLoadFailedView` (the thinking bird, `SquabblePlaceholder`, with an exclamation mark in its bubble, "The chat won't load" and a white **Try again** button, which
  starts listening again); with cached messages on screen, they stay and a "The chat stopped
  updating" pill with **Retry** sits at the top (`ChatStoppedNotice`). An older page that fails
  is only logged; scrolling back to the top asks again.
- **A chat opens already at the bottom**, without scrolling there (Nov 2026): the list isn't
  mounted until both feeds have loaded, and catching up from the cache to the server jumps.
  Only new entries while live, or your own, scroll in.
- **Sending bumps the squabble's `updatedAt`** in the same batch (Nov 2026), so "most
  recently active" includes chat, and sets its `lastActivity` for the squabble lists
  ([groups.md](groups.md)). It costs one write, and a group read per listening member,
  per message.
- **Tapping anywhere above the composer puts the keyboard away**, as does scrolling. The
  focus change is deferred out of the tap's own update; made inside it, the page snapped
  down while the keyboard was still sliding away. The
  empty "ready" state is a plain centred view (a scroll view only when it can't fit): one
  sized to the screen snapped to the keyboard instead of riding up with it.
- `reports/{id}`: `{ groupId, messageId, authorId, text, reason, note?, reportedBy, createdAt }`,
  create-only for members of that squabble; nobody reads it from the app. `reason` is a
  `ChatReportReason` raw value (`harassment`, `hate`, `scam`, `spam`, `sexual`, `violence`,
  `technical` (squabble reports only), `other`), required and checked by the rules; never
  rename one. `note` (≤ 500 characters) only with `technical` or `other`.
- **Rules:** members read; a member creates messages as themselves; only the author
  soft-deletes; any member edits only their own key in `reactions`; nothing while the
  squabble is archived.
- **Account deletion:** `deleteUserData` deletes the reports the user filed, and removes the
  copied `text` from reports about their messages (those stay). It blanks the user's message texts and drops their
  reactions; the messages stay, shown from "Deleted member", so replies still make sense. A
  squabble whose `lastActivity` quotes their message says "deleted a message" instead.

## Moderation

Chat is user-generated content, so App Review (guideline 1.2) wants a way to **report**
content and to keep away from abusive users.

- **Report** (built Nov 2026): from the long-press menu on someone else's message,
  `ChatReportSheet` (presented by the menu itself, like the emoji picker, so it opens at once
  rather than after the menu's cover is gone) asks what's wrong with it: Harassment or bullying, Hate speech, Scam or
  fraud, Spam, Sexual content, Violence or threats, Something else; for Something else, a
  field for an optional note appears under the list (Dec 2026). Send report stays
  disabled until one is picked; nothing is written before it. It writes one `reports`
  document (offline too, synced later) and, once the sheet and then the menu are gone, a
  "Reported" toast shows. Closing the sheet without sending leaves the menu up. The author is never told, and nobody is notified: reports are read in the Firebase
  console. Reporting the same message twice files two reports.
- **Planned:** leaving the squabble (and blocking, if App Review asks for more).

## Open questions

None at the product level.
