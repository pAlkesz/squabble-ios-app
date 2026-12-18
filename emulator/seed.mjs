// Wipes the local Firestore emulator and fills it with fake people and squabbles.
// Run it again any time to reset. It can only ever talk to this machine: the hosts are set
// here, before the SDK loads, and the project doesn't exist online.
import { createRequire } from "node:module";

const projectId = "demo-squabble";
process.env.FIRESTORE_EMULATOR_HOST = "127.0.0.1:8080";
process.env.FIREBASE_AUTH_EMULATOR_HOST = "127.0.0.1:9099";

const require = createRequire(new URL("../functions/package.json", import.meta.url));
const { initializeApp } = require("firebase-admin/app");
const { getAuth } = require("firebase-admin/auth");
const { getFirestore, Timestamp } = require("firebase-admin/firestore");

initializeApp({ projectId });

const seedRates = {
  AUD: "1.66", BRL: "6.2", CAD: "1.52", CHF: "0.94", CNY: "7.9", CZK: "25", DKK: "7.46", GBP: "0.85",
  HKD: "8.6", HUF: "380", IDR: "18000", ILS: "4.1", INR: "93", ISK: "140", JPY: "165", KRW: "1550",
  MXN: "21", MYR: "4.8", NOK: "11.7", NZD: "1.86", PHP: "64", PLN: "4.3", RON: "4.97", SEK: "11.2",
  SGD: "1.45", THB: "37", TRY: "45", USD: "1.1", ZAR: "20",
  AED: "4.03", ARS: "1750", EGP: "54", KES: "142", MAD: "10.8", NGN: "1490", RSD: "117", SAR: "4.12",
  UAH: "46", VND: "28400",
};
const auth = getAuth();
const db = getFirestore();

// The same people as `EmulatorPerson` in the app. Password for all of them: local emulator
// only, it opens nothing anywhere else.
const password = "squabble-local";
const bank = (id, holderName) => ({ id, kind: "bankAccount", iban: "DE89370400440532013000", holderName });
const people = {
  emma: { name: "Emma Example", persona: "tricklingIn", color: "rose", payment: [bank("e1", "Emma Example")] },
  // Every way to get paid, so the pay page has a list to show.
  anna: { name: "Anna Example", persona: "bigSpender", color: "coral", payment: [
    bank("a1", "Anna Example"),
    { id: "a2", kind: "link", provider: "revolut", username: "annaexample" },
    { id: "a3", kind: "link", provider: "paypal", username: "annaexample" },
    { id: "a4", kind: "link", provider: "wise", username: "annae" },
  ] },
  bela: { name: "Béla Example", persona: "afterPayday", color: "lagoon", payment: [] },
  cili: { name: "Cili Example", persona: "artExpert", color: "plum", payment: [{ id: "c1", kind: "link", provider: "revolut", username: "ciliexample" }] },
  // Shares no squabble with Emma, so she can find him by handle and gets invited by him.
  zoli: { name: "Zoli Stranger", persona: "methodActor", color: "slate", payment: [] },
  // Zoli's friends, in the ski trip Emma is invited to and nowhere else.
  kata: { name: "Kata Stranger", persona: "companyFunded", color: "mustard", payment: [{ id: "k1", kind: "link", provider: "revolut", username: "katastranger" }] },
  miki: { name: "Miki Stranger", persona: "chunkBiter", color: "indigo", payment: [] },
  // A profile and nothing else: every empty page.
  nori: { name: "Nóri Newcomer", persona: "worthWhatYouHave", color: "tangerine", payment: [] },
  // Squabbled with Anna and Béla, and everyone's paid up: people, but nobody owes anybody.
  sanyi: { name: "Sanyi Square", persona: "tooMuchForYou", color: "indigo", payment: [] },
  // Only owed: one side of the People tiles.
  olga: { name: "Olga Owed", persona: "bigSpender", color: "mustard", payment: [] },
  // Only owes: the other side.
  pisti: { name: "Pisti Pays-Later", persona: "debtSpiral", color: "rose", payment: [] },
  dora: { name: "Dóra Example", persona: "debtSpiral", color: "olive", payment: [
    { id: "d1", kind: "link", provider: "paypal", username: "doraexample" },
    { id: "d2", kind: "link", provider: "wise", username: "dorae" },
  ] },
};

// Only there to fill the big squabble: nobody signs in as them.
const crowdNames = [
  "Árvíztűrő Tükörfúrógép-Nagyszentmiklósi", "Bo", "Maximiliana Featherstonehaugh-Cholmondeley", "Dávid", "Eszter 🎉",
  "Ferenc", "Gizi", "Hanna Bartholomew", "Imre", "Judit", "Kata", "Levente", "Márton", "Nóra", "Olivér", "Panni", "Réka",
];
const personas = ["bigSpender", "afterPayday", "methodActor", "worthWhatYouHave", "artExpert", "tooMuchForYou", "chunkBiter", "companyFunded", "debtSpiral", "tricklingIn"];
const colors = ["meadow", "lagoon", "coral", "mustard", "plum", "tangerine", "rose", "indigo", "olive", "slate", "cocoa"];
const crowd = crowdNames.map((_, i) => `crowd${i + 1}`);
crowd.forEach((id, i) => {
  people[id] = { name: crowdNames[i], persona: personas[i % personas.length], color: colors[i % colors.length], payment: [] };
});

const minute = 60_000;
// In minutes, for `ago`.
const hour = 60;
const day = 24 * hour;
const now = Date.now();
const ago = (minutes) => Timestamp.fromMillis(now - minutes * minute);

const profile = (id) => ({
  displayName: people[id].name,
  handle: `${id}_example`,
  avatar: { kind: "persona", persona: people[id].persona, color: people[id].color },
});

