# Receipt scanning

**Status:** Draft (Dec 11, 2026). Not built. Depends on [Bills](bills.md) and its itemized
bills (`items`, the **By item** split), which aren't built yet either.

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
- **Two ways in** (Dec 11, 2026): a scan button in the chat's composer starts a bill from a
  receipt, and the bill form's amount page has one too, for when typing started first.
- **Out of scope:** users bringing their own API key, and an MCP server so agents can use the
  app (both on the docs' "Later" list) (Dec 11, 2026).

## The flow

1. **Scan a receipt** from the chat's composer (beside Add a bill), or from the bill form's
   amount page. Scanning over a bill form that already has items asks before replacing them.
   The exact look is left to when it's built.
2. **Camera or library.** The camera is the system document scanner, which finds the edges and
   straightens the page (VisionKit, behind a SwiftUI wrapper). The library is the photo picker.
3. **Reading.** The text is recognised on the phone, always, whichever reader is chosen. Then
   the chosen reader turns it into lines. A playful waiting state ("Squinting at the small
   print…"), cancellable.
4. **Review.** One row for each line: name, quantity, amount. Then the extras (service charge,
   tip, discount, rounding) and the total, with the result of "Adding up". Every row can be
   edited, deleted or added. **Read it again with the other one** re-runs the same photo through
   the other reader, so the two can be compared during testing.
5. **Use these** fills the bill form: the total, a title (the shop's name if one was read), the
   currency if one was recognised (otherwise the squabble's), and the items. It opens on the
   **By item** split.

## The readers

### On this phone

- `RecognizeDocumentsRequest` (Vision, iOS 26) gives the text with its layout: lines and table
  rows.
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
- **A daily limit of 10 per user**, counted server-side in a
  functions-only document. Over the limit: "That's a lot of receipts for one day. Try again
  tomorrow, or use this phone's reader." Anything new stored per user goes into
  `deleteUserData` (see [Data & sync](data-and-sync.md)).
- A hard monthly spend limit and a budget alert on the Anthropic account. Anthropic doesn't train on API data by default.
- Offline, it shows dimmed: "Needs a connection".
- Calling Anthropic from the function adds `@anthropic-ai/sdk` to `functions/`. That's a new
  third-party dependency, so it needs approval first.

### The receipt structure

The same for both readers (`ReceiptScan`):

```
merchant?, currency? (ISO code, if printed or obvious), date?,
lines: [ { name, quantity (default 1), unitPrice? (text), amount (text) } ],
extras: [ { kind: serviceCharge | tip | discount | rounding | other, label, amount (text) } ],
total (text)
```

- A discount printed under an item counts toward that item's line, not as an extra, when it
  clearly belongs to it.
- Amounts are text, like "1 490" or "12,50". The app parses them with the receipt's currency
  precision. A line it can't parse gets marked on the review page, not dropped.

## Quantities

- A line with a quantity above 1 becomes **one item per unit** in the bill (`items`, see
  [Bills](bills.md#data-model-planned)), so the bill's data model doesn't change. The line's
  amount is shared between its units by the leftover rule ([Bills](bills.md#leftover-cents-rule)):
  4 470 Ft for 3 is 1 490 each, 1 000 Ft for 3 is 334 + 333 + 333.
- The split page shows them grouped as one line ("3 × Beer") with a counter per person: tap a
  person to take one more unit, and the line shows how many are still unclaimed. A unit
  nobody takes is said above Add bill, like any item nobody took.
- Units can also be shared: two people splitting one beer tick the same unit.
- Fractional quantities (1.25 kg of cheese) stay one line, split equally among whoever ticks it.

## Adding up

- The lines and extras must add up to the total, in minor units. If they do, the review page
  says so quietly. If they don't, it says by how much ("I'm 340 Ft off. Check the lines") and
  points at the likely line when there's an obvious one (one line that's off by exactly the
  difference).
- **No total read:** the sum becomes the total, and the review page says so.
- Not adding up doesn't block anything: the user can fix it or go ahead anyway. The bill form's
  total is then the receipt's total, and **By item** spreads the difference like tax or tip
  ([Bills](bills.md#modes)).
- Adding up correctly doesn't make the scan right: names swapped between lines still add up.
  That's why the review page is never skipped.

## Choosing the reader (testing phase)

- A **Reader** choice on the scan screen: **On this phone** / **Claude (cloud)**. Each option has
  one line on what it means: "Free, private, offline. Can be shaky on long receipts" / "Sends
  the photo to Anthropic to read. Not kept".
- **Remembered on this phone only** (`@AppStorage`). It's a device-local setting and doesn't
  roam. The first default is **Claude** where there's a connection, otherwise the phone's
  reader.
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
   how many rows the user edited, and whether they asked the other reader too.

Then pick: one reader, or one first and the other as the fallback. Record the decision here
with the numbers, and remove the choice (or keep it, if both earned their place).

## Settled questions

- **Under-18s and the cloud reader** (Dec 11, 2026): Anthropic's own consumer apps are 18+,
  but its usage policy lets API customers serve minors if they add safeguards and say the
  product uses AI. Squabble is a Finance app for adults that holds bank details, and isn't
  aimed at minors. The reader choice already says Anthropic reads the photo. Revisit if the app
  ever targets under-18s.
- **App Store privacy label** (Dec 11, 2026): the cloud reader sends the photo off the phone,
  and Anthropic may keep API inputs for a limited time (check its current retention terms
  before submitting). So declare **Photos or
  Videos**, used for **App Functionality**, not for tracking. The text recognised on the phone
  goes with it, under **Other User Content**. Neither is stored by Squabble.

## Open questions

- **`@anthropic-ai/sdk` in `functions/`**: a new third-party dependency, needed for the cloud
  reader. It needs approval before it's added.
