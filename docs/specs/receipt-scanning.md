# Receipt scanning

**Status:** Built (Dec 11, 2026). Claude reads by default; the phone's own reader stays as a
backup (decided after first testing, Dec 11, 2026). Code in
`Feature/Receipts`, the Items tab in `Feature/Bills` (`BillItemsSplit`), the cloud reader in
`functions/src/receipts.ts`. Depends on [Bills](bills.md), whose itemized bills (`items`, split
`byItem`) were built with it.

## Summary

Photograph a receipt and the app reads its lines into an itemized bill. Then everyone takes
what they had, using the bill form's **By item** split. The model only **reads** the receipt.
It never does the money: the amounts it reads are parsed and checked on the phone, and
nothing is saved until the user has checked the lines.

The app stays free. Reading a receipt costs the user nothing, either on the phone or through a
cloud model the project pays for.

## Decisions

- **A testing phase with two readers, and the user picks** (Dec 11, 2026). It isn't yet known
  how much better a cloud model is than Apple's on-device one on real receipts, especially
  Hungarian ones. So both ship (in TestFlight first) and the user chooses which one reads. The
  final decision (one of them, or one falling back to the other) waits for the results. See
  "Deciding afterwards".
- **Claude first, the phone as a backup** (Dec 11, 2026). On the first test receipt Claude read
  every line right, and the phone's reader got three wrong (a price swapped, the subtotal read as
  an item, the VAT line as a discount). Claude is the default and is recommended on the scan
  page; the phone's reader stays for when Claude can't run (no connection, the daily limit) or
  for whoever wants the photo to stay on the phone. The test set below still decides whether the
  backup stays at all.
  - **On this phone:** Vision's text recognition followed by Apple's Foundation Models. Free,
    private, works offline. It needs Apple Intelligence, so iPhone 15 Pro and later, turned on
    in Settings.
  - **Claude (cloud):** Claude Haiku 5.5 through a Cloud Function, which gets the photo and the
    on-device text. Costs the project roughly $0.0005–0.001 a receipt (estimate, to check
    against real usage); it works on any phone, but needs a connection.
- **The Gemini free tier was rejected** (Dec 11, 2026). Its terms allow only paid services in
  apps offered to people in the EEA, Switzerland or the UK. On the free tier, prompts can also
  be used to train Google's models and read by human reviewers. Paid Gemini through Firebase AI Logic
  stays a possible alternative to Claude. It would be a new Firebase product, so it needs
  approval first.
- **The model reads, Swift counts.** The model returns each amount as the text printed on the
  receipt. The app parses it into `Decimal` and then minor units with the usual currency
  precision, and checks the sum (see "Adding up"). A model's arithmetic is never trusted.
- **Nothing is saved until the user has seen it.** A scan always ends on an editable review
  page. The bill is written only from the bill form, as for a bill typed in by hand.
- **The photo isn't kept.** It isn't uploaded to Storage or stored with the bill, and the cloud
  function doesn't store it either. Attaching the receipt to a bill is a separate idea for later.
- **The API key never ships in the app.** Only the Cloud Function holds it, as a Functions secret.
- **The cloud reader is protected by App Check** (Dec 11, 2026; approved as a new Firebase
  product), so only the real app can spend the Anthropic budget. App Attest on devices, a debug
  token for Debug builds and the simulator.
- **10 cloud scans per user per day** (Dec 11, 2026). Someone who uses all of them every day
  costs about $0.24 a month at the estimate above; a hard monthly spend limit in the Anthropic
  Console caps the total whatever happens.
- **Quantities split per unit** (Dec 11, 2026). "3 x Beer 4 470 Ft" lets each beer go to a
  different person, or two to the same one. See "Quantities".
- **One way in: the bill form** (Dec 11, 2026). A scan button in the amount page's bar. The
  chat's composer had one too, at first, but it left the message field too little room; Add a
  bill and then scan is one tap more.