const wiped = await fetch(
  `http://${process.env.FIRESTORE_EMULATOR_HOST}/emulator/v1/projects/${projectId}/databases/(default)/documents`,
  { method: "DELETE" },
);
if (!wiped.ok) throw new Error(`Couldn't wipe the emulator: ${wiped.status}`);

for (const id of Object.keys(people).filter((id) => !crowd.includes(id))) {
  const account = { email: `${id}@example.com`, password, displayName: people[id].name };
  try {
    await auth.updateUser(id, account);
  } catch (error) {
    if (error.code !== "auth/user-not-found") throw error;
    await auth.createUser({ uid: id, ...account });
  }
  const { handle } = profile(id);
  await db.doc(`users/${id}`).set({ ...profile(id), createdAt: ago(60 * 24 * 90), updatedAt: ago(60 * 24 * 90) });
  await db.doc(`users/${id}/private/payment`).set({ methods: people[id].payment });
  await db.doc(`handles/${handle}`).set({ uid: id });
}

async function squabble(id, { name, currency, artwork, background, members, deleted = [], createdAt, updatedAt, archivedAt, inviteCode = `local-${id}` }) {
  const entry = (uid, index) => [uid, { ...profile(uid), joinedAt: Timestamp.fromMillis(createdAt.toMillis() + index * minute) }];
  await db.doc(`groups/${id}`).set({
    name,
    currency,
    image: { kind: "artwork", artwork, background },
    createdBy: members[0],
    createdAt,
    updatedAt,
    memberIds: members,
    members: {
      ...Object.fromEntries(members.map(entry)),
      ...Object.fromEntries(deleted.map((uid) => [uid, { deleted: true }])),
    },
    inviteCode,
    ...(archivedAt && { archivedAt }),
  });
  await db.doc(`invites/${inviteCode}`).set({ groupId: id, createdAt });
  // The chat's first line, as `setUpNewGroup` writes it.
  await db.doc(`groups/${id}/messages/started`).set({
    kind: "event", event: "started", authorId: members[0], subjectId: members[0],
    subjectName: people[members[0]]?.name ?? "", createdAt, reactions: {},
  });
  // Members' payment details, as the functions copy them in (docs/specs/groups.md).
  for (const uid of members) await db.doc(`groups/${id}/payments/${uid}`).set({ methods: people[uid].payment });
}

const message = (groupId, id, authorId, text, createdAt, more = {}) =>
  db.doc(`groups/${groupId}/messages/${id}`).set({ authorId, kind: "text", text, createdAt, reactions: {}, ...more });

// Brand new: nothing in it but the three of them.
await squabble("flat", {
  name: "Flat", currency: "HUF", artwork: "suits", background: "peach",
  members: ["anna", "bela", "emma"], createdAt: ago(30), updatedAt: ago(29),
});

// A busy chat: 130 messages, so three pages, over three days.
await squabble("vienna", {
  name: "Vienna weekend", currency: "EUR", artwork: "trio", background: "sky",
  members: ["anna", "bela", "cili", "emma"], createdAt: ago(60 * 24 * 4), updatedAt: ago(5),
});
// Membership lines (docs/specs/chat.md), as the functions write them with each change. The
// name is a copy, for someone no longer on the squabble's lists.
const line = (groupId, id, event, authorId, subjectId, createdAt, subjectName = people[subjectId]?.name ?? "") =>
  db.doc(`groups/${groupId}/messages/${id}`).set({ kind: "event", event, authorId, subjectId, subjectName, createdAt, reactions: {} });
await line("flat", "l1", "added", "anna", "bela", ago(30));
await line("flat", "l2", "added", "anna", "emma", ago(29.5));
await line("flat", "l3", "invited", "emma", "zoli", ago(25));
await line("vienna", "v1", "added", "anna", "bela", ago(4 * day - 2));
await line("vienna", "v2", "invited", "anna", "cili", ago(4 * day - 3));
await line("vienna", "v3", "joined", "cili", "cili", ago(4 * day - 60));
await line("vienna", "v4", "invited", "anna", "dora", ago(4 * day - 70));
await line("vienna", "v5", "declined", "dora", "dora", ago(4 * day - 120));
await line("vienna", "v6", "added", "bela", "emma", ago(4 * day - 125));
await line("vienna", "v7", "invited", "bela", "zoli", ago(4 * day - 130));
await line("vienna", "v8", "withdrawn", "anna", "zoli", ago(4 * day - 135));

const lines = ["Who had the lobster?", "Not me.", "It was definitely you.", "I had a salad.", "A salad with lobster.", "Let's move on.", "Never."];
const authors = ["anna", "bela", "cili", "cili"];
for (let i = 1; i <= 130; i++) {
  const author = authors[i % authors.length];
  const more = {};
  if (i % 17 === 0) more.reactions = { anna: "😂", bela: "🙄" };
  if (i % 23 === 0) more.replyTo = { id: `m${i - 1}`, authorId: authors[(i - 1) % authors.length], preview: `${i - 1}. ${lines[(i - 1) % lines.length]}` };
  await message("vienna", `m${i}`, author, `${i}. ${lines[i % lines.length]}`, ago(5 + (130 - i) * 30), more);
}

// Someone who deleted their account.
await squabble("ghost", {
  name: "Ghosted dinner", currency: "EUR", artwork: "trio", background: "dusk",
  members: ["cili", "anna", "emma"], deleted: ["gone"], createdAt: ago(60 * 24 * 40), updatedAt: ago(60 * 24 * 10),
});
await db.doc("groups/ghost/messages/g1").set({ authorId: "gone", kind: "text", createdAt: ago(60 * 24 * 11), deletedAt: ago(60 * 24 * 10), reactions: {} });
await message("ghost", "g2", "anna", "So who's paying for the dessert now?", ago(60 * 24 * 10));

