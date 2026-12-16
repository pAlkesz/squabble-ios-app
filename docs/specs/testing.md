# Testing with several people

**Status:** Built (Nov 2026): the local emulator, its fake people, "Sign in as", and security
rules tests.

## Summary

Development has one phone and one Apple Account, and won't use other people's accounts or
phone numbers. Features with several members are tested with **fake people on a local
Firebase emulator**, one simulator per person, or on the
phone over Wi-Fi.

## Using it

1. `emulator/start.sh` starts Auth, Firestore, Functions and Storage on this Mac (needs Java,
   the Firebase CLI and `npm install` in `functions/`) and seeds them. The repo's own rules and
   functions run, so undeployed changes can be tried. Nothing is kept between runs;
   `node emulator/seed.mjs` resets it while running.
2. In a Debug build, the **LIVE / LOCAL** capsule on the sign-in screen switches
   (quitting the app), and on LOCAL lists the people to sign in as. Or launch straight into it
   with `xcrun simctl launch <device> com.palkesz.squabble -useLocalEmulator YES`.
3. **On a phone:** run `emulator/start.sh --wifi`, which also lets devices on the same network
   in and prints the Mac's address. Run the app from Xcode, sign out, tap LIVE, choose the local
   emulator and enter that address (asked once; change it in the same menu when it moves). Allow
   Local Network, and allow Java and Node through the Mac's firewall if it asks. Anyone on that
   network can reach the fake data meanwhile, so use it on a trusted one and stop it after.
4. **Chats the phone hasn't cached:** `node emulator/fresh.mjs` (with the emulator running)
   adds three new squabbles for Emma, with 8, 130 and 300 messages and the time in their names
   (`node emulator/fresh.mjs 2` adds only the first two, `1` only the short one).
   Nothing is wiped, and every run makes new ones, so their first open and older pages come from
   the server, not the cache. With the phone's Network Link Conditioner (Settings → Developer)
   on a slow profile, that's how a first load on a bad connection looks. Restarting the emulator
   removes them.
5. Invite links work too: `xcrun simctl openurl <device> https://squabble-club.web.app/join/<code>`
   (the app looks the code up in the emulator).

| Person | In |
| --- | --- |
| **Emma** | **Every example below**; start here |
| Anna | Flat (started it), Vienna weekend (started it), Ghosted dinner |
| Béla | Flat, Vienna weekend |
| Cili | Vienna weekend, Ghosted dinner (started it) |
| Dóra | Nothing, for joining: `local-flat`, `local-vienna`, `local-ghost` |
| Nóri | Nothing at all: every empty page (no squabbles, no people) |
| Sanyi | Bowling with Anna and Béla, all paid up: people, but nobody owes anybody |
| Olga | Karaoke night: Anna, Béla and Cili owe her, she owes nobody (one People tile) |
| Pisti | Road trip: he owes Anna and Béla, nobody owes him (the other tile) |
| Zoli | Zoli's housewarming (alone), invited to Flat; shares nothing with Emma, so she finds him by handle (`zoli_example`) |
| Someone new | A fresh account without a profile, for onboarding |

Emma's squabbles, one per state a screen can be in:

| Squabble | State |
| --- | --- |
| Just me | Nobody else, nothing in it |
| Flat | People, no content |
| Vienna weekend | Full: bills and 130 messages (three pages) |
| All square | Bills, everyone at zero |
| Ski trip | Emma owes a lot |
| Coffee run | Emma owes €1.90 |
| Birthday bash | Emma is owed a lot |
| Forint flat | HUF, no decimals |
| The whole extended family reunion, 2026 | 20 people, long names and titles |
| All talk | Messages, no bills |
| Lake house | A busy chat: runs from one person, replies, reactions, a bill, a deleted message, over three days; Anna has nudged Emma three times, escalating |
| Ghosted dinner | A deleted member; Cili deep in debt |
| Second thoughts | An edited bill, a deleted one, a deleted message |
| Old festival | Archived with an open debt |
| Concert tickets | Emma paid part back; the list's last line is her payment |
| Groceries | Dóra paid Emma back in full and recorded it; settled |
| Road trip | Payments both ways, a reply to one, and a deleted one as the last thing; Emma is owed a little |
| Pizza night | Emma is owed; she has nudged Béla twice, the last thing ("You nudged Béla"), for trying Remind |
| Festival | Emma owes two people: Anna (every kind of payment detail) and Béla (none) |
| Cabin weekend | Three people owe Emma different amounts: Anna 30 €, Cili and Dóra 35 € each |
| Book club | Emma owes only Béla, who has no payment details |
| Every which way | Payments both ways, each the plan's full amount, recorded once by the payer and once by the receiver, and reminders both ways; Béla owes Emma 5 € at the end |
| Reply all | Replies every way: Emma to Anna, Anna to Emma, Béla to Anna, Emma to herself, and to a bill and a payment |
| Tapas night | An open bill: Anna and Cili have claimed their items, Emma and Béla haven't ([Claiming items](claiming.md)) |
| Zoli's housewarming | Not Emma's yet: Zoli's invitation to it waits on her home. Flat lists Zoli as invited |

Everyone's People list is built at the end of the seed (`linkAllPeople`), from the squabbles
above.

Concert tickets, Vienna weekend, Ski trip and Road trip still hold partial payments, written
before Settle up was limited to the plan's amounts (Dec 2, 2026); the app can't record those any
more. Every which way shows the current rules.

Anna takes every kind of payment (a bank account, Revolut, PayPal, Wise) and Dóra two links,
for the settle-up sheet's chips; Béla has none, for its empty line. Vienna weekend and Ski trip also
have a payment each (Ski trip a deleted one too).

## Rules

- **It can't reach live.** The project id is `demo-squabble`, which the emulators refuse to
  connect to anything real, and the app's Firebase options are made up (`LocalEmulator`).
  Sign-in and cache are separate from live's. Analytics and Crashlytics are off.
- **Debug builds only**; the code, and the permission to talk to the local network
  (`Info-Debug.plist`), aren't in Release builds.
- Turning Analytics and Crashlytics off is remembered by their SDKs, so a live launch turns them
  back on. Its few
  strings aren't localized.
- The fake people's password is in the repo on purpose: it opens nothing outside the emulator.
- Firestore's `useEmulator` leaves TLS on in this SDK (12.19), so the host is set through
  `settings` instead.

## Not covered

- Photos (avatars, squabble pictures): the rules only accept live Storage addresses.
- What needs Apple: sign-in, account deletion (it re-authenticates with Apple), camera, haptics
  and real invite links. These are checked on the phone against live.
- The scheduled `updateRates`: the seed writes made-up rates.
- Push notifications (once they exist).
- TestFlight with a few real users before release.

## Not checked on a real device yet

- Opening an invite link with the `squabble-club.web.app` address into the app.

## Security rules tests

`npm test` in `emulator/` (once `npm install` has been run there, and with `start.sh` stopped,
as both use the same ports) tests `firestore.rules` and `storage.rules` against the emulator.

- **Every rules change comes with tests**, for what's allowed and what's refused.
- Checked by removing each Firestore condition in turn (Nov 2026): a test fails for every one
  except the type checks that a later line already implies.
- Packages (dev-only, never in the app or the functions): `@firebase/rules-unit-testing` and
  `firebase`, the JS SDK it requires. npm reports `@grpc/grpc-js` advisories in the latter with
  no fixed version (Nov 2026); accepted, since it only talks to this Mac.

## Open questions

None.
