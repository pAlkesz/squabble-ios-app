import { assertFails, assertSucceeds } from "@firebase/rules-unit-testing";
import {
  addDoc, arrayRemove, arrayUnion, collection, deleteDoc, deleteField, doc, getDoc, getDocs, limit, orderBy, query,
  serverTimestamp, setDoc, Timestamp, updateDoc, where, writeBatch,
} from "firebase/firestore";
import { after, before, beforeEach, describe, test } from "node:test";
import { artwork, avatar, entry, group, joinedAt, message, seed, startEnvironment } from "./helpers.mjs";

let environment, anna, bela, cili, guest;

before(async () => {
  environment = await startEnvironment();
  anna = environment.authenticatedContext("anna").firestore();
  bela = environment.authenticatedContext("bela").firestore();
  cili = environment.authenticatedContext("cili").firestore();
  guest = environment.unauthenticatedContext().firestore();
});
beforeEach(() => environment.clearFirestore());
after(() => environment.cleanup());

const url = "https://firebasestorage.googleapis.com:443/v0/x";
const long = "x".repeat(101);
/** Avatars that must be refused wherever one is stored (for anna). */
const badAvatars = {
  "no avatar": "bird",
  "unknown kind": { kind: "emoji" },
  "preset with extras": { kind: "preset", preset: "coral", extra: 1 },
  "unknown preset": { kind: "preset", preset: "neon" },
  "persona with extras": { ...avatar, extra: 1 },
  "persona id of the wrong shape": { ...avatar, persona: "../x" },
  "persona id that isn't text": { ...avatar, persona: 1 },
  "unknown persona colour": { ...avatar, color: "neon" },
  "photo with extras": { kind: "photo", path: "avatars/anna/a.jpg", url, extra: 1 },
  "photo path that isn't text": { kind: "photo", path: 1, url },
  "photo from another folder": { kind: "photo", path: "avatars/bela/a.jpg", url },
  "photo hosted elsewhere": { kind: "photo", path: "avatars/anna/a.jpg", url: "https://example.com/x" },
  "photo address that isn't text": { kind: "photo", path: "avatars/anna/a.jpg", url: 1 },
};

const profile = (handle, more = {}) => ({
  displayName: "Anna", handle, avatar, createdAt: serverTimestamp(), updatedAt: serverTimestamp(), ...more,
});

function onboard(db, uid, handle, more) {
  const batch = writeBatch(db);
  batch.set(doc(db, `handles/${handle}`), { uid });
  batch.set(doc(db, `users/${uid}`), profile(handle, more));
  return batch.commit();
}

describe("profiles and handles", () => {
  test("onboarding claims a handle with the profile", () => assertSucceeds(onboard(anna, "anna", "anna_x")));
  test("not for someone else", () => assertFails(onboard(anna, "bela", "anna_x")));
  test("not with extra fields", () => assertFails(onboard(anna, "anna", "anna_x", { admin: true })));
  test("not with an invalid handle", () => assertFails(onboard(anna, "anna", "Anna!")));
  for (const [name, bad] of Object.entries(badAvatars)) {
    test(`not with: ${name}`, () => assertFails(onboard(anna, "anna", "anna_x", { avatar: bad })));
  }
  test("with each kind of avatar", async () => {
    await assertSucceeds(onboard(anna, "anna", "anna_x", { avatar: { kind: "preset", preset: "coral" } }));
    await assertSucceeds(updateDoc(doc(anna, "users/anna"), { avatar: { kind: "photo", path: "avatars/anna/a.jpg", url } }));
  });
  test("not with a bad name or handle field", async () => {
    await assertFails(onboard(anna, "anna", "anna_x", { displayName: long }));
    await assertFails(onboard(anna, "anna", "anna_x", { displayName: ["a"] }));
    await assertFails(onboard(anna, "anna", "anna_x", { handle: 1 }));
  });
  test("not with a malformed handle lock", async () => {
    const claim = (lock) => {
      const batch = writeBatch(anna);
      batch.set(doc(anna, "handles/anna_x"), lock);
      batch.set(doc(anna, "users/anna"), profile("anna_x"));
      return batch.commit();
    };
    await assertFails(claim({ uid: "anna", extra: 1 }));
    await assertFails(claim({ uid: "bela" }));
  });
  test("not claiming a handle for someone else", async () => {
    await seed(environment, { "users/anna": profile("anna_x") });
    await assertFails(setDoc(doc(anna, "handles/anna_x"), { uid: "bela" }));
  });

  test("a profile needs its handle, and a handle its profile", async () => {
    await assertFails(setDoc(doc(anna, "users/anna"), profile("anna_x")));
    await assertFails(setDoc(doc(anna, "handles/anna_x"), { uid: "anna" }));
  });

  test("a taken handle can't be taken over", async () => {
    await seed(environment, { "handles/anna_x": { uid: "anna" }, "users/anna": { ...profile("anna_x"), createdAt: joinedAt, updatedAt: joinedAt } });
    await assertFails(onboard(bela, "bela", "anna_x"));
    await assertFails(updateDoc(doc(anna, "handles/anna_x"), { uid: "bela" }));
    await assertFails(deleteDoc(doc(bela, "handles/anna_x")));
    await assertSucceeds(deleteDoc(doc(anna, "handles/anna_x")));
  });

  test("profiles are readable by anyone signed in, writable by their owner", async () => {
    await seed(environment, { "handles/anna_x": { uid: "anna" }, "users/anna": profile("anna_x") });
    await assertSucceeds(getDoc(doc(bela, "users/anna")));
    await assertFails(getDoc(doc(guest, "users/anna")));
    await assertSucceeds(updateDoc(doc(anna, "users/anna"), { displayName: "Anna B" }));
    await assertFails(updateDoc(doc(bela, "users/anna"), { displayName: "Hacked" }));
    await assertFails(updateDoc(doc(anna, "users/anna"), { displayName: "" }));
  });
});

describe("private documents", () => {
  test("payment details are the owner's alone", async () => {
    await assertSucceeds(setDoc(doc(anna, "users/anna/private/payment"), { methods: [] }));
    await assertSucceeds(getDoc(doc(anna, "users/anna/private/payment")));
    await assertFails(getDoc(doc(bela, "users/anna/private/payment")));
    await assertFails(setDoc(doc(bela, "users/anna/private/payment"), { methods: [] }));
  });
  test("at most five payment methods", () =>
    assertFails(setDoc(doc(anna, "users/anna/private/payment"), { methods: [1, 2, 3, 4, 5, 6] })));
  test("payment holds methods and nothing else", async () => {
    await assertFails(setDoc(doc(anna, "users/anna/private/payment"), { methods: [], extra: 1 }));
    await assertFails(setDoc(doc(anna, "users/anna/private/payment"), { methods: { a: 1 } }));
  });
  test("preferences hold a currency or nothing", async () => {
    const preferences = doc(anna, "users/anna/private/preferences");
    await assertSucceeds(setDoc(preferences, { homeCurrency: "HUF" }));
    await assertSucceeds(setDoc(preferences, {}));
    await assertFails(setDoc(preferences, { homeCurrency: "forint" }));
    await assertFails(setDoc(preferences, { homeCurrency: "HUF", extra: 1 }));
    await assertFails(setDoc(doc(anna, "users/anna/private/other"), {}));
  });
  test("preferences hold up to 50 pinned squabbles", async () => {
    const preferences = doc(anna, "users/anna/private/preferences");
    await assertSucceeds(setDoc(preferences, { homeCurrency: "HUF", pinnedGroupIds: ["g"] }));
    await assertSucceeds(setDoc(preferences, { pinnedGroupIds: [] }));
    await assertFails(setDoc(preferences, { pinnedGroupIds: Array.from({ length: 51 }, (_, i) => `g${i}`) }));
    await assertFails(setDoc(preferences, { pinnedGroupIds: "g" }));
  });
  test("preferences hold up to 50 pinned people", async () => {
    const preferences = doc(anna, "users/anna/private/preferences");
    await assertSucceeds(setDoc(preferences, { pinnedGroupIds: ["g"], pinnedPersonIds: ["bela"] }));
    await assertFails(setDoc(preferences, { pinnedPersonIds: Array.from({ length: 51 }, (_, i) => `p${i}`) }));
    await assertFails(setDoc(preferences, { pinnedPersonIds: "bela" }));
    await assertFails(setDoc(preferences, { pinnedPeople: ["bela"] }));
  });
});