// Bills; the balances come from the `updateBalances` function, as they would live.
const bill = (groupId, id, currency, title, paidBy, shares, createdAt, more = {}) =>
  db.doc(`groups/${groupId}/bills/${id}`).set({
    title, date: createdAt.toDate().toISOString().slice(0, 10), currency,
    totalMinor: Object.values(shares).reduce((sum, share) => sum + share, 0),
    paidBy, split: "equally", shares, createdBy: paidBy, createdAt, updatedBy: paidBy, updatedAt: createdAt, ...more,
  });
const exactly = { split: "exactly" };
// Payments back; the `updateBalancesForSettlement` function counts them in.
const settlement = (groupId, id, from, to, amountMinor, createdBy, createdAt, more = {}) =>
  db.doc(`groups/${groupId}/settlements/${id}`).set({
    from, to, amountMinor, currency: "EUR", date: createdAt.toDate().toISOString().slice(0, 10),
    createdBy, createdAt, updatedBy: createdBy, updatedAt: createdAt, ...more,
  });

await bill("vienna", "hotel", "EUR", "Hotel", "anna", { anna: 12000, bela: 12000, cili: 12000, emma: 12000 }, ago(2 * day));
await bill("vienna", "opera", "EUR", "Opera, standing", "emma", { anna: 3000, bela: 3000, cili: 3000, emma: 3000 }, ago(1 * day));
await bill("vienna", "lobster", "EUR", "The lobster", "cili", { anna: 3334, bela: 3333, cili: 3333 }, ago(5 * hour));
await bill("vienna", "coffee", "EUR", "Coffee", "bela", { anna: 370, bela: 370 }, ago(3));
// Between two others, recorded by the one who got it.
await settlement("vienna", "bela-hotel", "bela", "anna", 5000, "anna", ago(4 * hour), { reactions: { bela: "🙏" } });
// Cili is deep in debt: someone has to be. The deleted member still owes their share.
await bill("ghost", "wine", "EUR", "Wine, all of it", "anna", { cili: 92000 }, ago(10 * day + 5), exactly);
await bill("ghost", "dinner", "EUR", "Dinner", "emma", { cili: 2500, emma: 2500, gone: 2500 }, ago(12 * day));

// Made up but plausible: the ECB's currencies and a few from the wide source. The scheduled
// function doesn't run here.
await db.doc("rates/latest").set({ base: "EUR", date: new Date(now).toISOString().slice(0, 10), rates: seedRates });

// The rest exist for Emma: one squabble per state a screen can be in.
await squabble("solo", {
  name: "Just me", currency: "EUR", artwork: "suits", background: "sand",
  members: ["emma"], createdAt: ago(10), updatedAt: ago(10),
});

await squabble("square", {
  name: "All square", currency: "EUR", artwork: "trio", background: "mint",
  members: ["emma", "bela"], createdAt: ago(20 * day), updatedAt: ago(1 * day),
});
await bill("square", "cinema", "EUR", "Cinema", "emma", { bela: 1500, emma: 1500 }, ago(3 * day));
await bill("square", "popcorn", "EUR", "Suspiciously expensive popcorn", "bela", { bela: 1500, emma: 1500 }, ago(2 * day));
await message("square", "s1", "bela", "Friendship restored.", ago(1 * day), { reactions: { emma: "❤️" } });

await squabble("red", {
  name: "Ski trip", currency: "EUR", artwork: "trio", background: "storm",
  members: ["anna", "bela", "emma"], createdAt: ago(12 * day), updatedAt: ago(2 * hour),
});
await bill("red", "chalet", "EUR", "Chalet", "anna", { anna: 30000, bela: 30000, emma: 30000 }, ago(5 * day));
await bill("red", "passes", "EUR", "Ski passes", "bela", { anna: 11450, bela: 11450, emma: 11450 }, ago(4 * day));
// Emma paid part of it back; a typo'd one was deleted.
await settlement("red", "typo", "emma", "anna", 1000000, "emma", ago(1 * day + 10), { updatedBy: "emma", updatedAt: ago(1 * day + 5), deletedAt: ago(1 * day + 5) });
await settlement("red", "partial", "emma", "anna", 10000, "emma", ago(1 * day), { reactions: { anna: "🎉" } });
await message("red", "r1", "anna", "Emma, the mountain sends its regards. So does my bank.", ago(2 * hour));

await squabble("small", {
  name: "Coffee run", currency: "EUR", artwork: "suits", background: "peach",
  members: ["cili", "emma"], createdAt: ago(6 * day), updatedAt: ago(6 * hour),
});
await bill("small", "flat-white", "EUR", "Flat white", "cili", { emma: 190 }, ago(6 * hour), exactly);

await squabble("green", {
  name: "Birthday bash", currency: "EUR", artwork: "trio", background: "bubblegum",
  members: ["emma", "anna", "bela", "cili"], createdAt: ago(9 * day), updatedAt: ago(8 * hour),
});
await bill("green", "venue", "EUR", "Venue", "emma", { anna: 8500, bela: 8500, cili: 8500, emma: 8500 }, ago(3 * day));
await bill("green", "cake", "EUR", "Cake the size of a car", "emma", { anna: 3334, bela: 3333, cili: 3333 }, ago(3 * day - 30), exactly);
await message("green", "b1", "bela", "Best party ever. Bill? What bill?", ago(8 * hour), { reactions: { emma: "🙄" } });

