# Games

**Status:** Partly built. Challenge (first called Objection!) is [a trivia duel](#challenge-trivia) (built Dec 18, 2026,
`Feature/Games`, `functions/src/duels.ts`, questions in `trivia/`; it replaced the
rock-paper-scissors duel of Dec 16); everything else here is ideas being shaped.
Depends on [Squabble chat](chat.md) and, for the leaderboard, [People](people.md).

## Summary

Small games inside a squabble that add playfulness to splitting bills. **They never touch
money.** What's at stake is pride: results, stickers, crowns and bragging rights.

## Decisions (Dec 2026)

- **No money at stake, ever** (Dec 6, 2026). A game can't delete, edit or reassign a bill,
  change a share, or win edit rights to a bill. Rejected ideas: "challenge a bill and the
  winner gets it deleted", and "win the right to edit a bill". Both stake something worth
  money on the outcome, which is very likely real-money gaming under App Store guideline 5.3
  (needs gambling licences, and sits badly with a Finance app) and breaks the rule that every
  split adds up to the exact total. Gambling generally needs a stake, chance and a prize of
  value; taking away anything of value keeps games clear of it.
- **The edge comes from embarrassment among friends, not money.** Losing should be funny
  and a little humiliating, never costly. The tone rule applies: petty, never mean.
- **The server decides who won.** A client could fake a result; with only pride at stake
  that's tolerable, but results that feed the leaderboard should still be decided by a
  Cloud Function.
- **Objection! comes first, as a rock-paper-scissors duel played in turns in the chat**
  (Dec 16, 2026). It builds what later games reuse (a duel entry in the timeline, hidden moves,
  a function that decides, a verdict stamp) on things the app already has: bills in the chat and
  the stamp style. Guess the total was passed over for now: whoever scanned the receipt already
  knows the total, and hiding a bill's amount until a round ends would also mean holding back
  balances, home's total and the settle-up plan.
- **Objection! becomes trivia, played asynchronously and kept out of sight** (Dec 17, 2026):
  three A–D questions each player answers on their own time, started from a bill's long-press
  menu or by replying "Don't think so" to it, and shown on the bill's card rather than as a chat
  entry of its own. Rock-paper-scissors was pure luck; a quiz gives the winner something to brag
  about. Async because asking two friends to be online at once would kill most duels.
- **Objection! is renamed Challenge, and the courtroom becomes a sword fight** (Dec 18, 2026):
  the legal wording read oddly. Crossed swords (a custom symbol, `crossed.swords`: SF Symbols has
  none) replace the gavel; "EN GARDE!" the "OBJECTION!" slam; the stamps become BILL DEFENDED,
  TOUCHÉ and STALEMATE. Stored values keep the old name (`kind: objection`, the `objection*`
  activity kinds, `objectToBill`, `withdrawObjection`), so nothing needed migrating or redeploying.

## Ideas

### Challenge

Any member can challenge a bill, which starts a quick duel between the challenger and the
bill's payer. **The amounts never change.** The outcome is stamped on the bill in
the chat, in the same style as the "APPROVED" and "SETTLED" stamps: "BILL DEFENDED"
when the payer wins, "TOUCHÉ — but you're still paying" when the challenger does.

### Guess the total

When a bill is added from a receipt, everyone gets a few seconds to guess the total before
it's shown; the closest guess wins. Pairs naturally with AI receipt capture
([Bills](bills.md)), where the reveal is built in.

### Loser's forfeits

What a lost duel costs, all limited to that squabble and for a set time (a week, say):

- A sticker on the loser's avatar (a dunce cap).
- A nickname picked by the winner, shown next to the loser's name.
- A joke frame around the loser's messages.
- **The winner picks the next reminder's level**, up to the pettiest. The amount stays the
  same; only the tone changes.

### The crown

The squabble's current champion wears a crown beside their name in the squabble's header
until someone takes it from them.

### Awards (no game needed)

Titles worked out from what people actually do: fastest payer, most reminded, biggest
spender, the one who always orders the expensive wine. A year-end **"Squabble Wrapped"**
recap, made to share.