describe("people and invitations", () => {
  beforeEach(() => seed(environment, {
    "users/anna/people/bela": { ...entry("bela"), firstSharedAt: joinedAt, lastSharedAt: joinedAt },
    "users/anna/invitations/g": { name: "Flat", invitedBy: "bela", invitedByName: "bela", invitedAt: joinedAt },
  }));

  test("the owner reads their People list, nobody else does", async () => {
    await assertSucceeds(getDoc(doc(anna, "users/anna/people/bela")));
    await assertSucceeds(getDocs(query(collection(anna, "users/anna/people"), orderBy("lastSharedAt", "desc"))));
    await assertFails(getDoc(doc(bela, "users/anna/people/bela")));
    await assertFails(getDoc(doc(guest, "users/anna/people/bela")));
  });
  test("nobody writes a People list from the app", async () => {
    await assertFails(setDoc(doc(anna, "users/anna/people/cili"), entry("cili")));
    await assertFails(updateDoc(doc(anna, "users/anna/people/bela"), { displayName: "x" }));
    await assertFails(deleteDoc(doc(anna, "users/anna/people/bela")));
    await assertFails(setDoc(doc(bela, "users/anna/people/bela"), entry("bela")));
  });
  test("the owner reads and declines their invitations", async () => {
    await assertSucceeds(getDocs(collection(anna, "users/anna/invitations")));
    await assertFails(getDoc(doc(bela, "users/anna/invitations/g")));
    await assertFails(deleteDoc(doc(bela, "users/anna/invitations/g")));
    await assertSucceeds(deleteDoc(doc(anna, "users/anna/invitations/g")));
  });
  test("nobody sends or edits an invitation from the app", async () => {
    await assertFails(setDoc(doc(bela, "users/anna/invitations/h"), { name: "Trip", invitedBy: "bela" }));
    await assertFails(setDoc(doc(anna, "users/anna/invitations/h"), { name: "Trip", invitedBy: "bela" }));
    await assertFails(updateDoc(doc(anna, "users/anna/invitations/g"), { name: "Trip" }));
  });
});

describe("receipt scan usage", () => {
  beforeEach(() => seed(environment, { "users/anna/usage/receiptScans": { day: "2026-12-11", count: 3 } }));

  test("the owner reads their scan count, nobody else does", async () => {
    await assertSucceeds(getDoc(doc(anna, "users/anna/usage/receiptScans")));
    await assertFails(getDoc(doc(bela, "users/anna/usage/receiptScans")));
    await assertFails(getDoc(doc(guest, "users/anna/usage/receiptScans")));
  });
  test("nobody changes it from the app", async () => {
    await assertFails(setDoc(doc(anna, "users/anna/usage/receiptScans"), { day: "2026-12-11", count: 0 }));
    await assertFails(deleteDoc(doc(anna, "users/anna/usage/receiptScans")));
  });
});

describe("squabbles: reading", () => {
  beforeEach(() => seed(environment, { "groups/g": group(), "invites/code": { groupId: "g" } }));

  test("members only", async () => {
    await assertSucceeds(getDoc(doc(bela, "groups/g")));
    await assertFails(getDoc(doc(cili, "groups/g")));
    await assertFails(getDoc(doc(guest, "groups/g")));
  });
  test("the home query works, listing everything doesn't", async () => {
    await assertSucceeds(getDocs(query(collection(anna, "groups"), where("memberIds", "array-contains", "anna"))));
    await assertFails(getDocs(query(collection(cili, "groups"), where("memberIds", "array-contains", "anna"))));
    await assertFails(getDocs(collection(anna, "groups")));
  });
  test("someone invited reads it, and its chat, but writes nothing", async () => {
    await seed(environment, {
      "groups/asked": group({ invited: { cili: { ...entry("cili"), invitedBy: "anna", invitedAt: joinedAt } } }),
      "groups/asked/messages/m": message("anna"),
    });
    await assertSucceeds(getDoc(doc(cili, "groups/asked")));
    await assertSucceeds(getDocs(collection(cili, "groups/asked/messages")));
    await assertSucceeds(getDocs(collection(cili, "groups/asked/bills")));
    await assertFails(getDocs(collection(cili, "groups/g/messages")));
    await assertFails(setDoc(doc(cili, "groups/asked/messages/new"), message("cili", { createdAt: serverTimestamp() })));
    await assertFails(updateDoc(doc(cili, "groups/asked/messages/m"), { "reactions.cili": "👍" }));
  });
  test("payment details: members read them, someone invited doesn't, nobody writes them", async () => {
    await seed(environment, {
      "groups/asked": group({ invited: { cili: { ...entry("cili"), invitedBy: "anna", invitedAt: joinedAt } } }),
      "groups/asked/payments/anna": { methods: [] },
    });
    await assertSucceeds(getDoc(doc(bela, "groups/asked/payments/anna")));
    await assertSucceeds(getDocs(collection(bela, "groups/asked/payments")));
    await assertFails(getDoc(doc(cili, "groups/asked/payments/anna")));
    await assertFails(getDocs(collection(cili, "groups/asked/payments")));
    await assertFails(setDoc(doc(anna, "groups/asked/payments/anna"), { methods: [] }));
  });
  test("invites are for the server only", async () => {
    await assertFails(getDoc(doc(anna, "invites/code")));
    await assertFails(setDoc(doc(anna, "invites/mine"), { groupId: "g" }));
  });
});