await squabble("forint", {
  name: "Forint flat", currency: "HUF", artwork: "suits", background: "teal",
  members: ["bela", "emma", "dora"], createdAt: ago(60 * day), updatedAt: ago(4 * day),
});
await bill("forint", "rent", "HUF", "Rent", "bela", { bela: 120000, emma: 120000, dora: 120000 }, ago(5 * day));
await bill("forint", "power", "HUF", "Electricity", "emma", { bela: 9167, emma: 9166, dora: 9167 }, ago(4 * day));

await squabble("big", {
  name: "The whole extended family reunion, 2026", currency: "EUR", artwork: "trio", background: "lilac",
  members: ["emma", "anna", "bela", ...crowd], createdAt: ago(14 * day), updatedAt: ago(3 * hour),
});
const everyone = ["emma", "anna", "bela", ...crowd];
await bill("big", "barbecue", "EUR", "Barbecue for the entire family, including the cousins nobody invited", "anna", Object.fromEntries(everyone.map((uid) => [uid, 1250])), ago(2 * day));
// Exactly five sharing: every avatar shows, nothing to count.
await bill("big", "pizza", "EUR", "Pizza for the cousins", "bela", Object.fromEntries(["emma", "anna", "bela", "crowd1", "crowd2"].map((uid) => [uid, 1800])), ago(2 * day - 40));
await bill("big", "tent", "EUR", "Tent", "crowd1", Object.fromEntries(everyone.map((uid) => [uid, 900])), ago(2 * day - 20));
await message("big", "f1", "crowd3", "I only had a salad, and I have been waiting two days for somebody to notice that I was charged for the barbecue like everyone else, so I am now saying it here, in writing, in front of the whole family.", ago(4 * hour), { reactions: { anna: "😂", bela: "😂", crowd1: "🙄", crowd4: "❤️" } });
await message("big", "f2", "emma", "Noted.", ago(3 * hour));

await squabble("chat", {
  name: "All talk", currency: "EUR", artwork: "suits", background: "sky",
  members: ["dora", "emma"], createdAt: ago(8 * day), updatedAt: ago(3 * day),
});
await message("chat", "t1", "dora", "Should we plan the trip?", ago(3 * day + 30));
await message("chat", "t2", "emma", "Yes!", ago(3 * day + 20));
await message("chat", "t3", "dora", "So who's booking?", ago(3 * day));

// A busy chat: runs from one person, replies, reactions, a bill in the middle, a deleted
// message, across three days.
await squabble("lake", {
  name: "Lake house", currency: "EUR", artwork: "trio", background: "teal",
  members: ["anna", "emma", "bela", "cili"], createdAt: ago(3 * day), updatedAt: ago(15),
});
const lake = [
  ["l01", "anna", 2 * day + 120, "Lake house is booked! 🏡", { reactions: { emma: "❤️", bela: "😮" } }],
  ["l02", "anna", 2 * day + 119, "Three nights, sleeps six, has a sauna"],
  ["l03", "anna", 2 * day + 118, "And a canoe. Nobody is sinking the canoe this time."],
  ["l04", "bela", 2 * day + 100, "That was one time"],
  ["l05", "bela", 2 * day + 99, "And the canoe started it"],
  ["l06", "cili", 2 * day + 60, "How much per person?"],
  ["l07", "anna", 2 * day + 58, "€150 each, I'll put it in as a bill"],
  ["l08", "emma", 2 * day + 40, "Paying you back the second payday hits", { replyTo: { id: "l07", authorId: "anna", preview: "€150 each, I'll put it in as a bill" } }],
  ["l09", "bela", day + 300, "Who's bringing food?"],
  ["l10", "cili", day + 298, "I'll do breakfasts"],
  ["l11", "cili", day + 297, "Real breakfasts. Not Béla's \"coffee and a sigh\".", { reactions: { anna: "😂", emma: "😂", bela: "🙄" } }],
  ["l12", "bela", day + 250, "Coffee and a sigh is a lifestyle"],
  ["l13", "emma", day + 200, "I'm on snacks 🍿"],
  ["l14", "emma", day + 199, "Large snacks"],
  ["l15", "anna", day + 120, "Someone needs to drive Cili, her car is \"resting\""],
  ["l16", "cili", day + 118, "It's not resting, it's sulking"],
  ["l17", "bela", day + 117, "I'll drive", { replyTo: { id: "l15", authorId: "anna", preview: "Someone needs to drive Cili, her car is \"resting\"" } }],
  ["l18", "anna", 300, "Packing list going up tonight"],
  ["l19", "emma", 240, "Do we need towels?"],
  ["l20", "anna", 238, "Yes. Bring your own, the house ones are crunchy"],
  ["l21", "bela", 120, "Crunchy towels build character"],
  ["l23", "cili", 58, "Ignore that, wrong chat 🙈"],
  ["l24", "emma", 20, "Leaving at 9 on Friday?"],
  ["l25", "anna", 15, "9 sharp. Sharp, Béla.", { reactions: { bela: "👍", emma: "😂", cili: "😂" } }],
];
for (const [id, author, minutesAgo, text, more] of lake) await message("lake", id, author, text, ago(minutesAgo), more);
await db.doc("groups/lake/messages/l22").set({ authorId: "cili", kind: "text", createdAt: ago(60), deletedAt: ago(59), reactions: {} });
await bill("lake", "house", "EUR", "Lake house, 3 nights", "anna", { anna: 15000, emma: 15000, bela: 15000, cili: 15000 }, ago(2 * day + 57));