- **Out of scope:** users bringing their own API key, and an MCP server so agents can use the
  app (both on the docs' "Later" list) (Dec 11, 2026).

## The flow

1. **Scan a receipt** from the bill form's amount page (a button in its bar), which pushes the
   scan page inside the bill sheet (`ReceiptScanView`), and the review page after it: no sheet
   on a sheet. A scan replaces any items the bill had, without asking (Dec 15, 2026: a "Replace
   the items?" prompt read as one question too many).
2. **Camera or library.** The camera is the system document scanner, which finds the edges and
   straightens the page (VisionKit, behind a SwiftUI wrapper, `DocumentScanner`); up to three
   pages for a long receipt. The library is the photo picker, one photo. The simulator has no
   document scanner, so it offers the library only.
3. **Reading.** The text is recognised on the phone, always, whichever reader is chosen. Then
   the chosen reader turns it into lines. A playful waiting state, cancellable: a solid
   cover over the scan page (not a pushed page: there's nothing to go back to; it fades in, and
   leaves at once so nothing shows through before the next screen), the hopping bird
   from the chat (the app's loading bird; the thinking bird means nothing's there), the
   reader's icon and name under the line, and a line that moves on so a slow read doesn't look
   stuck: "Squinting at the small print…", then at ~6 s "Still squinting. Long receipt?", ~14 s
   "Decoding the abbreviations…", ~25 s "Nearly there. Probably."
4. **Review**, titled "Look right?" (the page is a confirmation). One row for each line: name,
   quantity, amount. Then the extras (service charge, tip, discount, rounding) and the total.
   Every row can be edited or added. Each row starts with a tick, on by default: untick it and the
   row is crossed out and left off the bill (bought on the same receipt, not for sharing, like a
   bottle taken home). The total ("To pay") is read-only: what the ticked lines and extras come
   to, and that is the bill's total (Dec 15, 2026: it was the printed total, editable, with a
   "Without the crossed-out lines" row under it). A tip that isn't on the receipt is another line.
   The printed total only checks the reading: when every row, ticked or not, doesn't come to it,
   "The receipt says" shows it under To pay, in amber, and nothing is blocked or spread. Deleting a row outright
   stays in its long-press menu (Dec 15, 2026). Then the line's category icon (see "Categories")
   and its quantity as a chip ("2×", in the accent; a single one shows no chip beside an icon, so
   the name keeps its room), both opening the quantity menu, as the Items tab writes "2 × Beer". When
   something's off (nothing to split, too big for a bill), a line says so right above Done, the way the split page says what
   stops a bill; when it all adds up, nothing. The bar is pinned, so it's seen from the start. No re-read button and no "read by" note (Dec 15, 2026): to read it again, go back.
   Back always asks first ("Throw this reading away?", growing out of the button): going back
   drops the reading, the fixes and whatever Done put in the bill (who had what included), and
   the bill is as it was before the scan; reading the photo again spends another of the day's
   cloud reads. It lands on the scan page, to scan again; no swipe back, which couldn't ask.
   Editing a row scrolls it into view above the pad or keyboard and the bar, here and on the
   split page (`keepsEditedRowVisible`), once they've settled: going from a name to an amount,
   the pad is the page's keyboard (`padKeyboard`: iOS's own input view, Dec 15, 2026, as on the
   bill form and the split page), so going between a name and an amount swaps keyboards like the
   system's own, and Done moves only by the difference in height, in one go. A pad in the page's
   bottom bar animated apart from the keyboard, and Done bounced; a pad squeezed to the system
   keyboard's height had its glass keys stick out, so it keeps its own. A new line starts at 0, and an amount left empty becomes
   0, so there's no "no amount" state. Names can't stay empty (Dec 15, 2026, as Reminders does):
   a new line left blank with nothing in it goes away, a renamed line left blank gets its old name
   back, and a blank line with an amount is called "Item 3" (its place in the list; "Extra 1" for
   an extra).