describe("squabbles: creating", () => {
  const fresh = (more = {}) => ({
    ...group(),
    createdAt: serverTimestamp(),
    updatedAt: serverTimestamp(),
    memberIds: ["anna"],
    members: { anna: { ...entry("anna"), joinedAt: serverTimestamp() } },
    ...more,
  });
  const create = (more) => setDoc(doc(anna, "groups/new"), fresh(more));

  test("alone works", () => assertSucceeds(create()));
  test("as someone else", () => assertFails(create({ createdBy: "bela" })));
  test("without being in it", () => assertFails(create({ memberIds: ["bela"], members: { bela: entry("bela") } })));
  test("with an invite code", () => assertFails(create({ inviteCode: "mine-mine" })));
  test("with balances", () => assertFails(create({ balances: { anna: 100 } })));
  test("already archived", () => assertFails(create({ archivedAt: serverTimestamp() })));
  test("with an empty name", () => assertFails(create({ name: "" })));
  test("with a made-up currency shape", () => assertFails(create({ currency: "euro" })));
  test("backdated", () => assertFails(create({ createdAt: joinedAt })));
  test("with an emoji picture", () => assertFails(create({ image: { kind: "emoji", emoji: "x", color: "coral" } })));
  test("with an unknown background", () => assertFails(create({ image: { ...artwork, background: "neon" } })));
  const withBela = { memberIds: ["anna", "bela"], members: { ...fresh().members, bela: entry("bela") } };
  const known = (uid) => seed(environment, { [`users/anna/people/${uid}`]: { ...entry(uid), firstSharedAt: joinedAt, lastSharedAt: joinedAt } });
  test("with someone off your People list works", async () => {
    await known("bela");
    await assertSucceeds(create(withBela));
  });
  test("with someone you've never squabbled with", () => assertFails(create(withBela)));
  test("with two more people, even known ones", async () => {
    await known("bela");
    await known("cili");
    await assertFails(create({ memberIds: ["anna", "bela", "cili"], members: { ...withBela.members, cili: entry("cili") } }));
  });
  test("with a malformed entry for them", async () => {
    await known("bela");
    await assertFails(create({ ...withBela, members: { ...withBela.members, bela: { ...entry("bela"), deleted: true } } }));
  });
  test("with bad names and currencies", async () => {
    await assertFails(create({ name: long }));
    await assertFails(create({ name: ["Flat"] }));
    await assertFails(create({ currency: 1 }));
  });
  test("with activity in the past", () => assertFails(create({ updatedAt: joinedAt })));
  test("with a mismatched member list", async () => {
    const both = { ...fresh().members, bela: entry("bela") };
    await assertFails(create({ memberIds: ["bela", "anna"], members: both }));
    await assertFails(create({ memberIds: ["anna", "bela"] }));
    await assertFails(create({ members: both }));
    await assertFails(create({ memberIds: ["anna", "cili"], members: both }));
    await assertFails(create({ memberIds: ["anna", "anna"] }));
    await assertFails(create({ memberIds: { 0: "anna" } }));
    await assertFails(create({ members: ["anna"] }));
  });
  test("with a malformed entry of your own", () => assertFails(create({ members: { anna: { ...entry("anna"), deleted: true } } })));
  const photo = { kind: "photo", path: "groupImages/anna/a.jpg", url };
  test("with your own photo works", () => assertSucceeds(create({ image: photo })));
  for (const [name, image] of Object.entries({
    "drawing with extras": { ...artwork, extra: 1 },
    "drawing id of the wrong shape": { ...artwork, artwork: "../x" },
    "drawing id that isn't text": { ...artwork, artwork: 1 },
    "photo with extras": { ...photo, extra: 1 },
    "photo path that isn't text": { ...photo, path: 1 },
    "photo from another folder": { ...photo, path: "groupImages/bela/a.jpg" },
    "photo hosted elsewhere": { ...photo, url: "https://example.com/x" },
    "photo address that isn't text": { ...photo, url: 1 },
  })) {
    test(`with a ${name}`, () => assertFails(create({ image })));
  }
  test("with more than 50 members", () => {
    const ids = ["anna", ...Array.from({ length: 50 }, (_, i) => `u${i}`)];
    return assertFails(create({ memberIds: ids, members: Object.fromEntries(ids.map((id) => [id, entry("anna")])) }));
  });
});

describe("squabbles: updating", () => {
  beforeEach(() => seed(environment, { "groups/g": group(), "groups/old": group({ archivedAt: joinedAt }) }));
  const update = (db, fields, id = "g") => updateDoc(doc(db, `groups/${id}`), fields);

  test("your own entry", () => assertSucceeds(update(bela, { "members.bela.displayName": "Béla" })));
  test("not adding someone, nor inviting them", async () => {
    await assertFails(update(bela, { memberIds: ["anna", "bela", "cili"], "members.cili": { ...entry("cili"), joinedAt } }));
    await assertFails(update(bela, { "invited.cili": { ...entry("cili"), invitedBy: "bela", invitedAt: joinedAt } }));
  });
  test("not someone else's", () => assertFails(update(bela, { "members.anna.displayName": "Hacked" })));
  test("not your join date", () => assertFails(update(bela, { "members.bela.joinedAt": Timestamp.now() })));
  test("not the server's fields on your entry", () => assertFails(update(bela, { "members.bela.deleted": true })));
  test("not as a non-member", () => assertFails(update(cili, { "members.cili": entry("cili") })));
  test("not once you've left", async () => {
    await seed(environment, { "groups/left": group({ memberIds: ["bela"] }) });
    await assertFails(update(anna, { "members.anna.displayName": "Back" }, "left"));
  });
  for (const [name, fields] of Object.entries({
    "an empty name": { displayName: "" },
    "a long name": { displayName: long },
    "a name that isn't text": { displayName: ["a"] },
    "a malformed handle": { handle: "Anna!" },
    "payment details, which go in payments/": { payment: [] },
    ...Object.fromEntries(Object.entries(badAvatars).map(([name, bad]) => [name, { avatar: bad }])),
  })) {
    test(`not your entry with: ${name}`, () =>
      assertFails(update(anna, Object.fromEntries(Object.entries(fields).map(([key, value]) => [`members.anna.${key}`, value])))));
  }
  test("not letting yourself in", () => assertFails(update(cili, { memberIds: ["anna", "bela", "cili"] })));
  test("not adding people", () => assertFails(update(anna, { memberIds: ["anna", "bela", "cili"] })));
  for (const fields of [{ createdBy: "bela" }, { inviteCode: "mine-mine" }, { balances: { bela: 1 } }, { involvedIds: ["bela"] }, { chapter: 2 }, { currency: "USD" }, { totals: { spentMinor: 0, shares: {} } }]) {
    test(`not ${Object.keys(fields)[0]}`, () => assertFails(update(bela, fields)));
  }
  test("not deleting unless you started it", () => assertFails(deleteDoc(doc(bela, "groups/g"))));

  test("activity: to now, by members", async () => {
    await assertSucceeds(update(bela, { updatedAt: serverTimestamp() }));
    await assertFails(update(cili, { updatedAt: serverTimestamp() }));
    await assertFails(update(bela, { updatedAt: Timestamp.fromMillis(Date.now() + 1e9) }));
    await assertFails(update(bela, { updatedAt: serverTimestamp(), name: "New" }));
  });
  test("last activity: your own, of a known kind", async () => {
    const activity = (more = {}) => ({ kind: "message", by: "bela", id: "m", text: "Hi", ...more });
    await assertSucceeds(update(bela, { updatedAt: serverTimestamp(), lastActivity: activity() }));
    await assertSucceeds(update(bela, { lastActivity: { kind: "messageDeleted", by: "bela", id: "m" } }));
    await assertSucceeds(update(bela, { lastActivity: { kind: "billDeleted", by: "bela", id: "b", text: "Dinner" } }));
    await assertFails(update(bela, { lastActivity: activity({ by: "anna" }) }));
    await assertFails(update(cili, { lastActivity: { ...activity(), by: "cili" } }));
    await assertFails(update(bela, { lastActivity: activity({ kind: "payday" }) }));
    await assertFails(update(bela, { lastActivity: activity({ text: "x".repeat(401) }) }));
    await assertFails(update(bela, { lastActivity: activity({ link: "https://example.com" }) }));
    await assertFails(update(bela, { lastActivity: { kind: "message", by: "bela" } }));
    await assertFails(update(bela, { lastActivity: activity(), updatedAt: joinedAt }));
  });
  test("nothing once archived", async () => {
    await assertFails(update(bela, { "members.bela.displayName": "Béla" }, "old"));
    await assertFails(update(bela, { updatedAt: serverTimestamp() }, "old"));
  });
});