await squabble("edits", {
  name: "Second thoughts", currency: "EUR", artwork: "trio", background: "sunrise",
  members: ["emma", "cili"], createdAt: ago(15 * day), updatedAt: ago(5 * day),
});
await bill("edits", "taxi", "EUR", "Taxi (corrected twice)", "emma", { cili: 1800, emma: 600 }, ago(6 * day), { ...exactly, updatedBy: "cili", updatedAt: ago(5 * day) });
await bill("edits", "kebab", "EUR", "Kebab", "cili", { cili: 700, emma: 700 }, ago(6 * day - 30), { updatedBy: "emma", updatedAt: ago(5 * day), deletedAt: ago(5 * day) });
await message("edits", "e1", "cili", "…", ago(5 * day + 10));
await db.doc("groups/edits/messages/e2").set({ authorId: "emma", kind: "text", createdAt: ago(5 * day + 5), deletedAt: ago(5 * day), reactions: {} });

await squabble("archived", {
  name: "Old festival", currency: "EUR", artwork: "suits", background: "storm",
  members: ["bela", "emma"], createdAt: ago(200 * day), updatedAt: ago(120 * day), archivedAt: ago(120 * day),
});
await bill("archived", "camping", "EUR", "Camping", "bela", { bela: 2200, emma: 2200 }, ago(125 * day));

// Payments, for the chat and for the squabble lists, where each one's last thing is a payment.
// Emma paid part back: she still owes, and the list says she recorded it.
await squabble("paidback", {
  name: "Concert tickets", currency: "EUR", artwork: "trio", background: "lilac",
  members: ["anna", "emma"], createdAt: ago(5 * day), updatedAt: ago(20),
});
await bill("paidback", "tickets", "EUR", "Concert tickets", "anna", { anna: 6500, emma: 6500 }, ago(5 * day));
await message("paidback", "p1", "anna", "Tickets are in! Pay me whenever. Soon.", ago(5 * day - 2));
await settlement("paidback", "first", "emma", "anna", 4000, "emma", ago(20));
// Dóra paid Emma back in full and recorded it herself: settled, and the list says so.
await squabble("gotpaid", {
  name: "Groceries", currency: "EUR", artwork: "suits", background: "mint",
  members: ["emma", "dora"], createdAt: ago(7 * day), updatedAt: ago(45),
});
await bill("gotpaid", "shop", "EUR", "Big shop", "emma", { emma: 3150, dora: 3150 }, ago(7 * day));
await message("gotpaid", "q1", "emma", "Groceries were 63 €, half is yours", ago(7 * day - 3));
await settlement("gotpaid", "back", "dora", "emma", 3150, "dora", ago(45), { reactions: { emma: "🎉" } });
// Money both ways: Emma paid Anna, Béla paid Emma, Cili paid Anna; the last thing is Cili
// deleting a payment she typed wrong. Emma is still owed a little.
await squabble("bothways", {
  name: "Road trip", currency: "EUR", artwork: "trio", background: "sunrise",
  members: ["emma", "anna", "bela", "cili"], createdAt: ago(10 * day), updatedAt: ago(70),
});
await bill("bothways", "fuel", "EUR", "Fuel", "emma", { emma: 3000, anna: 3000, bela: 3000, cili: 3000 }, ago(10 * day));
await bill("bothways", "hostel", "EUR", "Hostel", "anna", { emma: 4500, anna: 4500, bela: 4500, cili: 4500 }, ago(9 * day));
await message("bothways", "w1", "bela", "Sending you my part, Emma", ago(3 * day));
await settlement("bothways", "bela-emma", "bela", "emma", 3000, "bela", ago(3 * day - 1));
await settlement("bothways", "emma-anna", "emma", "anna", 1500, "emma", ago(2 * day), { reactions: { anna: "👍" } });
await message("bothways", "w2", "anna", "Got it, thanks!", ago(2 * day - 4), { replyTo: { id: "emma-anna", authorId: "emma", preview: "Marked as paid · 15,00 €" } });
await settlement("bothways", "cili-anna", "cili", "anna", 4500, "cili", ago(2 * hour));
await settlement("bothways", "cili-typo", "cili", "anna", 45000, "cili", ago(80), { updatedBy: "cili", updatedAt: ago(70), deletedAt: ago(70) });

// Reminders, getting pettier: Anna has nudged Emma about the lake house three times, the last
// thing there; Emma nudges Béla about pizza, which is the last thing in that one.
const reminder = (groupId, id, to, amountMinor, level, createdBy, createdAt, more = {}) =>
  db.doc(`groups/${groupId}/reminders/${id}`).set({ to, amountMinor, currency: "EUR", level, createdBy, createdAt, ...more });
await reminder("lake", "nudge-1", "emma", 15000, 0, "anna", ago(3 * day));
await reminder("lake", "nudge-2", "emma", 15000, 1, "anna", ago(1 * day), { reactions: { bela: "😂" } });
await reminder("lake", "nudge-3", "emma", 15000, 2, "anna", ago(2));
await squabble("pizza", {
  name: "Pizza night", currency: "EUR", artwork: "trio", background: "peach",
  members: ["emma", "bela", "cili"], createdAt: ago(2 * day), updatedAt: ago(5),
});
await bill("pizza", "pizzas", "EUR", "Pizzas", "emma", { emma: 1400, bela: 1400, cili: 1400 }, ago(2 * day));
await reminder("pizza", "bela-1", "bela", 1400, 0, "emma", ago(1 * day));
await message("pizza", "z1", "bela", "Yes yes, tonight", ago(1 * day - 30));
await reminder("pizza", "bela-2", "bela", 1400, 1, "emma", ago(5), { reactions: { bela: "🙄", cili: "😂" } });

