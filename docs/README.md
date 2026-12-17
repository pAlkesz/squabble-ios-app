# Squabble docs

Specs describe **what the app does and the rules it follows**: business logic, data,
edge cases and decisions. They don't cover how screens look or how the code is laid out.
Design, branding and code conventions stay in [`CLAUDE.md`](../CLAUDE.md).

## Specs

| Spec | Status | Covers |
| --- | --- | --- |
| [Sign-in & account](specs/auth.md) | Built | Sign in with Apple, session states, sign out, account deletion |
| [Onboarding](specs/onboarding.md) | Built | First-run profile creation: name, handle, avatar, payment details |
| [Profile](specs/profile.md) | Built | Display names, handles, avatars, editing after onboarding |
| [Payment details](specs/payment-details.md) | Built | Bank accounts (IBAN / Hungarian account number), payment links |
| [Home & balance](specs/home.md) | Partly built | Total balance, balance mood, home currency |
| [Data & sync](specs/data-and-sync.md) | Built | Firestore layout, security rules, offline behaviour, money storage, data deletion |
| [Groups (squabbles)](specs/groups.md) | Partly built | Creating squabbles, members, invites, archiving |
| [People](specs/people.md) | Built | People you've squabbled with, the People screen, a person's page |
| [Bills & splitting](specs/bills.md) | Partly built | Bills, the split algorithm, settlements, reminders |
| [Settling up](specs/settlements.md) | Built | Recording payments, settle-up suggestions, the Settle up button, reminders |
| [Testing with several people](specs/testing.md) | Built | Emulator, fake people, rules tests |
| [Squabble chat](specs/chat.md) | Partly built | The squabble page's timeline: messages, bill entries, reactions, replies |
| [Receipt scanning](specs/receipt-scanning.md) | Built | Reading a receipt into an itemized bill with Claude, or on the phone as a backup |
| [Claiming items](specs/claiming.md) | Built | Open bills: everyone ticks their own items, and the shares follow the claims |
| [Games](specs/games.md) | Partly built | Duels inside a squabble with pride at stake, never money (Objection!, being reworked into trivia); the friends leaderboard |

**Status:** *Built* means the spec describes shipped behaviour. *Draft* means the
feature isn't built yet; the spec holds the current plan and its open questions.

## Working with specs

- **Update the spec in the same commit as the behaviour change.** A spec that disagrees
  with the code is a bug in one of them.
- **New features start as a draft spec.** Settle the open questions there before
  building, then flip the status to *Built* when it ships.
- **Record decisions with a date and the reason**, especially when an alternative was
  rejected, so the question doesn't get reopened later.
- **Keep it to rules, not code.** Name the type that owns a rule so it can be found
  (e.g. `Handle`, `BalanceMood`), but don't copy implementations.
- This is a public repo: no secrets, no real people's details.

## Later

Ideas the user wants kept, not yet specced:

- **Sound effects:** a funny sound when a squabble is created, and maybe when settling up.
- **Squabble for agents (MCP server):** let people use the app through their own AI assistant
  ("add this receipt to the Lisbon squabble, I had the pasta"), with the AI cost on their
  subscription. Out of scope for now (Dec 11, 2026): it needs an OAuth server on top of Sign in
  with Apple, and server-side reads and writes that repeat every security-rule check, against
  the "functions never read" rule.
- **Your own AI key:** let users paste their own Claude (or another provider's) API key, kept
  in the Keychain, for receipt scanning. Out of scope for now (Dec 11, 2026): few users have
  a key, and every provider needs its own prompt tuning and testing.
- **Funnier reminders:** reminder lines with pop-culture references (`ReminderText`); keep
  them kind, and mind that quotes and names are someone's copyright.