describe("squabbles: settings", () => {
  beforeEach(() => seed(environment, {
    "groups/g": group(),
    "groups/old": group({ archivedAt: joinedAt }),
    "groups/solo": group({ createdBy: "bela", memberIds: ["anna"], members: { anna: { ...entry("anna"), joinedAt } } }),
  }));
  const update = (db, fields, id = "g") => updateDoc(doc(db, `groups/${id}`), fields);
  const photo = (uid) => ({ kind: "photo", path: `groupImages/${uid}/p.jpg`, url: "https://firebasestorage.googleapis.com/v0/x" });

  test("any member renames it or changes the picture", async () => {
    await assertSucceeds(update(bela, { name: "New" }));
    await assertSucceeds(update(bela, { name: "Newer", image: { ...artwork, background: "mint" } }));
    await assertSucceeds(update(bela, { image: photo("bela") }));
    // An unchanged photo someone else uploaded isn't checked.
    await assertSucceeds(update(anna, { name: "Mine now" }));
  });
  test("not with a bad name or picture, nor by outsiders or once archived", async () => {
    await assertFails(update(bela, { name: "" }));
    await assertFails(update(bela, { name: "x".repeat(101) }));
    await assertFails(update(bela, { image: photo("anna") }));
    await assertFails(update(bela, { image: { kind: "emoji", emoji: "🍕", color: "coral" } }));
    await assertFails(update(cili, { name: "Mine" }));
    await assertFails(update(bela, { name: "New" }, "old"));
    await assertFails(update(bela, { name: "New", currency: "USD" }));
  });

  const leave = (db, uid, remaining, more = {}, id = "g") =>
    update(db, { memberIds: remaining, [`members.${uid}.leftAt`]: serverTimestamp(), ...more }, id);
  test("leaving: out of memberIds, the entry kept with when", () => assertSucceeds(leave(bela, "bela", ["anna"])));
  test("leaving as the creator hands the role to someone who stays", async () => {
    await assertFails(leave(anna, "anna", ["bela"]));
    await assertFails(leave(anna, "anna", ["bela"], { createdBy: "cili" }));
    await assertSucceeds(leave(anna, "anna", ["bela"], { createdBy: "bela" }));
  });
  test("not taking others out, or the role, or changing your entry on the way", async () => {
    await assertFails(leave(bela, "anna", ["bela"]));
    await assertFails(update(bela, { memberIds: ["anna"] }));
    await assertFails(leave(bela, "bela", ["anna"], { createdBy: "bela" }));
    await assertFails(leave(bela, "bela", ["anna"], { "members.bela.displayName": "Gone" }));
    await assertFails(leave(bela, "bela", ["anna"], { "members.bela.leftAt": joinedAt }));
    await assertFails(leave(bela, "bela", ["anna"], {}, "old"));
  });

  test("the creator archives and reopens", async () => {
    await assertSucceeds(update(anna, { archivedAt: serverTimestamp() }));
    await assertSucceeds(update(anna, { archivedAt: deleteField() }, "old"));
  });
  test("nobody else archives, and only to now", async () => {
    await assertFails(update(bela, { archivedAt: serverTimestamp() }));
    await assertFails(update(bela, { archivedAt: deleteField() }, "old"));
    await assertFails(update(anna, { archivedAt: joinedAt }));
    await assertFails(update(anna, { archivedAt: serverTimestamp(), name: "Done" }));
  });

  test("the creator deletes it, archived or not", async () => {
    await assertSucceeds(deleteDoc(doc(anna, "groups/g")));
    await assertSucceeds(deleteDoc(doc(anna, "groups/old")));
  });
  test("so does the last member, and nobody else", async () => {
    await assertSucceeds(deleteDoc(doc(anna, "groups/solo")));
    await assertFails(deleteDoc(doc(cili, "groups/g")));
  });

  const reportSquabble = (db, uid, more = {}) => addDoc(collection(db, "reports"), {
    groupId: "g", name: "Flat", image: artwork, reason: "hate", reportedBy: uid, createdAt: serverTimestamp(), ...more,
  });
  test("reporting the squabble itself", async () => {
    await assertSucceeds(reportSquabble(bela, "bela"));
    await assertFails(reportSquabble(cili, "cili"));
    await assertFails(reportSquabble(bela, "anna"));
    await assertFails(reportSquabble(bela, "bela", { name: 1 }));
    await assertFails(reportSquabble(bela, "bela", { messageId: "m" }));
  });
  test("a note, only for a calculation error or something else", async () => {
    await assertSucceeds(reportSquabble(bela, "bela", { reason: "technical" }));
    await assertSucceeds(reportSquabble(bela, "bela", { reason: "technical", note: "The pizza is counted twice" }));
    await assertSucceeds(reportSquabble(bela, "bela", { reason: "other", note: "Hmm" }));
    await assertFails(reportSquabble(bela, "bela", { note: "Rude" }));
    await assertFails(reportSquabble(bela, "bela", { reason: "other", note: "" }));
    await assertFails(reportSquabble(bela, "bela", { reason: "other", note: "x".repeat(501) }));
    await assertFails(reportSquabble(bela, "bela", { reason: "other", note: 1 }));
  });
});

describe("chat", () => {
  beforeEach(() => seed(environment, {
    "groups/g": group(),
    "groups/old": group({ archivedAt: joinedAt }),
    "groups/g/messages/m": message("anna"),
    "groups/g/messages/gone": { authorId: "anna", kind: "text", createdAt: joinedAt, deletedAt: joinedAt, reactions: {} },
    "groups/old/messages/m": message("anna"),
  }));
  const post = (db, more = {}, id = "g") =>
    setDoc(doc(db, `groups/${id}/messages/new`), message("bela", { createdAt: serverTimestamp(), ...more }));
  const edit = (db, fields, path = "g/messages/m") => updateDoc(doc(db, `groups/${path}`), fields);

  test("sending as the app does, with the activity bump", () => {
    const batch = writeBatch(bela);
    batch.set(doc(bela, "groups/g/messages/new"), message("bela", { createdAt: serverTimestamp() }));
    batch.update(doc(bela, "groups/g"), { updatedAt: serverTimestamp(), lastActivity: { kind: "message", by: "bela", id: "new", text: "Hi" } });
    return assertSucceeds(batch.commit());
  });
  test("membership lines are the functions': no reacting, deleting or writing one", async () => {
    await seed(environment, { "groups/g/messages/line": { authorId: "bela", kind: "event", event: "joined", subjectId: "bela", subjectName: "bela", createdAt: joinedAt, reactions: {} } });
    await assertFails(edit(bela, { "reactions.bela": "👍" }, "g/messages/line"));
    await assertFails(edit(bela, { text: deleteField(), deletedAt: serverTimestamp() }, "g/messages/line"));
    await assertFails(post(bela, { kind: "event", text: "joined" }));
  });
  test("replying", () => assertSucceeds(post(bela, { replyTo: { id: "m", authorId: "anna", preview: "Hi" } })));
  test("as someone else", () => assertFails(post(bela, { authorId: "anna" })));
  test("from outside", () => assertFails(post(cili, { authorId: "cili" })));
  test("empty or huge", async () => {
    await assertFails(post(bela, { text: "" }));
    await assertFails(post(bela, { text: "x".repeat(4001) }));
  });
  test("backdated", () => assertFails(post(bela, { createdAt: joinedAt })));
  test("with reactions already on it", () => assertFails(post(bela, { reactions: { anna: "👍" } })));
  test("with a huge preview", () => assertFails(post(bela, { replyTo: { id: "m", authorId: "anna", preview: "x".repeat(401) } })));
  test("with the wrong shape", async () => {
    const replyTo = { id: "m", authorId: "anna", preview: "Hi" };
    await assertFails(post(bela, { extra: 1 }));
    await assertFails(post(bela, { kind: "system" }));
    await assertFails(post(bela, { text: ["Hi"] }));
    await assertFails(post(bela, { replyTo: "m" }));
    await assertFails(post(bela, { replyTo: { ...replyTo, extra: 1 } }));
    await assertFails(post(bela, { replyTo: { ...replyTo, preview: ["Hi"] } }));
  });
  test("in an archived squabble", () => assertFails(post(bela, {}, "old")));

  test("the page's query, members only", async () => {
    const latest = (db) => getDocs(query(collection(db, "groups/g/messages"), orderBy("createdAt", "desc"), limit(50)));
    await assertSucceeds(latest(bela));
    await assertFails(latest(cili));
  });
  test("archived chats stay readable", () => assertSucceeds(getDoc(doc(bela, "groups/old/messages/m"))));

  test("your own reaction, on and off", async () => {
    await assertSucceeds(edit(bela, { "reactions.bela": "👍" }));
    await assertSucceeds(edit(bela, { "reactions.bela": deleteField() }));
  });
  test("not someone else's reaction", () => assertFails(edit(bela, { "reactions.anna": "👍" })));
  test("not a long reaction", () => assertFails(edit(bela, { "reactions.bela": "x".repeat(17) })));
  test("not from outside", () => assertFails(edit(cili, { "reactions.cili": "👍" })));
  test("not once archived", () => assertFails(edit(bela, { "reactions.bela": "👍" }, "old/messages/m")));

  test("deleting blanks your own message, once", async () => {
    await assertFails(edit(bela, { text: deleteField(), deletedAt: serverTimestamp() }));
    await assertFails(edit(anna, { deletedAt: serverTimestamp() }));
    await assertSucceeds(edit(anna, { text: deleteField(), deletedAt: serverTimestamp() }));
    await assertFails(edit(anna, { deletedAt: serverTimestamp() }, "g/messages/gone"));
  });
  test("deleting can't change anything else", () =>
    assertFails(edit(anna, { text: deleteField(), deletedAt: serverTimestamp(), authorId: "bela" })));
  test("no editing or hard deleting", async () => {
    await assertFails(edit(anna, { text: "Changed" }));
    await assertFails(deleteDoc(doc(anna, "groups/g/messages/m")));
  });

  const report = (db, uid, more = {}) => addDoc(collection(db, "reports"), {
    groupId: "g", messageId: "m", authorId: "anna", text: "Hi", reason: "scam", reportedBy: uid, createdAt: serverTimestamp(), ...more,
  });
  test("reporting is for members, as themselves, and never read back", async () => {
    await assertSucceeds(report(bela, "bela"));
    await assertFails(report(bela, "anna"));
    await assertFails(report(cili, "cili"));
    await assertFails(report(bela, "bela", { extra: 1 }));
    await assertFails(report(bela, "bela", { reason: "boring" }));
    await assertSucceeds(report(bela, "bela", { reason: "other", note: "Weird vibes" }));
    await assertFails(report(bela, "bela", { note: "Weird vibes" }));
    await assertFails(addDoc(collection(bela, "reports"), {
      groupId: "g", messageId: "m", authorId: "anna", text: "Hi", reportedBy: "bela", createdAt: serverTimestamp(),
    }));
    await assertFails(report(bela, "bela", { createdAt: joinedAt }));
    await assertFails(getDocs(collection(bela, "reports")));
  });
});