// Several people to settle with at once, for the settle-up list: Emma owes two people (Béla has
// no payment details, Anna has every kind), and three people owe Emma.
await squabble("owetwo", {
  name: "Festival", currency: "EUR", artwork: "trio", background: "dusk",
  members: ["emma", "anna", "bela"], createdAt: ago(4 * day), updatedAt: ago(3 * hour),
});
await bill("owetwo", "tickets", "EUR", "Tickets", "anna", { anna: 3000, emma: 3000 }, ago(4 * day));
await bill("owetwo", "camping", "EUR", "Camping spot", "bela", { bela: 2000, emma: 2000 }, ago(3 * hour));
await squabble("owedthree", {
  name: "Cabin weekend", currency: "EUR", artwork: "suits", background: "teal",
  members: ["emma", "anna", "cili", "dora"], createdAt: ago(6 * day), updatedAt: ago(2 * hour),
});
await bill("owedthree", "cabin", "EUR", "Cabin", "emma", { emma: 3000, anna: 3000, cili: 3000, dora: 3000 }, ago(6 * day));
await bill("owedthree", "wood", "EUR", "Firewood", "emma", { emma: 500, cili: 500, dora: 500 }, ago(2 * hour));

// Emma owes only Béla, who has no payment details: the sheet opens on its empty line.
await squabble("nodetails", {
  name: "Book club", currency: "EUR", artwork: "trio", background: "sand",
  members: ["emma", "bela"], createdAt: ago(3 * day), updatedAt: ago(1 * hour),
});
await bill("nodetails", "books", "EUR", "Books", "bela", { bela: 1200, emma: 1200 }, ago(1 * hour));

// Every way a payment and a reminder can go, in one chat, each payment the full amount the plan
// asked for (the app offers nothing else): Anna nudges Emma, Emma pays and records it; Emma pays
// again and Anna records it; Emma nudges Béla, Béla pays and Emma records it; Béla pays again and
// records it himself. Last, Béla owes Emma 5 € and she nudges him.
await squabble("everyway", {
  name: "Every which way", currency: "EUR", artwork: "trio", background: "bubblegum",
  members: ["emma", "anna", "bela"], createdAt: ago(6 * day), updatedAt: ago(10),
});
await bill("everyway", "dinner", "EUR", "Dinner", "anna", { anna: 2000, emma: 2000 }, ago(6 * day));
await reminder("everyway", "anna-emma", "emma", 2000, 0, "anna", ago(5 * day));
await settlement("everyway", "emma-anna-mine", "emma", "anna", 2000, "emma", ago(5 * day - 60));
await bill("everyway", "lunch", "EUR", "Lunch", "anna", { anna: 1500, emma: 1500 }, ago(4 * day));
await settlement("everyway", "emma-anna-hers", "emma", "anna", 1500, "anna", ago(4 * day - 90), { reactions: { emma: "🙏" } });
await bill("everyway", "shop", "EUR", "Groceries", "emma", { emma: 2000, bela: 2000 }, ago(3 * day));
await reminder("everyway", "emma-bela", "bela", 2000, 0, "emma", ago(2 * day));
await settlement("everyway", "bela-emma-mine", "bela", "emma", 2000, "emma", ago(2 * day - 60));
await bill("everyway", "taxi", "EUR", "Taxi", "emma", { emma: 1500, bela: 1500 }, ago(1 * day));
await settlement("everyway", "bela-emma-his", "bela", "emma", 1500, "bela", ago(3 * hour));
await message("everyway", "e1", "bela", "Taxi paid. We're square, right?", ago(3 * hour - 2));
await bill("everyway", "snacks", "EUR", "Snacks", "emma", { emma: 500, bela: 500 }, ago(30));
await reminder("everyway", "emma-bela-2", "bela", 500, 0, "emma", ago(10), { reactions: { bela: "🙄" } });

// Replies every way, for comparing the bubbles: Emma answers Anna, Anna answers Emma, Béla
// answers Anna, Emma answers herself, and replies to a bill and to a payment.
await squabble("replies", {
  name: "Reply all", currency: "EUR", artwork: "trio", background: "lilac",
  members: ["emma", "anna", "bela"], createdAt: ago(1 * day), updatedAt: ago(1),
});
const quote = (id, authorId, preview) => ({ replyTo: { id, authorId, preview } });
await message("replies", "r01", "anna", "Who's up for the market on Saturday?", ago(60));
await message("replies", "r02", "emma", "Me! If there's coffee involved", ago(58), quote("r01", "anna", "Who's up for the market on Saturday?"));
await message("replies", "r03", "emma", "Also I can drive, the car is back from the garage", ago(57));
await message("replies", "r04", "anna", "Finally. Was it the gearbox in the end?", ago(55), quote("r03", "emma", "Also I can drive, the car is back from the garage"));
await message("replies", "r05", "bela", "Count me in, I'll bring the big bags", ago(50), quote("r01", "anna", "Who's up for the market on Saturday?"));
await message("replies", "r06", "emma", "It was the gearbox. And the clutch. And my savings", ago(45), quote("r04", "anna", "Finally. Was it the gearbox in the end?"));
await message("replies", "r07", "emma", "Correction: my former savings", ago(44), quote("r06", "emma", "It was the gearbox. And the clutch. And my savings"));
await bill("replies", "petrol", "EUR", "Petrol", "emma", { emma: 1000, anna: 1000, bela: 1000 }, ago(30));
await message("replies", "r08", "anna", "Thanks for driving, sending it now", ago(25), quote("petrol", "emma", "Petrol · 30,00 €"));
await settlement("replies", "anna-petrol", "anna", "emma", 1000, "anna", ago(20));
await message("replies", "r09", "emma", "Got it, thank you!", ago(2), quote("anna-petrol", "anna", "Marked as paid · 10,00 €"));