5. **Done** fills the bill form: the total, a title (the shop's name if one was read; without
   one, what kind of place it is, in the reader's language, like "Greek restaurant"; the cloud
   reader drops notes like "(name not clearly legible)"), the
   currency if one was recognised and bills may be in it (otherwise the squabble's), and the
   items. When there's a title, the split page is pushed on top of the review, on its **Items**
   tab, so Back goes to "Look right?" to fix a line (Dec 15, 2026: it used to replace the scan
   pages, and Back went to the amount page). Done again with nothing changed keeps who had what;
   with a change, the items are replaced. Without a title, the scan pages leave the
   stack, back to the amount page for it. While an amount is being typed on the review page, the
   pad's = key shows as "hide keyboard" whenever there's no sum to work out, so closing the pad
   has its own key and Done only ever moves on. When the photo was the problem (not a receipt, too long for
   the phone's reader, reading failed), a **failure screen** takes over in place, like the
   reading cover, which it replaces with no flash in between (only its content fades in; Dec 14, 2026): the photo as taken (so the user sees what the reader saw, sized
   to its own proportions) with a red "!" badge half off its corner, "Couldn't read that" and why, then
   **Try another photo** (primary: back to the scan page) and **Type it in instead** (back to the
   bill form). No bird (with the photo it was one picture too many) and no "Try the other reader"
   there: a reader that couldn't read a photo, the other rarely does better from the same one. No connection or the daily limit mid-read keep
   an alert: the reader tiles prevent those, so they only happen when something changes during the
   read. A retry from the review page that fails also keeps the alert, over the review.

## The readers

### On this phone

- Vision's `RecognizeTextRequest` recognises the text on the phone, for both readers
  (`ReceiptPhotoProcessor`). It returns pieces with their positions; `ReceiptTextLayout` puts
  them back into rows (whatever overlaps vertically, left to right), so a price stays on its
  item's line. Positions are straightened first by the text's tilt (the baselines' slope,
  weighted by width, since short pieces like prices report none): a photo tilted only 2° put
  every price on a row of its own (found testing, Dec 11, 2026). Language correction is off: it turns prices and abbreviations into words.
- Foundation Models turns that text into the receipt structure below, with guided generation
  (`@Generable`).
- **Available** only when `SystemLanguageModel.default` says so. Otherwise the picker shows it
  dimmed with the reason: "This phone can't" (device not eligible), "Turn on Apple
  Intelligence", "Still downloading".
- Its context is small (about 4k tokens in iOS 26). A long receipt that doesn't fit says so and
  offers the other reader, rather than reading half of it.

### Claude (cloud)

- A callable Cloud Function, `parseReceipt`. Signed-in users only. It takes the photo as a JPEG
  (resized on the phone to at most 1568 px on the long side) plus the recognised text, and
  returns the receipt structure.
- The model is `claude-haiku-5-5`, with structured outputs (a JSON schema) for the result. The
  prompt covers Hungarian receipts: "2 db x 1 490", VAT letters after prices, "Kerekítés"
  (cash rounding), "szervizdíj" (service charge).
- **App Check enforced:** a call without a valid App Check token is refused.
- **A daily limit of 10 per user**, counted server-side in `users/{uid}/usage/receiptScans`
  (`{ day, count }`, UTC days), which only its owner may read (the app never writes it) and which goes with the
  account (`deleteUserData` deletes `users/{uid}` recursively). A scan that fails gives its
  count back. Over the limit: "That's a lot of receipts for one day. Try again
  tomorrow, or use this phone's reader." Anything new stored per user goes into
  `deleteUserData` (see [Data & sync](data-and-sync.md)).
- A hard monthly spend limit and a budget alert on the Anthropic account. Anthropic doesn't train on API data by default.
- **The scan page says so only near the end** (Dec 11, 2026): it reads the count once when it
  opens (`ReceiptUsageRepository`; `ReceiptScanUsage` mirrors the function's limit and UTC days)
  and, with 5 or fewer left (Dec 14, 2026), the Cloud card's corner badge (normally
  "Recommended") turns into "4 left today", counting down like a traffic light (yellow at 5–4, orange at 3–2, red
  at 1: the colours amounts and onboarding use), with a note right under the card:
  "Cloud scans cost us real money, so everyone gets 10 a day." One badge slot, so the card keeps
  one description. No counter before that: almost nobody scans ten receipts a day, and a visible
  quota makes a free feature feel rationed. At 0 the card is disabled (the system's dimming
  only), its badge a quiet "Back tomorrow" and its description "You've used all 10 of today's
  scans. Each one costs us real money, so see you tomorrow." The page keeps the count up to date after each cloud scan, and an over-the-limit
  answer from the function zeroes it.
- Offline, it's dimmed and disabled: "Needs a connection", with an "Offline" badge.
- The function calls Anthropic through `@anthropic-ai/sdk`, the official SDK (approved Dec 11,
  2026), at low effort: copying a receipt needs care, not deep thought. The key is the Functions
  secret `ANTHROPIC_API_KEY`. The answer is cut to the expected shape and sizes (`cleanScan`)
  before it reaches the app.

### The receipt structure

The same for both readers (`ReceiptScan`):

```
merchant?, place? (what kind of place, per app language; cloud only), currency? (ISO code, if printed or obvious),
lines: [ { name, quantity (whole, 1–99), amount (text, the whole line) } ],
extras: [ { kind: serviceCharge | tip | discount | rounding | other, label, amount (text) } ],
total? (text)
```

- A discount printed under an item counts toward that item's line, not as an extra, when it
  clearly belongs to it.
- Amounts are text, like "1 490" or "12,50". The app parses them with the receipt's currency
  precision (`ReceiptAmount`): with decimals, the last mark is the decimal one unless three
  digits follow it ("1.490" is a thousand and more); forints have none. A line it can't parse
  is kept at 0, so the gap shows in the total check, not dropped.
- A discount is taken off whether or not it's printed with a minus; a rounding goes the way its
  sign says. Each extra has a +/− the user can flip.

## Who had what

The split page's Items tab is person first (Dec 15, 2026, over ticking avatars under every
item, which looked alike and didn't scale to a 15-person squabble):

- **The people strip** sits right under the tabs, only on Items (`BillClaimStrip`), and sticks under the bar once scrolled past: a copy rides in a safe-area bar while stuck, over the system's soft scroll edge blur carried down behind the names by a green-tinted material that fades out below them, with no divider (the soft blur alone stops short of the names, and the hard one draws a line), with the strip in the page left as a placeholder so nothing moves (always pinned at first, Dec 15, but it read as part of the whole page): every member with avatar and
  full name (up to two lines; a first word would be the family name in Hungarian), and a count
  of the items each has. The user is picked to begin with. A line above the items says whose
  turn it is ("Tap what Anna had.").
- **A tap on an item** puts the picked person on it, or takes them off; a unit of a line like
  "2 × Beer" is its own tap. The tick on the row says whether the picked person has it, and the
  row shows who has it on one short line however big the squabble (`ClaimerSummary`): up to
  three avatars and a "+N" circle, then "Everyone", "Everyone but you" (one or two missing), up
  to three names, or two names "and 5 others"; "Who had it?" while nobody does.
- **Everyone** (the people button on each row) puts the whole squabble on a shared plate, or
  takes them all off.
- Items with nobody on them are counted above Add bill, which waits for them.
- Item names wrap, here and on "Look right?", never cut short.
- No "who was there" step and no picker sheet per item: both were weighed and dropped.

## Quantities

- A line with a quantity above 1 becomes **one item per unit** in the bill (`items`, see
  [Bills](bills.md#data-model-planned)); the units carry their line's id (`line`), so they can be
  shown together. The line's
  amount is shared between its units by the leftover rule ([Bills](bills.md#leftover-cents-rule)):
  4 470 Ft for 3 is 1 490 each, 1 000 Ft for 3 is 334 + 333 + 333.
- The Items tab shows them grouped as one line ("3 × Beer"), each unit with its own row of
  avatars to tick ("1 of 3 · 1 490 Ft"). A counter per person was planned, but one row per unit
  lets two people share a single beer the same way as any item (changed Dec 11, 2026). Items
  nobody has claimed are said above Add bill, which waits for them.
- Fractional quantities (1.25 kg of cheese) stay one line, split equally among whoever ticks it.

## Adding up

- The lines and extras are checked against the printed total, in minor units. If they don't
  match, the review page shows the printed total under To pay ("The receipt says"); nothing
  more. Pointing at the likely line was dropped: no rule was reliable enough.
- **The bill's total is always the ticked rows' sum**, whether or not a total was read.
- Not adding up doesn't block anything: the user can fix it or go ahead anyway, and the bill is
  what the lines say. Extras (service charge, discounts) aren't items: **By item** spreads them
  like tax or tip ([Bills](bills.md#modes)).
- Adding up correctly doesn't make the scan right: names swapped between lines still add up.
  That's why the review page is never skipped.

## Choosing the reader

- **Cloud** (Claude underneath) is the page's hero: a bigger card with a cloud and a
  **Recommended** badge in its top corner, saying what it's good at and that an AI service reads the photo and
  doesn't keep it. Both readers are AI, so the icons say where it runs: a cloud, a phone. The
  check mark is each tile's last column, centred and lined up between the two, and the chosen tile is outlined in the accent.
- **The app doesn't name the AI provider** (Dec 11, 2026): the reader is "Cloud", and the card
  says "an AI service". It still says the photo leaves the phone for an AI service, which App
  Review expects to be disclosed. The privacy policy, still to be written before release,
  has to name Anthropic as the processor.
- **On this phone** sits under a **Backup** header as a small, quiet row: "For when there's no
  signal. Free and private, but it makes more mistakes." On a phone that can never run Apple
  Intelligence, the row and its header aren't shown at all. When Apple Intelligence is only
  switched off or still downloading, the row stays, dimmed, with what to do about it.
- **Not remembered.** Every scan starts on Claude, so picking the backup once doesn't make it
  stick. When Claude can't run (no connection, the daily limit) the page starts on the phone's
  reader instead, and a pick that stops working gives way the same way. A reader that can't run
  is dimmed and disabled with the reason. When neither can, the photo buttons give way to
  "Nothing can read it right now, so it's back to typing it in."
- Both readers have strings in `en` and `hu`.

## Deciding afterwards

Results come from two places:

1. **A test set:** 20–30 real receipts, at least half of them Hungarian (supermarket,
   restaurant, long, crumpled), each with its correct lines written down by hand. Each is run
   through both readers. For each reader, count the lines read right, the totals that add up,
   the time taken and the cost. The photos and answers stay local (`design/local/`) because
   they can show real details.
2. **Analytics during the testing phase,** through the `Core/Logging` facade, with no receipt
   content: `receipt_scanned` with the reader, seconds, number of lines, whether it added up,
   how many rows the user edited, and whether they asked the other reader too
   (`AnalyticsEvent.receiptScanned`); `receipt_read_failed` with the reader and the reason.

Then pick: one reader, or one first and the other as the fallback. Record the decision here
with the numbers, and remove the choice (or keep it, if both earned their place).

## Categories

*Built Dec 15, 2026.* The cloud reader gives each line a category, in the same call, from a fixed
list: food, drinks, alcohol, coffee (and tea), sweets, groceries, household, clothing, transport,
stay, entertainment, health, other. Anything else it says reads as other. Each shows as an SF
Symbol on a coloured disc (`ItemCategoryIcon`, the avatar palette) on the review page and the
split page's Items tab, and is stored on the bill's item (`category`, the raw value: never rename
one) so every member sees it. The on-device reader doesn't categorise: its lines, and lines added
by hand, have no icon. Not editable for now.

## Translating foreign receipts

**Status:** Built (Dec 15, 2026). Cloud reader only.

A receipt from a trip abroad ("BIRRA MEDIA", "CSIRKEMELL FIL.") means nothing to half the
table. A bill is read by the whole squabble, and members may use the app in different languages,
so a translation can't simply replace the names: a Hungarian scanning an Italian receipt would
leave Hungarian names for an English-speaking friend. So:

- **The bill keeps the printed names, plus a translation into each app language.** Each item
  carries `translations: { en, hu }` (only languages that differ from the receipt's) and the
  receipt's `language` (ISO 639-1). The cloud reader returns them in the same call that reads the
  receipt, so translation costs no extra scan. Claude spells out receipt abbreviations
  ("FIL." is a fillet) from the photo it is already reading, which a word-for-word translator
  wouldn't. The server cleans them: only the app's languages, no blanks, none that just repeat
  the printed name.
- **Everyone reads in their own language.** The app's language is one of its localizations
  (`AppLanguage`: a phone in Greek reads in English). The review page and the split page's Items
  tab show the names translated into it, by default, with a `TranslationSwitch` pill at the top:
  "Translated from Italian · Show original", and back with "As printed · Translate". No pill when
  nothing is translated into the reader's language. Each page has its own switch.
- **Edits are the user's words.** A line renamed on the review page keeps that name for everyone
  and loses its translations; so does a line added by hand. The merchant's name is never translated.
- **The phone's own reader doesn't translate.** Apple's on-device Translation framework was
  considered: free, but it downloads languages on first use and doesn't know receipt abbreviations.
- Amounts and totals are untouched: translation is names only.

**More languages later.** The translations are a map keyed by language, so adding languages needs
no data change. Writing every language during the scan would slow the read, though, so once there
are more than a few: translate only into the scanner's language while reading (the review page
needs it), and have a small text-only callable fill in another language the first time someone
opens the bill in it, writing it onto the bill for everyone after. Bills from before a language
existed show their printed names in it until then.

## Settled questions

- **Under-18s and the cloud reader** (Dec 11, 2026): Anthropic's own consumer apps are 18+,
  but its usage policy lets API customers serve minors if they add safeguards and say the
  product uses AI. Squabble is a Finance app for adults that holds bank details, and isn't
  aimed at minors. The scan page already says an AI service reads the photo. Revisit if the app
  ever targets under-18s.
- **App Store privacy label** (Dec 11, 2026): the cloud reader sends the photo off the phone,
  and Anthropic may keep API inputs for a limited time (check its current retention terms
  before submitting). So declare **Photos or
  Videos**, used for **App Functionality**, not for tracking. The text recognised on the phone
  goes with it, under **Other User Content**. Neither is stored by Squabble.

## Later

- **Everyone claims their own items.** Share the scanned bill to the squabble, and each member
  ticks what they had on their own phone; the bill is added once every line is claimed. Needs the
  draft bill in Firestore and live updates, so it waits until the one-phone flow has settled.

## Open questions

None for the testing phase. The reader decision waits for the results (see "Deciding
afterwards").