describe("bills", () => {
  const bill = (more = {}) => ({
    title: "Dinner", date: "2026-11-25", currency: "EUR", totalMinor: 1000, paidBy: "anna", split: "equally",
    shares: { anna: 500, bela: 500 }, createdBy: "bela", createdAt: joinedAt, updatedBy: "bela", updatedAt: joinedAt, ...more,
  });
  beforeEach(() => seed(environment, {
    "groups/g": group(),
    "groups/old": group({ archivedAt: joinedAt }),
    "groups/g/bills/b": bill(),
    "groups/g/bills/gone": bill({ deletedAt: joinedAt }),
    "groups/g/bills/usd": bill({ currency: "USD", frozen: { currency: "EUR", totalMinor: 926 } }),
    "groups/old/bills/b": bill(),
  }));
  const create = (more = {}, db = bela, id = "g") =>
    setDoc(doc(db, `groups/${id}/bills/new`), bill({ createdAt: serverTimestamp(), updatedAt: serverTimestamp(), ...more }));
  const edit = (db, fields, path = "g/bills/b") =>
    updateDoc(doc(db, `groups/${path.split("/")[0]}/bills/${path.split("/")[2]}`), { updatedAt: serverTimestamp(), ...fields });

  test("adding as the app does, with the activity bump", () => {
    const batch = writeBatch(bela);
    batch.set(doc(bela, "groups/g/bills/new"), bill({ createdAt: serverTimestamp(), updatedAt: serverTimestamp() }));
    batch.update(doc(bela, "groups/g"), { updatedAt: serverTimestamp(), lastActivity: { kind: "billAdded", by: "bela", id: "new", text: "Dinner" } });
    return assertSucceeds(batch.commit());
  });
  test("split by exact amounts", () => assertSucceeds(create({ split: "exactly" })));
  test("chapters: never set by the app, and a closed one is history", async () => {
    await seed(environment, {
      "groups/c": group({ chapter: 1 }),
      "groups/c/bills/closed": bill({ chapter: 0 }),
      "groups/c/bills/open": bill({ chapter: 1 }),
      "groups/c/bills/unstamped": bill(),
    });
    await assertFails(create({ chapter: 1 }));
    await assertFails(edit(bela, { updatedBy: "bela", chapter: 3 }));
    await assertFails(edit(bela, { updatedBy: "bela", title: "Edited" }, "c/bills/closed"));
    await assertFails(edit(bela, { updatedBy: "bela", deletedAt: serverTimestamp() }, "c/bills/closed"));
    await assertSucceeds(updateDoc(doc(bela, "groups/c/bills/closed"), { "reactions.bela": "😅" }));
    await assertSucceeds(edit(bela, { updatedBy: "bela", title: "Edited" }, "c/bills/open"));
    await assertSucceeds(edit(bela, { updatedBy: "bela", title: "Edited" }, "c/bills/unstamped"));
  });
  test("split by percent, keeping what was entered", () => assertSucceeds(create({ split: "percent", weights: { anna: 5000, bela: 5000 } })));
  test("split by shares, keeping what was entered", () => assertSucceeds(create({ split: "shares", weights: { anna: 1, bela: 1 } })));
  test("not with weights that aren't a map", () => assertFails(create({ split: "shares", weights: ["anna"] })));
  test("split by item, with the items", () =>
    assertSucceeds(create({ split: "byItem", items: [{ id: "i1", name: "Beer", amountMinor: 1000, sharedBy: ["anna", "bela"] }] })));
  test("not with items that aren't a list", () => assertFails(create({ split: "byItem", items: { beer: 1000 } })));
  test("not with more than 200 items", () =>
    assertFails(create({ split: "byItem", items: Array.from({ length: 201 }, (_, i) => ({ id: `i${i}`, name: "x", amountMinor: 1, sharedBy: ["anna"] })) })));
  test("in another currency, which the function converts", () => assertSucceeds(create({ currency: "USD" })));
  test("reading is for members", async () => {
    const latest = (db) => getDocs(query(collection(db, "groups/g/bills"), orderBy("createdAt", "desc"), limit(50)));
    await assertSucceeds(latest(anna));
    await assertFails(latest(cili));
    await assertSucceeds(getDoc(doc(anna, "groups/old/bills/b")));
  });
  for (const [name, more] of Object.entries({
    "extra fields": { extra: 1 },
    "the server's fields": { frozen: {} },
    "an empty title": { title: "" },
    "a long title": { title: "x".repeat(121) },
    "a title that isn't text": { title: ["x"] },
    "a date of the wrong shape": { date: "25 Nov" },
    "a currency that isn't a code": { currency: "usd" },
    "a zero total": { totalMinor: 0 },
    "a fractional total": { totalMinor: 1.5 },
    "a huge total": { totalMinor: 1000000000001 },
    "a stranger paying": { paidBy: "cili" },
    "an unknown split": { split: "vibes" },
    "no shares": { shares: {} },
    "shares that aren't a map": { shares: ["anna"] },
    "a stranger's share": { shares: { anna: 500, cili: 500 } },
    "someone else as its creator": { createdBy: "anna" },
    "someone else as its editor": { updatedBy: "anna" },
    "a creation in the past": { createdAt: joinedAt },
    "an edit in the past": { updatedAt: joinedAt },
  })) {
    test(`not with ${name}`, () => assertFails(create(more)));
  }
  test("not from outside", () => assertFails(create({ createdBy: "cili", updatedBy: "cili" }, cili)));
  test("not once archived", async () => {
    await assertFails(create({}, bela, "old"));
    await assertFails(edit(anna, { title: "New", updatedBy: "anna" }, "old/bills/b"));
  });

  test("any member edits, as themselves", async () => {
    await assertSucceeds(edit(anna, { title: "Lunch", totalMinor: 800, shares: { anna: 400, bela: 400 }, updatedBy: "anna" }));
    await assertFails(edit(anna, { title: "Lunch", updatedBy: "bela" }));
    await assertFails(edit(cili, { title: "Lunch", updatedBy: "cili" }));
    await assertFails(edit(anna, { totalMinor: 0, updatedBy: "anna" }));
  });
  test("the conversion is the function's", async () => {
    await assertSucceeds(edit(anna, { totalMinor: 2000, shares: { anna: 1000, bela: 1000 }, updatedBy: "anna" }, "g/bills/usd"));
    await assertFails(edit(anna, { frozen: { currency: "EUR", totalMinor: 1 }, updatedBy: "anna" }, "g/bills/usd"));
    await assertFails(edit(anna, { frozen: deleteField(), updatedBy: "anna" }, "g/bills/usd"));
    await assertFails(edit(anna, { frozen: { currency: "EUR" }, updatedBy: "anna" }));
  });
  test("who added it and when never change", async () => {
    await assertFails(edit(anna, { createdBy: "anna", updatedBy: "anna" }));
    await assertFails(edit(anna, { createdAt: serverTimestamp(), updatedBy: "anna" }));
  });
  test("any member deletes, leaving a trace", async () => {
    await assertFails(edit(anna, { deletedAt: serverTimestamp(), updatedBy: "bela" }));
    await assertFails(edit(anna, { deletedAt: joinedAt, updatedBy: "anna" }));
    await assertFails(edit(anna, { deletedAt: serverTimestamp(), updatedBy: "anna", updatedAt: joinedAt }));
    await assertFails(edit(anna, { deletedAt: serverTimestamp(), updatedBy: "anna", title: "Gone" }));
    await assertSucceeds(edit(anna, { deletedAt: serverTimestamp(), updatedBy: "anna" }));
    await assertFails(deleteDoc(doc(anna, "groups/g/bills/b")));
  });
  test("a deleted bill stays as it is", () => assertFails(edit(anna, { deletedAt: deleteField(), updatedBy: "anna" }, "g/bills/gone")));
  test("members react, each with their own", async () => {
    const react = (db, fields, path = "groups/g/bills/b") => updateDoc(doc(db, path), fields);
    await assertSucceeds(react(anna, { "reactions.anna": "😂" }));
    await assertSucceeds(react(bela, { "reactions.bela": "🙄" }));
    await assertSucceeds(react(anna, { "reactions.anna": deleteField() }));
    await assertFails(react(anna, { "reactions.bela": "❤️" }));
    await assertFails(react(anna, { "reactions.anna": "x".repeat(17) }));
    await assertFails(react(cili, { "reactions.cili": "😂" }));
    await assertFails(react(anna, { "reactions.anna": "😂", title: "Lunch" }));
    await assertFails(react(anna, { "reactions.anna": "😂" }, "groups/g/bills/gone"));
    await assertFails(react(anna, { "reactions.anna": "😂" }, "groups/old/bills/b"));
  });
  test("an edit leaves the reactions alone", async () => {
    await seed(environment, { "groups/g/bills/b": bill({ reactions: { bela: "😂" } }) });
    await assertSucceeds(edit(anna, { title: "Lunch", updatedBy: "anna" }));
    await assertFails(edit(anna, { title: "Lunch", updatedBy: "anna", reactions: {} }));
  });
  test("a new bill has no reactions", () => assertFails(create({ reactions: { bela: "😂" } })));
  test("someone who left can still be on an old bill", async () => {
    await seed(environment, { "groups/g": group({ memberIds: ["anna"] }) });
    await assertSucceeds(edit(anna, { title: "Lunch", updatedBy: "anna" }));
    await assertFails(edit(bela, { title: "Lunch", updatedBy: "bela" }));
  });
});