// An open bill (docs/specs/claiming.md): Anna posted the receipt for everyone to claim. She and
// Cili have picked, Emma and Béla haven't; the function works out the shares from the claims.
await squabble("tapas", {
  name: "Tapas night", currency: "EUR", artwork: "trio", background: "sunrise",
  members: ["anna", "emma", "bela", "cili"], createdAt: ago(2 * day), updatedAt: ago(15),
});
const tapasItems = [
  { id: "bravas", name: "Patatas bravas", amountMinor: 650, sharedBy: [], category: "food" },
  { id: "croq-1", name: "Croquetas", amountMinor: 450, sharedBy: [], line: "croq", category: "food" },
  { id: "croq-2", name: "Croquetas", amountMinor: 450, sharedBy: [], line: "croq", category: "food" },
  { id: "sangria", name: "Sangria, jug", amountMinor: 2400, sharedBy: [], category: "alcohol" },
  { id: "gambas", name: "Gambas al ajillo", amountMinor: 1290, sharedBy: [], category: "food" },
  { id: "tortilla", name: "Tortilla", amountMinor: 850, sharedBy: [], category: "food" },
];
await bill("tapas", "receipt", "EUR", "Bar Pepito", "anna", { anna: 6590 }, ago(20), {
  split: "byItem", items: tapasItems, open: true, claims: { anna: ["bravas", "croq-1"], cili: ["sangria", "croq-2"] },
});
await message("tapas", "t1", "anna", "Pick what you had, I'm not doing this for you", ago(18));

// Zoli's ski trip: Emma's not in it, only invited (below).
await squabble("slopes", {
  name: "Ski trip, allegedly", currency: "EUR", artwork: "trio", background: "storm",
  members: ["zoli", "kata", "miki"], createdAt: ago(5 * day), updatedAt: ago(40),
});
await line("slopes", "x1", "added", "zoli", "kata", ago(5 * day - 1));
await line("slopes", "x2", "added", "zoli", "miki", ago(5 * day - 2));
await line("slopes", "x3", "invited", "kata", "cili", ago(5 * day - 10));
await line("slopes", "x4", "declined", "cili", "cili", ago(4 * day));
await line("slopes", "x5", "added", "zoli", "nandi", ago(3 * day + 30), "Nándi Freeloader");
await line("slopes", "x6", "removed", "zoli", "nandi", ago(3 * day), "Nándi Freeloader");
await line("slopes", "x7", "joined", "pista", "pista", ago(3 * day - 20), "Pista Stranger");
await line("slopes", "x8", "left", "pista", "pista", ago(2 * day + 70), "Pista Stranger");
await message("slopes", "y1", "kata", "Booked the chalet. It has a sauna and questionable Wi-Fi.", ago(2 * day + 60));
await message("slopes", "y2", "miki", "Do we really need the sauna", ago(2 * day + 50));
await message("slopes", "y3", "zoli", "We need the sauna.", ago(2 * day + 45), { reactions: { kata: "👍" } });
await bill("slopes", "chalet", "EUR", "Chalet, three nights", "kata", { zoli: 20000, kata: 20000, miki: 20000 }, ago(2 * day + 40));
await bill("slopes", "passes", "EUR", "Lift passes", "zoli", { zoli: 15500, kata: 15500, miki: 15500 }, ago(1 * day));
await message("slopes", "y4", "miki", "I'll pay you back after payday. Which payday is unspecified.", ago(1 * day - 10), { reactions: { zoli: "🙄", kata: "😂" } });
await message("slopes", "y5", "zoli", "Inviting Emma, she knows a guy with a car", ago(40));

// Enough people both ways for the People tiles to name three and stack the rest: four owe Emma,
// the biggest with a long name, and she owes five. One squabble each way, so the settle-up plans
// route every payment through Emma rather than between the others.
await squabble("lentout", {
  name: "Ski rental", currency: "EUR", artwork: "suits", background: "storm",
  members: ["emma", "crowd3", "crowd8"], createdAt: ago(9 * day), updatedAt: ago(5 * day),
});
await bill("lentout", "rental", "EUR", "Skis, boots, the lot", "emma", { crowd3: 40000, crowd8: 4500 }, ago(5 * day), exactly);
await squabble("borrowed", {
  name: "Wedding gift", currency: "EUR", artwork: "trio", background: "sunrise",
  members: ["emma", "crowd6", "crowd10", "crowd12"], createdAt: ago(8 * day), updatedAt: ago(4 * day),
});
await bill("borrowed", "vase", "EUR", "The vase", "crowd6", { emma: 3000 }, ago(6 * day), exactly);
await bill("borrowed", "card", "EUR", "Card and wrapping", "crowd10", { emma: 2000 }, ago(5 * day), exactly);
await bill("borrowed", "flowers", "EUR", "Flowers", "crowd12", { emma: 1500 }, ago(4 * day), exactly);

// Sanyi paid for everyone and they've both paid him back: settled.
await squabble("allsquare", {
  name: "Bowling", currency: "EUR", artwork: "trio", background: "mint",
  members: ["sanyi", "anna", "bela"], createdAt: ago(5 * day), updatedAt: ago(1 * day),
});
await bill("allsquare", "lanes", "EUR", "Lanes and shoes", "sanyi", { sanyi: 1500, anna: 1500, bela: 1500 }, ago(4 * day));
await settlement("allsquare", "anna-paid", "anna", "sanyi", 1500, "anna", ago(2 * day));
await settlement("allsquare", "bela-paid", "bela", "sanyi", 1500, "sanyi", ago(1 * day));

