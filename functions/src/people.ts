import { type DocumentData, type Firestore, getFirestore, Timestamp } from "firebase-admin/firestore";
import { isDeepStrictEqual } from "node:util";
import { publicProfile, retrying } from "./common";

// People lists (docs/specs/people.md): users/{uid}/people/{otherUid}, written only here.
// They're symmetric, A on B's list exactly when B is on A's, so everyone who has a user on
// their list is found through that user's own list.

type Members = Record<string, DocumentData | undefined>;

/** Who needs linking now that `added` are in: each of them with every other current member. */
export function pairsToLink(memberIds: string[], added: string[]): [string, string][] {
  const pairs = new Map<string, [string, string]>();
  for (const newcomer of added) {
    for (const other of memberIds) {
      if (other === newcomer) continue;
      const pair: [string, string] = newcomer < other ? [newcomer, other] : [other, newcomer];
      pairs.set(pair.join("|"), pair);
    }
  }
  return [...pairs.values()];
}

/**
 * Puts each pair on each other's lists, copying the profiles from the group's member
 * entries. `sharedAt` becomes `lastSharedAt`, and `firstSharedAt` where the entry is new.
 */
export async function linkPairs(db: Firestore, pairs: [string, string][], members: Members, sharedAt: (a: string, b: string) => Timestamp): Promise<void> {
  const writes: { ref: FirebaseFirestore.DocumentReference; profile: Record<string, unknown>; at: Timestamp }[] = [];
  for (const [a, b] of pairs) {
    const entryA = members[a];
    const entryB = members[b];
    // A deleted member's entry has nothing left to copy.
    if (!isCopyable(entryA) || !isCopyable(entryB)) continue;
    const at = sharedAt(a, b);
    writes.push({ ref: db.doc(`users/${a}/people/${b}`), profile: publicProfile(entryB), at });
    writes.push({ ref: db.doc(`users/${b}/people/${a}`), profile: publicProfile(entryA), at });
  }
  if (writes.length === 0) return;
  const existing = await db.getAll(...writes.map(({ ref }) => ref));
  const known = new Set(existing.filter((snapshot) => snapshot.exists).map((snapshot) => snapshot.ref.path));
  const writer = db.bulkWriter();
  for (const { ref, profile, at } of writes) {
    const fields: Record<string, unknown> = { ...profile, lastSharedAt: at };
    if (!known.has(ref.path)) fields.firstSharedAt = at;
    writer.set(ref, fields, { merge: true });
  }
  await writer.close();
}

function isCopyable(entry: DocumentData | undefined): entry is DocumentData {
  return !!entry && !entry.deleted && typeof entry.displayName === "string";
}

/** Links everyone who joins a squabble with everyone already in it. */
export const linkPeople = retrying
  .firestore.document("groups/{groupId}")
  .onWrite(async (change) => {
    const after = change.after.data();
    if (!after) return;
    const before: string[] = change.before.data()?.memberIds ?? [];
    const memberIds: string[] = after.memberIds ?? [];
    const added = memberIds.filter((id) => !before.includes(id));
    if (added.length === 0) return;
    // The event's time, so a retry writes what the first attempt would have.
    const at = change.after.updateTime ?? Timestamp.now();
    await linkPairs(getFirestore(), pairsToLink(memberIds, added), after.members ?? {}, () => at);
  });

/** Keeps the copy of a user's name, handle and avatar on everyone else's list current. */
export const updatePeopleCopies = retrying
  .firestore.document("users/{uid}")
  .onUpdate(async (change, context) => {
    const before = publicProfile(change.before.data());
    const after = publicProfile(change.after.data());
    if (isDeepStrictEqual(before, after)) return;
    const uid: string = context.params.uid;
    const db = getFirestore();
    const people = await db.collection(`users/${uid}/people`).listDocuments();
    const writer = db.bulkWriter();
    // Someone whose account went in between has no list left to update.
    writer.onWriteError((error) => error.code !== 5 && error.failedAttempts < 5);
    for (const person of people) {
      writer.update(db.doc(`users/${person.id}/people/${uid}`), after).catch(() => {});
    }
    await writer.close();
  });

/** Takes a user off everyone's list. Before their own list goes: that's how they're found. */
export async function unlinkPeople(uid: string): Promise<number> {
  const db = getFirestore();
  const people = await db.collection(`users/${uid}/people`).listDocuments();
  const writer = db.bulkWriter();
  for (const person of people) writer.delete(db.doc(`users/${person.id}/people/${uid}`));
  await writer.close();
  return people.length;
}

/**
 * Builds every list from scratch, for the emulator's seed (which writes squabbles without
 * the triggers running): every pair of current members, last shared when the later of the
 * two joined. Safe to run again.
 */
export async function linkAllPeople(db: Firestore): Promise<{ groups: number; pairs: number }> {
  const groups = await db.collection("groups").get();
  let pairs = 0;
  for (const group of groups.docs) {
    const data = group.data();
    const memberIds: string[] = data.memberIds ?? [];
    const members: Members = data.members ?? {};
    const groupPairs = pairsToLink(memberIds, memberIds);
    const joined = (id: string): Timestamp => members[id]?.joinedAt ?? data.createdAt ?? Timestamp.now();
    await linkPairs(db, groupPairs, members, (a, b) => {
      const [first, second] = [joined(a), joined(b)];
      return first.toMillis() > second.toMillis() ? first : second;
    });
    pairs += groupPairs.length;
  }
  return { groups: groups.size, pairs };
}