describe("open bills", () => {
  const items = [{ id: "a", name: "Beer", amountMinor: 600, sharedBy: [] }, { id: "b", name: "Soup", amountMinor: 400, sharedBy: [] }];
  const bill = (more = {}) => ({
    title: "Dinner", date: "2026-11-25", currency: "EUR", totalMinor: 1000, paidBy: "anna", split: "byItem", items,
    shares: { anna: 1000 }, open: true, createdBy: "anna", createdAt: joinedAt, updatedBy: "anna", updatedAt: joinedAt, ...more,
  });
  const closed = () => { const { open: _open, ...rest } = bill(); return rest; };
  const third = { memberIds: ["anna", "bela", "dora"], members: { anna: { ...entry("anna"), joinedAt }, bela: { ...entry("bela"), joinedAt }, dora: { ...entry("dora"), joinedAt } } };
  beforeEach(() => seed(environment, {
    "groups/g": group(third),
    "groups/g/bills/o": bill({ claims: { anna: ["a"] } }),
    "groups/g/bills/done": closed(),
  }));
  const dora = () => environment.authenticatedContext("dora").firestore();
  const claim = (db, fields, id = "o") => updateDoc(doc(db, `groups/g/bills/${id}`), fields);

  test("posting one, with the poster's own claims", async () => {
    const create = (more) => setDoc(doc(bela, "groups/g/bills/new"), bill({ createdBy: "bela", updatedBy: "bela", createdAt: serverTimestamp(), updatedAt: serverTimestamp(), ...more }));
    await assertSucceeds(create({ claims: { bela: ["b"] } }));
    await assertFails(create({ split: "equally" }));
    await assertFails(create({ items: [] }));
    await assertFails(create({ open: false }));
    await assertFails(create({ claims: { cili: ["a"] } }));
    await assertFails(setDoc(doc(bela, "groups/g/bills/new2"), { ...closed(), claims: { bela: ["b"] }, createdBy: "bela", updatedBy: "bela", createdAt: serverTimestamp(), updatedAt: serverTimestamp() }));
  });
  test("each member claims only their own, an empty list is \"I had nothing\"", async () => {
    await assertSucceeds(claim(bela, { "claims.bela": ["a", "b"] }));
    await assertSucceeds(claim(bela, { "claims.bela": [] }));
    await assertFails(claim(bela, { "claims.anna": [] }));
    await assertFails(claim(bela, { "claims.dora": ["b"] }));
    await assertFails(claim(bela, { "claims.bela": "a" }));
    await assertFails(claim(bela, { "claims.bela": ["a"], shares: { bela: 1000 } }));
    await assertFails(claim(cili, { "claims.cili": ["a"] }));
  });
  test("the payer claims for anyone in the squabble", async () => {
    await assertSucceeds(claim(anna, { "claims.dora": ["b"] }));
    await assertSucceeds(claim(anna, { "claims.bela": ["a"], "claims.dora": [] }));
    await assertFails(claim(anna, { "claims.cili": ["b"] }));
  });
  test("no claims once it's closed, and no full edits while it's open", async () => {
    await assertFails(claim(bela, { "claims.bela": ["a"] }, "done"));
    await assertFails(claim(bela, { title: "Lunch", updatedBy: "bela", updatedAt: serverTimestamp() }));
    await assertFails(claim(bela, { claims: deleteField(), updatedBy: "bela", updatedAt: serverTimestamp() }));
  });
  test("the payer or the poster closes it early, nobody reopens it", async () => {
    const close = (db, uid) => claim(db, { open: deleteField(), updatedBy: uid, updatedAt: serverTimestamp() });
    await assertFails(close(bela, "bela"));
    await assertFails(claim(anna, { open: deleteField(), "claims.anna": [], updatedBy: "anna", updatedAt: serverTimestamp() }));
    await assertSucceeds(close(anna, "anna"));
    await assertFails(claim(anna, { open: true, updatedBy: "anna", updatedAt: serverTimestamp() }, "done"));
    await seed(environment, { "groups/g/bills/o": bill({ paidBy: "dora" }) });
    await assertSucceeds(close(anna, "anna"));
  });
  test("anyone deletes one", () => assertSucceeds(claim(bela, { deletedAt: serverTimestamp(), updatedBy: "bela", updatedAt: serverTimestamp() })));
  test("asking those who haven't claimed, as the app does", async () => {
    const nudge = (db, more = {}, id = "n") => {
      const batch = writeBatch(db);
      batch.set(doc(db, `groups/g/reminders/${id}`), { kind: "claims", billId: "o", toIds: ["bela", "dora"], createdBy: "anna", createdAt: serverTimestamp(), ...more });
      batch.update(doc(db, "groups/g"), { updatedAt: serverTimestamp(), lastActivity: { kind: "claimsNudged", by: "anna", id, text: "Dinner" } });
      return batch.commit();
    };
    await assertSucceeds(nudge(anna));
    await assertFails(nudge(anna, { billId: "done" }, "n2"));
    await assertFails(nudge(anna, { toIds: [] }, "n3"));
    await assertFails(nudge(anna, { toIds: ["cili"] }, "n4"));
    await assertFails(nudge(anna, { createdBy: "bela" }, "n5"));
  });
});