// Olga paid for everyone; Pisti let everyone pay for him.
await squabble("olgapaid", {
  name: "Karaoke night", currency: "EUR", artwork: "trio", background: "lilac",
  members: ["olga", "anna", "bela", "cili"], createdAt: ago(3 * day), updatedAt: ago(2 * day),
});
await bill("olgapaid", "room", "EUR", "Private room", "olga", { olga: 2000, anna: 2000, bela: 2000, cili: 2000 }, ago(2 * day));
await squabble("pistiowes", {
  name: "Road trip", currency: "EUR", artwork: "suits", background: "sunrise",
  members: ["pisti", "anna", "bela"], createdAt: ago(6 * day), updatedAt: ago(4 * day),
});
await bill("pistiowes", "fuel", "EUR", "Fuel", "anna", { pisti: 3000, anna: 3000, bela: 3000 }, ago(5 * day));
await bill("pistiowes", "tolls", "EUR", "Tolls", "bela", { pisti: 1200, anna: 1200, bela: 1200 }, ago(4 * day));

// What the app writes with each message and bill: the newest one, for the squabble lists.
for (const group of (await db.collection("groups").get()).docs) {
  const events = [];
  for (const m of (await group.ref.collection("messages").get()).docs) {
    const data = m.data();
    // Membership lines aren't activity.
    if (data.kind === "event") continue;
    events.push({ at: data.createdAt.toMillis(), activity: data.deletedAt
      ? { kind: "messageDeleted", by: data.authorId, id: m.id }
      : { kind: "message", by: data.authorId, id: m.id, text: data.text.slice(0, 120) } });
  }
  for (const b of (await group.ref.collection("bills").get()).docs) {
    const data = b.data();
    const kind = data.deletedAt ? "billDeleted" : data.updatedAt.isEqual(data.createdAt) ? "billAdded" : "billEdited";
    const money = data.deletedAt ? {} : { amountMinor: data.totalMinor, currency: data.currency, from: data.paidBy, shares: data.shares };
    events.push({ at: data.updatedAt.toMillis(), activity: { kind, by: data.updatedBy, id: b.id, text: data.title, ...money } });
  }
  for (const p of (await group.ref.collection("settlements").get()).docs) {
    const data = p.data();
    events.push({ at: data.updatedAt.toMillis(), activity: {
      kind: data.deletedAt ? "settlementDeleted" : "settlementAdded", by: data.updatedBy, id: p.id,
      amountMinor: data.amountMinor, currency: data.currency, from: data.from, to: data.to,
    } });
  }
  for (const r of (await group.ref.collection("reminders").get()).docs) {
    const data = r.data();
    events.push({ at: data.createdAt.toMillis(), activity: { kind: "reminderSent", by: data.createdBy, id: r.id, text: data.to } });
  }
  const latest = events.sort((a, b) => b.at - a.at)[0];
  if (latest) await group.ref.update({ lastActivity: latest.activity });
}

const moreInvitations = [
  ["birthday", "Kata's 30th (she says 25)", "trio", "bubblegum", ["kata", "miki"], "kata", 50, [["kata", "Dress code: bring a gift."], ["miki", "Is cash a gift"]]],
  ["barbecue", "Miki's barbecue", "suits", "peach", ["miki", "zoli"], "miki", 6 * hour, [["miki", "I'm buying the meat, you're buying everything else."]]],
  ["books", "Book club (nobody reads)", "trio", "lilac", ["kata"], "kata", 1 * day, []],
  ["padel", "Padel, Thursdays", "suits", "teal", ["zoli", "kata"], "zoli", 3 * day, [["zoli", "Court's booked. Rackets are your problem."]]],
];

// Invitations (docs/specs/groups.md, "Adding people"): Zoli invites Emma to his squabble, and
// Emma has invited Zoli to the flat, so it lists him as invited.
await squabble("stranger", {
  name: "Zoli's housewarming", currency: "HUF", artwork: "trio", background: "sunrise",
  members: ["zoli"], createdAt: ago(2 * day), updatedAt: ago(2 * day),
});
const invite = async (groupId, uid, by, name, at) => {
  const group = await db.doc(`groups/${groupId}`).get();
  await db.doc(`users/${uid}/invitations/${groupId}`).set({
    name, image: group.get("image"), memberCount: (group.get("memberIds") ?? []).length,
    invitedBy: by, invitedByName: people[by].name, invitedByAvatar: profile(by).avatar, invitedAt: at,
  });
  await db.doc(`groups/${groupId}`).update({ [`invited.${uid}`]: { ...profile(uid), invitedBy: by, invitedAt: at } });
};
await invite("stranger", "emma", "zoli", "Zoli's housewarming", ago(3 * hour));
await invite("flat", "zoli", "emma", "Flat", ago(25));
// An invitation into a squabble that's been going for days, for the read-only look inside.
// Its lastActivity was set above, before the invitation.
await invite("slopes", "emma", "zoli", "Ski trip, allegedly", ago(35));
await line("slopes", "x9", "invited", "zoli", "emma", ago(35));
// A few more, so home's Invitations tile has more than it shows and the full page has
// something to answer in bulk.
for (const [id, name, artwork, background, members, by, at, chat] of moreInvitations) {
  await squabble(id, { name, currency: "EUR", artwork, background, members, createdAt: ago(at + 2 * day), updatedAt: ago(at) });
  for (const [i, [author, text]] of chat.entries()) await message(id, `c${i}`, author, text, ago(at + 60 - i * 10));
  await invite(id, "emma", by, name, ago(at));
  await line(id, "i1", "invited", by, "emma", ago(at));
}

// People lists, as `linkPeople` keeps them. The functions emulator would build them too, from
// the writes above, but not before this script ends.
const { linkAllPeople } = require("./lib/people.js");
await linkAllPeople(db);

// The Objection! questions: the local bank if there is one, else the committed sample.
const { defaultBank, importTrivia } = await import("../trivia/import.mjs");
const { readFileSync } = await import("node:fs");
await importTrivia(db, JSON.parse(readFileSync(defaultBank(), "utf8")));

console.log(`Seeded ${Object.keys(people).length} people and ${30 + moreInvitations.length} squabbles. Sign in as Emma to see them all.`);