### Duel formats

Start with something tiny: rock-paper-scissors, or who taps fastest when the screen
changes. More formats only if duels catch on.

### Trivia

Quick rounds of questions, either multiple choice (A–D) or "what year?", where the closest
guess wins.

**Where questions come from** (researched Dec 6, 2026, from memory: check each source's
current terms before using it):

| Source | Licence | Use |
| --- | --- | --- |
| Our own, written with Claude in both languages | Ours | The main set: any category (money and food suit Squabble), in the app's voice. Every answer fact-checked |
| [Wikidata](https://www.wikidata.org) | CC0 (public domain) | "What year?" questions generated from structured facts (events, inventions, releases). Copy freely, no credit needed. Only the structured data is CC0: Wikipedia text and Commons images are not |
| [Open Trivia Database](https://opentdb.com) | CC BY-SA 4.0 | Filling gaps in the A–D set. Commercial use allowed if we credit it (`THIRD_PARTY_NOTICES.md` and an in-app credits line) and say what we changed; questions we adapt or translate must also be CC BY-SA. The app's code is unaffected. Its API is for a few questions at a time: don't scrape the whole set through it |
| The Trivia API | Free tier non-commercial | Not used unless paid for |
| Jeopardy archives (jService and similar) | Someone else's copyright | Never |

Facts can't be copyrighted, but a question's wording can, and a crowd-sourced set is only as
clean as its contributors. That's one more reason to write our own.

**Curate, never copy a whole set.** Crowd-sourced sets have wrong and outdated answers ("who
is the current…"), near-duplicates, US-centric topics and questions too niche for friends at
a dinner, and everything shipped has to be translated into Hungarian (wordplay often can't
be). So:

1. Pull a few categories.
2. Filter automatically: drop time-sensitive questions, duplicates and long answers.
3. A Claude pass flags doubtful answers, rates how well each question plays, and drafts the
   Hungarian translation in the app's tone.
4. A person skims and approves the shortlist.
5. Ship that set, each question keeping its source, so credit and fixes stay easy.

A few hundred questions per language is enough to start. Kept in Firestore rather than the
app bundle, new batches need no app update.

## Challenge (trivia)

**Built** (Dec 18, 2026; specced Dec 17). Replaces the rock-paper-scissors version built on Dec 16, 2026: same
duel between a challenger and the payer, same outcomes and the same rules on who can challenge,
but the duel is a short trivia quiz, it's started from the chat rather than the bill's details,
and it lives on the bill's own card rather than as an entry of its own. Forfeits, the crown and
the leaderboard stay out of it.

### Who can challenge

Unchanged from the first version:

- Only a member with a share in the bill can challenge it, and never its payer. A share means a
  non-zero amount in the bill's shares; on an open bill, the shares its claims give at that moment.
- One open challenge per bill at a time, and each member challenges a given bill at most once.
  No daily cap.
- Not on a deleted bill, not in an archived squabble, and not when the payer has left the
  squabble or deleted their account.
- **The bill never changes.** Nothing about the duel touches its amounts, shares, claims or who
  can edit it, whatever the outcome.

### Starting one: a hidden gem

Nothing in the app advertises it. There are two ways in, both on a bill in the chat, and both
shown only to someone who could challenge (`Challenge.canChallenge`); for anyone else they don't exist:

- **The bill's long-press menu** gets a **Challenge** action (crossed swords) beside **Reply**. The
  old chip on the bill's details sheet goes away.
- **Replying "Don't think so"** to a bill. The reply is sent as an ordinary reply; then the
  challenge plays in (below). The phrases, in any app language whatever the reader's:
  - "Don't think so", "I don't think so"
  - "Nem hinném"

  A reply triggers when its whole text, normalised, is within **Levenshtein distance 2** of one
  of them. Normalising: lowercase, trim, curly apostrophes straightened, accents removed
  (é → e), runs of spaces collapsed, punctuation and emoji at either end dropped. So "dont
  think so!!", "Don't thing so" and "nem hinnem" count; "I don't think so, it was €5"
  doesn't (only the whole message counts). With accents removed, "Nem hiszem" is within 2 of
  "nem hinnem" and counts too, which is what a Hungarian would mean by it anyway.
  - Only a reply to a bill, never a plain message or a reply to a message.
  - Detected on the device as the reply is sent; the server never sees the text. Offline (the
    quiz needs the server), it stays a plain reply.

Either way the screen gets a short **"EN GARDE!"** slam ("PÁRBAJ!" in Hungarian; heavy haptic, the stamp style; Reduce
Motion: a fade) and the quiz sheet opens on its first question. **Nothing is created until the
first question is asked**: closing the sheet before that leaves only the reply, so someone who
meant it as a figure of speech loses nothing.

### How it's played: async trivia

- **Asynchronous.** Each player takes the same quiz on their own, whenever they like; nobody has
  to be online at the same moment. The challenger plays straight away (that's what challenging
  is); the payer plays when they come to it.
- **Three questions, A–D, 20 seconds each.** Both players get the same questions with the
  answers in the same order, each in their own app language.
- The server hands out one question at a time and keeps the clock: it notes when it sent a
  question and when the answer came back. An answer after 20 seconds (plus a little grace for the
  network), or none at all because the player closed the app, counts as wrong. A question can't
  be asked twice, so there's no peeking and starting over.
- Right or wrong shows after each answer, with the right one. The other player's score, times
  and answers stay hidden until the result, the payer included: they only see that the
  challenger has played.
- **The result**, once both have finished: more right answers wins; equal, the faster total
  time over all three wins; equal to a tenth of a second (or both scored nothing), a draw. The
  stamps:
  - Payer wins: **BILL DEFENDED**.
  - Challenger wins: **TOUCHÉ — but you're still paying**.
  - Draw: **STALEMATE**.
- The duel sheet then shows both scores and times, and the three questions with what each
  player answered.

### Declining and silence

- **Declining:** the payer can decline before starting their quiz ("Emma backed down");
  the challenger gets no win.
- **Withdrawing:** the challenger can withdraw before the payer has started.
- **48 hours** from the challenge for both quizzes to be done. When it runs out, an hourly job
  (`lapseDuels`) decides on what's there: a payer who never started loses ("TOUCHÉ — the
  defence didn't show up"), and a quiz abandoned halfway counts with its missing answers wrong.
- If the bill is deleted, or either player leaves, while the duel is open, it's cancelled, as in
  the first version.

### Where it shows: on the bill, and one quiet line

No card of its own in the timeline: the bill carries the game, so the chat isn't cluttered with
game traffic. The only trace in the timeline is one quiet line (below).

- **While it's open**, a small crossed-swords badge sits on the bill card's corner (opposite its
  reactions). Tapping it opens the duel sheet: who challenged, who has played, and a Play button for
  the player whose turn it is.
- **Once decided**, the result stamp lands across the bill card, rotated like a rubber stamp, and
  stays (Reduce Motion: no animation). Declined, withdrawn and cancelled duels leave no stamp, only
  a line in the duel sheet.
- The bill's details sheet shows the same, under its totals.
- **Old bills are the catch:** a challenge to a bill from last week sits far up the chat, where
  nobody looks. So:
  - **The [waiting on you](chat.md#waiting-on-you) bar** above the composer, for the
    two players only: "Anna challenges “Dinner” · Your move" for the payer while they haven't
    played, "Finish your challenge on “Dinner”" for a challenger with questions left, and "The
    duel over “Dinner” is over" for either player who hasn't opened it. Nobody else sees it.
  - **The squabble lists** keep the first version's `lastActivity` kinds (raised and the three
    outcomes), so the payer sees "Anna challenged “Dinner”" on home without opening the squabble.
  - **The reply route surfaces itself:** a "Don't think so" reply sits at the bottom of the chat
    and quotes the bill, badge included.
  - Most challenges come soon after a bill is posted, while it's still near the bottom.
  - Push notifications come once Messaging is approved.
- **One quiet line in the chat** (Dec 18, 2026), in the style of the
  [membership lines](chat.md#membership-lines): small, centred, the crossed swords, written by
  `objectToBill` when the challenge is made, so it sits where the challenge happened, for
  everyone. **It's one line per duel that changes in place**, never a second one: it reads the
  duel's state, so it follows the duel as it goes:
  - Open: "Anna challenged “Dinner”".
  - Decided: "Anna challenged “Dinner”. The bill held." / "… Touché." / "… Stalemate."
  - Declined: "… Emma backed down." Withdrawn: "Anna challenged “Dinner”. Then thought
    better of it." Cancelled: "… The duel was called off."

  Tapping it opens the duel sheet and scrolls the bill into view if it's loaded. No reactions,
  replies or menu, and it doesn't move `lastActivity` (the duel itself does, as above). A
  "Don't think so" reply and the line sit next to each other; that's fine: one is Anna talking,
  the other is the scorekeeper.

### Questions

- Our own set, written with Claude in English and Hungarian in the app's voice, every answer
  fact-checked, a person approving the shortlist (curation steps under
  [Trivia](#trivia)). A few hundred to start: general knowledge plus money and food, nothing
  time-sensitive ("who is the current…"), nothing too niche for friends at a dinner.
- Kept in Firestore (`trivia/`, functions only: clients never read the bank, or they'd have the
  answers), so new batches need no app update. Each keeps its source.
- A duel picks three questions neither player has had in their last 100 (a seen list per user,
  functions only).

### Data model

```
groups/{gid}/duels/{duelId}        kind: objection, game: trivia, billId, billTitle,
                                   challengerId, defenderId,
                                   status: open | declined | withdrawn | decided | cancelled,
                                   progress: { uid: answered (0–3) }  ← how far, never what,
                                   result?: challenger | defender | draw, lapsed?: true,
                                   cancelReason?: billDeleted | playerGone,
                                   revealed?: { questions: [{ id, en, hu, choices, correct }],
                                                answers: { uid: [{ choice?, correct, ms }] } }
                                               ← written with the result,
                                   seenBy: [uid] (players who've seen the result, for the bar),
                                   createdAt, decidedAt?, expiresAt, reactions
groups/{gid}/duels/{duelId}/sealed/quiz   question ids, the right answers and each player's
                                   sent/answered times and choices; no rule; deleted once decided
trivia/{questionId}                category, source, en: { question, choices[4] },
                                   hu: { question, choices[4] }, correct (index); no rule
users/{uid}/trivia/seen            { ids: [questionId] } (last 100); no rule
```

- The quiet line is a chat message `kind: event, event: objection, duelId` (the old name, kept; functions only, like
  the other events); the app builds its text from the duel document, which the page already
  listens to for the bill badges.
- Members read duels; **only functions write them**, except each member's own key in
  `reactions` and adding themselves to `seenBy`.
- Callables: `objectToBill { groupId, billId }` (creates the duel, picks the questions, returns
  the first one), `nextQuestion { groupId, duelId }` (the next unasked question for the caller;
  starts its clock), `answerQuestion { groupId, duelId, choice }` (right or wrong, and the right
  answer; decides in a transaction when it was the last answer of the second player),
  `declineDuel`, `withdrawObjection`, and `lapseDuels` (hourly). `playDuelMove` goes.
- **Account deletion:** as in the first version (open duels cancelled), plus `deleteUserData`
  deletes `users/{uid}/trivia`.

### Open questions

None left. Settled Dec 18, 2026: a challenge also leaves one quiet line in the chat, updated in
place. Settled Dec 17, 2026: three questions at 20 seconds each; the other player's score stays hidden
until the result; no trigger phrases beyond the three.

## Leaderboard

Friends only: the people on your [People](people.md) list. It ranks wins, crowns and
awards, **never money**: balances are private to each squabble, and ranking spending or
debt would expose them.

## Open questions

- Trivia beyond Challenge: "what year?" questions, and rounds the whole squabble plays.
- Later forfeits that change how someone appears to others (nickname, frame) need an opt-out, or
  at least a short duration and a cap. Which ones, and how long?
- Where the leaderboard lives: a person's page and the People screen, or a tab of its own
  ([Home](home.md), "Tabs").