describe("settlements", () => {
  const settlement = (more = {}) => ({
    from: "bela", to: "anna", amountMinor: 500, currency: "EUR", date: "2026-12-01",
    createdBy: "bela", createdAt: joinedAt, updatedBy: "bela", updatedAt: joinedAt, ...more,
  });
  const trio = group({
    memberIds: ["anna", "bela", "cili"],
    members: { ...group().members, cili: { ...entry("cili"), joinedAt } },
  });
  beforeEach(() => seed(environment, {
    "groups/g": group(),
    "groups/t": trio,
    "groups/old": group({ archivedAt: joinedAt }),
    "groups/g/settlements/s": settlement(),
    "groups/g/settlements/gone": settlement({ deletedAt: joinedAt }),
    "groups/old/settlements/s": settlement(),
  }));
  const create = (more = {}, db = bela, id = "g") =>
    setDoc(doc(db, `groups/${id}/settlements/new`), settlement({ createdAt: serverTimestamp(), updatedAt: serverTimestamp(), ...more }));
  const change = (db, fields, path = "groups/g/settlements/s") => updateDoc(doc(db, path), fields);

  test("recording as the app does, with the activity bump", () => {
    const batch = writeBatch(bela);
    batch.set(doc(bela, "groups/g/settlements/new"), settlement({ createdAt: serverTimestamp(), updatedAt: serverTimestamp() }));
    batch.update(doc(bela, "groups/g"), { updatedAt: serverTimestamp(), lastActivity: {
      kind: "settlementAdded", by: "bela", id: "new", amountMinor: 500, currency: "EUR", from: "bela", to: "anna",
    } });
    return assertSucceeds(batch.commit());
  });
  test("the activity's money is numbers, not text", async () => {
    const bump = (more) => updateDoc(doc(bela, "groups/g"), { updatedAt: serverTimestamp(), lastActivity: { kind: "billAdded", by: "bela", id: "b", text: "Dinner", ...more } });
    await assertSucceeds(bump({ amountMinor: 2000, currency: "EUR", from: "bela", shares: { bela: 1000, anna: 1000 } }));
    await assertFails(bump({ amountMinor: "20,00 €" }));
    await assertFails(bump({ currency: "euro" }));
    await assertFails(bump({ shares: "everyone" }));
    await assertFails(bump({ note: "extra" }));
  });
  test("the receiver records it too", () =>
    assertSucceeds(create({ createdBy: "anna", updatedBy: "anna" }, anna)));
  test("nobody records a payment between two others", () =>
    assertFails(create({ from: "anna", to: "bela", createdBy: "cili", updatedBy: "cili" }, cili, "t")));
  test("reading is for members", async () => {
    const latest = (db) => getDocs(query(collection(db, "groups/g/settlements"), orderBy("createdAt", "desc"), limit(50)));
    await assertSucceeds(latest(anna));
    await assertFails(latest(cili));
  });
  for (const [name, more] of Object.entries({
    "extra fields": { extra: 1 },
    "the server's fields": { frozen: {} },
    "reactions": { reactions: { bela: "😂" } },
    "the same person on both sides": { to: "bela" },
    "a stranger receiving": { to: "cili" },
    "a zero amount": { amountMinor: 0 },
    "a fractional amount": { amountMinor: 1.5 },
    "a huge amount": { amountMinor: 1000000000001 },
    "another currency": { currency: "USD" },
    "a date of the wrong shape": { date: "1 Dec" },
    "someone else as its creator": { createdBy: "anna" },
    "someone else as its editor": { updatedBy: "anna" },
    "a creation in the past": { createdAt: joinedAt },
    "already deleted": { deletedAt: serverTimestamp() },
  })) {
    test(`not with ${name}`, () => assertFails(create(more)));
  }
  test("not from outside", () => assertFails(create({ from: "cili", createdBy: "cili", updatedBy: "cili" }, cili)));
  test("not once archived", () => assertFails(create({}, bela, "old")));

  test("never edited", async () => {
    await assertFails(change(anna, { amountMinor: 400, updatedBy: "anna", updatedAt: serverTimestamp() }));
    await assertFails(change(bela, { amountMinor: 400, updatedBy: "bela", updatedAt: serverTimestamp() }));
  });
  test("any member deletes, leaving a trace", async () => {
    await assertFails(change(anna, { deletedAt: serverTimestamp(), updatedBy: "bela", updatedAt: serverTimestamp() }));
    await assertFails(change(anna, { deletedAt: joinedAt, updatedBy: "anna", updatedAt: serverTimestamp() }));
    await assertFails(change(cili, { deletedAt: serverTimestamp(), updatedBy: "cili", updatedAt: serverTimestamp() }));
    await assertFails(change(anna, { deletedAt: serverTimestamp(), updatedBy: "anna", updatedAt: serverTimestamp() }, "groups/old/settlements/s"));
    await assertSucceeds(change(anna, { deletedAt: serverTimestamp(), updatedBy: "anna", updatedAt: serverTimestamp() }));
    await assertFails(deleteDoc(doc(anna, "groups/g/settlements/s")));
  });
  test("a deleted settlement stays as it is", () =>
    assertFails(change(anna, { deletedAt: deleteField(), updatedBy: "anna", updatedAt: serverTimestamp() }, "groups/g/settlements/gone")));
  test("members react, each with their own", async () => {
    await assertSucceeds(change(anna, { "reactions.anna": "🎉" }));
    await assertSucceeds(change(anna, { "reactions.anna": deleteField() }));
    await assertFails(change(anna, { "reactions.bela": "🎉" }));
    await assertFails(change(anna, { "reactions.anna": "🎉", amountMinor: 1 }));
    await assertFails(change(anna, { "reactions.anna": "🎉" }, "groups/g/settlements/gone"));
  });
});

