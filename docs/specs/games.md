# Games

**Status:** Draft. Not built, and not yet committed to: an idea being shaped (Dec 2026).
Depends on [Squabble chat](chat.md) and, for the leaderboard, [People](people.md).

## Summary

Small games inside a squabble that add playfulness to splitting bills. **They never touch
money.** What's at stake is pride: verdicts, stickers, crowns and bragging rights.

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

## Ideas

### Objection!

Any member can challenge a bill, which starts a quick duel between the challenger and the
bill's payer. **The amounts never change.** The outcome is a verdict stamped on the bill in
the chat, in the same style as the "APPROVED" and "SETTLED" stamps: "OBJECTION OVERRULED"
when the payer wins, "SUSTAINED — but you're still paying" when the challenger does.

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

## Leaderboard

Friends only: the people on your [People](people.md) list. It ranks wins, crowns and
awards, **never money**: balances are private to each squabble, and ranking spending or
debt would expose them.

## Open questions

- Which idea to try first. Objection! and Guess the total fit what the app already has.
- How a duel is played: both people at the same moment (needs both online), or turn-based
  in the chat?
- Can the challenged person decline a duel, and what happens if they ignore it?
- Forfeits that change how someone appears to others (nickname, frame) need an opt-out, or
  at least a short duration and a cap. Which ones, and how long?
- "The winner picks the next reminder's level" conflicts with reminders escalating by
  themselves ([Settling up](settlements.md#reminders)). Does a forfeit override the count, or
  is this idea dropped?
- Data model: duels as their own chat entries (`groups/{gid}/duels/{id}`), results written
  only by a Cloud Function, forfeits with an expiry. Everything stored per user has to be
  added to `deleteUserData`.
- Where the leaderboard lives: a person's page and the People screen, or a tab of its own
  if the tab bar comes ([Home](home.md)).
