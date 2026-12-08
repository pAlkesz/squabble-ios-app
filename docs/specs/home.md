# Home & balance

**Status:** Partly built. The tab bar, the layout, balance mood, home currency and the
Squabbles tile are done. Totals convert into the home currency.

## Summary

Home is the first tab: the user's avatar (opens the account page), search, a `+` to start a
squabble, and the **total balance**, which is the net of everything owed in either direction.
Squabbles are pushed like conversations, from home or from the Squabbles tab.

## Decisions

- **A tab bar** (Dec 8, 2026; Oct 2026 had none until there were 3 or more peer
  destinations): Home, Squabbles and People, with a leaderboard to come. See "Tabs".
- **The account page is pushed, not a sheet** (Oct 2026). Its photo picker and payment
  editor would otherwise stack a sheet on a sheet.

## Tabs

Built Dec 8, 2026 (`AppTabView`, `AppTab`), the system's Liquid Glass tab bar, in white:

| Tab | Root |
| --- | --- |
| **Home** | This page |
| **Squabbles** | The full list (`SquabbleListView`, [Groups](groups.md#squabble-pages)) |
| **People** | The People screen (`PeopleView`, [People](people.md#the-people-screen-dec-2026)) |

- **One navigation stack per tab**, each able to push any page (`HomeRoute`,
  `HomeRouteDestination`), so a squabble opens on the tab it was tapped from. A new squabble,
  an account page and an invite link's squabble open on the current tab too.
- **The tab bar shows on each tab's root page only** (Dec 8, 2026): every pushed page hides
  it, so a chat's composer, the account pages and a person's page have the bottom of the
  screen. It goes as a page is pushed and comes back as the stack returns to the root; on an
  interactive swipe back, only once the finger lifts and the pop goes through (a cancelled
  swipe leaves it hidden).
  - Done in UIKit (`tabBarOnlyAtRoot`, `Core/UI/Util`): SwiftUI's
    `toolbarVisibility(.hidden, for: .tabBar)` only switches the bar once the page is up, which
    looked like a glitch, and SwiftUI's tab bar controller ignores UIKit's
    `hidesBottomBarWhenPushed` (tried, Dec 8, 2026: set in time, still shown). Instead each tab's
    navigation controller calls `setTabBarHidden(_:animated:)` on the tab bar controller as its
    stack changes, through a swizzle of its push, pop and `setViewControllers` methods that only
    acts on the tabs' own stacks. The bar fades out at the start of a push rather than sliding
    away with the page, as the system's own Liquid Glass hide does.
- The stores (`GroupsStore`, `PeopleStore`, `RatesStore`, `PreferencesStore`) belong to the
  tab view, which keeps them live while signed in. Signing out empties every stack and goes
  back to Home.
- **Later:** a leaderboard tab ([Games](games.md#leaderboard)); maybe search as the system's
  search tab once it has a destination.

## Total balance

- **Positive** means others owe the user; **negative** means the user owes others.
- Shown in the **home currency**, labelled "Total · <code>".
- **Built (Nov 2026):** the sum of the user's stored balances in squabbles that aren't
  archived (archived ones left out, Dec 8, 2026), with other currencies converted
  at the ECB's latest daily rates (`HomeTotal`, `RatesStore`; see
  [Bills](bills.md#exchange-rates)). Added up exactly and rounded once. Display only: what
  people owe stays in each squabble's currency.
- A converted total isn't marked as approximate (an "≈" was tried and dropped, Nov 2026).
- It's centred between the toolbar and the first tile.
- A currency without a rate is listed under the total instead of guessed. Before any rates have
  arrived that's all of them, except that a lone balance in another currency is the headline
  rather than a zero.

## Balance mood

The backdrop colour reflects the balance (`BalanceMood`). The hue shows which way the
money flows; the saturation shows how much.

| Balance | Colour |
| --- | --- |
| Zero | Petrol (`#1A6670`) |
| Owed, small → large | Pale green → brand green |
| Owing, small → large | Amber → red |

- **Intensity** runs from −1 to 1 on a log scale, so €5, €50 and €250 each read as a
  real step. It reaches full strength at about **€250**.
- Pale green is fully in at about **€6** owed. Amber is fully in at about **€1** owing:
  the midpoint between petrol and amber is a muddy khaki, so debts pass through it
  quickly.
- Amounts are judged in euros at the latest rates. A small rough table
  (`BalanceMood.unitsPerEuro`, e.g. HUF 400) stands in until there are some, or for a currency
  without one.
- This is the one place `Double` is allowed near money: it only picks a colour and never
  changes an amount.

### Where the mood shows

A bright fade always stands for a balance; pages without one stay quiet (Nov 2026).

| Page | Backdrop |
| --- | --- |
| Home | Bright band from the top: the total balance |
| Squabbles tab | A plain slate blue fade (`QuietBackdrop`), a hue no mood uses, so the rows' mood tints stand out (Nov 2026). Plum, cocoa and aubergine waves fought the red and amber rows; petrol looked like the other pages and like "Settled up"; brand green weakened the owed rows; charcoal and graphite were too flat; navy was the runner-up. Rows with a balance are tinted in its mood, here and on home |
| Archived squabbles | The same slate, dimmer and greyer (`QuietBackdrop(tone: .archived)`), for nothing going on there (Dec 2026). Not the account pages' green, which blurred into the owed rows |
| People tab | A violet fade, bright only at the top and deep by the list (`QuietBackdrop(tone: .people)`, Dec 8, 2026), so the tab reads as its own place while the rows' mood colours sit on dark. Brighter than the invitations' purple. Was the squabbles' slate |
| A person's page | The squabble page's corner glow, in the mood of the total with them |
| Invitations | A muted purple fade (`QuietBackdrop(tone: .invitations)`, Dec 8, 2026): not squabbles yet, and a hue no balance mood uses |
| Squabble page | Wavy glow from the top-right corner (a clean diagonal felt too rigid), by the picture: the balance in that squabble |
| Squabble info | The same glow, dimmed |
| Account pages and sheets | Dark brand green (`ProfileBackdrop`) |

The squabble glow doesn't run bottom to top: the newest messages and the composer would
sit on the brightest part, and the keyboard would cover it.

## Tiles

Below the balance, home is a column of **tiles** (`HomeTile`), laid out like Revolut's
home (Nov 2026): a card with its title inside at the top left in a quiet colour, then its
rows. Rows have a 48 pt picture, a title and a grey subtitle, and no chevron.

- **Squabbles** (built): the squabbles the user is in, newest activity first. Each row
  shows the picture, the name, "N members · CODE" and the last activity date; tapping it
  pushes the squabble.
  Only the **3 most recently active** show. The title has a chevron, and a **See all** row
  closes the card when there are more than three; both switch to the **Squabbles tab** (see
  [Groups](groups.md#squabble-pages)). With three or fewer only the chevron leads there, as
  "See all" would show nothing more (Dec 8, 2026; the Invitations tile does the same).
  The user's balance in it shows on the right unless it's zero. Pins don't change the order
  here (they show only in the full list), and archived squabbles are in neither: they're on
  the account page. With only archived ones, the tile shows the empty state.
- **Empty:** a dove, "No squabbles yet", a joke about the peace, and a white **Start a
  squabble** button that zooms the create sheet out of itself (as `+` does).
- The tile stays hidden until the first answer from Firestore, so a returning user never
  sees the empty state flash.
- A squabble that turns up (someone adds you) or moves up (something happened in it) slides
  into place: rows fade and grow in, the others make room (`SquabbleRow.arrival`/`reorder`),
  here and in the full list.

**Tile ideas, undecided** (Nov 2026), roughly by value, all waiting on bills: **You owe /
Owed to you** (the people behind the total, with nudge and pay), **Expenses** (recent bills
across squabbles), **People** (a net balance per person), **Activity**. No quick-action row
like Revolut's: `+` already covers the one main action.

## Home currency

- Stored in `users/{uid}/private/preferences` as `homeCurrency` (an ISO 4217 code).
  Only the owner can read it.
- **Unset means "follow the device"**: `Locale.current.currency`, taken from the phone's
  **Region** setting rather than its language, and falling back to EUR. It's resolved
  when read, so moving abroad updates the default. The field is only written once the
  user picks a currency, and choosing "follow device" clears it.
- The picker lists `Locale.commonISOCurrencyCodes`, sorted by localized name. Search
  matches the code, the name or the country, ignoring case and accents.
- **Flags:** a currency's country is the region its code starts with (HUF → HU,
  EUR → EU), or otherwise the only region that uses it. Currencies shared by several
  countries show a banknote instead. A test fails if a mapped flag asset is missing.
- It's the currency home's total is converted into.

## Placeholders and built entry points

- **Search:** no destination yet. Likely becomes search across squabbles and
  [people](people.md).
- **`+`** opens the create-squabble sheet (see [Groups](groups.md)).