describe("reminders", () => {
  const reminder = (more = {}) => ({
    to: "bela", amountMinor: 500, currency: "EUR", level: 0, createdBy: "anna", createdAt: joinedAt, ...more,
  });
  beforeEach(() => seed(environment, {
    "groups/g": group(),
    "groups/old": group({ archivedAt: joinedAt }),
    "groups/g/reminders/r": reminder(),
  }));
  const create = (more = {}, db = anna, id = "g") =>
    setDoc(doc(db, `groups/${id}/reminders/new`), reminder({ createdAt: serverTimestamp(), ...more }));
  const change = (db, fields) => updateDoc(doc(db, "groups/g/reminders/r"), fields);

  test("sending as the app does, with the activity bump", () => {
    const batch = writeBatch(anna);
    batch.set(doc(anna, "groups/g/reminders/new"), reminder({ createdAt: serverTimestamp() }));
    batch.update(doc(anna, "groups/g"), { updatedAt: serverTimestamp(), lastActivity: { kind: "reminderSent", by: "anna", id: "new", text: "bela" } });
    return assertSucceeds(batch.commit());
  });
  test("as often as you like", async () => {
    await assertSucceeds(create({ level: 3 }));
    await assertSucceeds(setDoc(doc(anna, "groups/g/reminders/again"), reminder({ createdAt: serverTimestamp(), level: 3 })));
  });
  test("reading is for members", async () => {
    await assertSucceeds(getDocs(query(collection(anna, "groups/g/reminders"), orderBy("createdAt", "desc"), limit(50))));
    await assertFails(getDocs(query(collection(cili, "groups/g/reminders"), orderBy("createdAt", "desc"), limit(50))));
  });
  for (const [name, more] of Object.entries({
    "extra fields": { message: "Pay up" },
    "reactions": { reactions: { anna: "😂" } },
    "yourself": { to: "anna" },
    "a stranger": { to: "cili" },
    "a zero amount": { amountMinor: 0 },
    "a huge amount": { amountMinor: 1000000000001 },
    "another currency": { currency: "USD" },
    "a level past the pettiest": { level: 4 },
    "a fractional level": { level: 1.5 },
    "someone else as its sender": { createdBy: "bela" },
    "a time in the past": { createdAt: joinedAt },
  })) {
    test(`not with ${name}`, () => assertFails(create(more)));
  }
  test("not from outside", () => assertFails(create({ to: "anna", createdBy: "cili" }, cili)));
  test("not once archived", () => assertFails(create({}, anna, "old")));
  test("never edited or deleted", async () => {
    await assertFails(change(anna, { level: 3 }));
    await assertFails(deleteDoc(doc(anna, "groups/g/reminders/r")));
  });
  test("members react, each with their own", async () => {
    await assertSucceeds(change(bela, { "reactions.bela": "🙄" }));
    await assertSucceeds(change(bela, { "reactions.bela": deleteField() }));
    await assertFails(change(bela, { "reactions.anna": "🙄" }));
    await assertFails(change(cili, { "reactions.cili": "🙄" }));
  });
});

describe("duels", () => {
  const duel = (more = {}) => ({
    kind: "objection", billId: "b", billTitle: "Pizza", challengerId: "bela", defenderId: "anna",
    game: "trivia", playerIds: ["bela", "anna"], status: "open", progress: { bela: 1, anna: 0 }, seenBy: [],
    createdAt: joinedAt, expiresAt: joinedAt, reactions: {}, ...more,
  });
  beforeEach(() => seed(environment, {
    "groups/g": group(),
    "groups/old": group({ archivedAt: joinedAt }),
    "groups/g/duels/d": duel(),
    "groups/old/duels/d": duel(),
    "groups/g/duels/d/sealed/quiz": { questions: [], answers: { bela: [{ sentAt: 0 }] } },
    "trivia/q1": { correct: 0 },
    "triviaMeta/index": { ids: ["q1"] },
    "users/anna/trivia/seen": { ids: ["q1"] },
  }));
  const change = (db, fields, id = "g") => updateDoc(doc(db, `groups/${id}/duels/d`), fields);

  test("members read them, outsiders don't", async () => {
    await assertSucceeds(getDoc(doc(anna, "groups/g/duels/d")));
    await assertSucceeds(getDocs(query(collection(anna, "groups/g/duels"), orderBy("createdAt", "desc"), limit(50))));
    await assertFails(getDoc(doc(cili, "groups/g/duels/d")));
  });
  test("nobody reads or writes the sealed quiz", async () => {
    await assertFails(getDoc(doc(anna, "groups/g/duels/d/sealed/quiz")));
    await assertFails(getDoc(doc(bela, "groups/g/duels/d/sealed/quiz")));
    await assertFails(setDoc(doc(anna, "groups/g/duels/d/sealed/quiz"), { answers: {} }));
  });
  test("nobody reads the question bank or their seen list", async () => {
    await assertFails(getDoc(doc(anna, "trivia/q1")));
    await assertFails(getDocs(collection(anna, "trivia")));
    await assertFails(getDoc(doc(anna, "triviaMeta/index")));
    await assertFails(getDoc(doc(anna, "users/anna/trivia/seen")));
    await assertFails(setDoc(doc(anna, "users/anna/trivia/seen"), { ids: [] }));
  });
  test("players mark the verdict seen, only for themselves", async () => {
    await assertSucceeds(change(anna, { seenBy: arrayUnion("anna") }));
    await assertSucceeds(change(bela, { seenBy: arrayUnion("bela") }));
    await assertFails(change(bela, { seenBy: ["bela", "anna", "cili"] }));
    await assertFails(change(cili, { seenBy: arrayUnion("cili") }));
    await assertFails(change(anna, { seenBy: arrayUnion("anna"), status: "decided" }));
  });
  test("a player can't mark the other's verdict seen, or unsee it", async () => {
    await assertFails(change(anna, { seenBy: ["bela"] }));
    await seed(environment, { "groups/g/duels/d": duel({ seenBy: ["bela"] }) });
    await assertFails(change(anna, { seenBy: ["anna"] }));
    await assertFails(change(anna, { seenBy: arrayRemove("bela") }));
  });
  test("only functions start, play or decide them", async () => {
    await assertFails(setDoc(doc(bela, "groups/g/duels/new"), duel()));
    await assertFails(change(anna, { status: "decided", result: "defender" }));
    await assertFails(change(bela, { "progress.bela": 3 }));
    await assertFails(deleteDoc(doc(bela, "groups/g/duels/d")));
  });
  test("members react, each with their own", async () => {
    await assertSucceeds(change(anna, { "reactions.anna": "🍿" }));
    await assertSucceeds(change(anna, { "reactions.anna": deleteField() }));
    await assertFails(change(anna, { "reactions.bela": "🍿" }));
    await assertFails(change(cili, { "reactions.cili": "🍿" }));
    await assertFails(change(anna, { "reactions.anna": "🍿" }, "old"));
  });
});

test("exchange rates are for reading, by members of the club", async () => {
  await seed(environment, { "rates/latest": { base: "EUR" } });
  await assertSucceeds(getDoc(doc(anna, "rates/latest")));
  await assertFails(getDoc(doc(guest, "rates/latest")));
  await assertFails(getDocs(collection(anna, "rates")));
  await assertFails(setDoc(doc(anna, "rates/latest"), { base: "USD" }));
  await assertFails(deleteDoc(doc(anna, "rates/latest")));
});

test("anything unlisted is closed", async () => {
  await assertFails(getDoc(doc(anna, "rates/2026-11-25")));
  await assertFails(setDoc(doc(anna, "groups/g/notes/r"), { message: "Pay up" }));
});
