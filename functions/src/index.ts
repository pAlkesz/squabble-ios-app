import { initializeApp } from "firebase-admin/app";
import { type DocumentData, FieldPath, FieldValue, getFirestore, Timestamp } from "firebase-admin/firestore";
import { randomBytes } from "node:crypto";
import { isDeepStrictEqual } from "node:util";
import { getStorage } from "firebase-admin/storage";
import * as functions from "firebase-functions/v1";
import { type BillData, computeBalances, type SettlementData, currentFrozen, freeze, isInChapter, refreshedFrozen, sameBalances, sameIDs, sameTotals } from "./balances";
import { claimedSplit, hasClaims } from "./claims";
import { parseRates, parseWideRates, type Rates, withWideRates } from "./rates";
import { addMembershipLine, callable, maxMembers, memberEntry, paymentCopy, paymentCopyFields, requireString, requireUid } from "./common";
import { deleteInvitations, stripInviter } from "./members";
import { unlinkPeople } from "./people";
import { cancelDuelsOf } from "./duels";

export { linkPeople, updatePeopleCopies } from "./people";
export { acceptInvitation, addMember, invitationGone, membersLeft, removeMember, withdrawInvitation } from "./members";
export { setUpNewGroup, updatePaymentCopies } from "./payments";
export { parseReceipt } from "./receipts";
export { answerQuestion, declineDuel, lapseDuels, nextQuestion, objectToBill, withdrawObjection } from "./duels";

initializeApp();

/**
 * Keeps `groups/{gid}.balances` in step with its bills (docs/specs/bills.md, "Balances").
 * Recomputed from scratch in a transaction rather than added up from changes, so retries and
 * events out of order are harmless.
 *
 * A bill in another currency is first converted at the rate of its day and the result stored
 * on it as `frozen` (bills.md, "Frozen conversions"). Storing it triggers this again, which
 * then finds nothing to change. Without its rate (neither source has that currency, or the
 * day is out of range) the bill counts for nothing; a failure to reach the rates retries.
 */
export const updateBalances = functions
  .runWith({ failurePolicy: true, serviceAccount: "firebase-adminsdk-fbsvc@squabble-9c1df.iam.gserviceaccount.com" })
  .firestore.document("groups/{groupId}/bills/{billId}")
  .onWrite(async (change, context) => {
    // A reaction changes nothing that counts: don't read the whole squabble's bills for it.
    if (change.before.exists && change.after.exists && onlyReactionsChanged(change.before.data(), change.after.data())) return;
    const db = getFirestore();
    const group = db.doc(`groups/${context.params.groupId}`);
    const written = change.after.exists ? (change.after.data() as BillData) : undefined;
    const groupCurrency = (await group.get()).data()?.currency;
    // Fetched outside the transaction, which may run more than once.
    let fetched: DayRates | null = null;
    if (written && needsRates(written, groupCurrency)) {
      fetched = await ratesOn(written.date as string, [written.currency, groupCurrency]);
    }
    await db.runTransaction(async (transaction) => {
      const data = (await transaction.get(group)).data();
      // The whole group is being deleted.
      if (!data) return;
      // The rates fetched above were for the old currency: start over with the new one.
      if (data.currency !== groupCurrency) throw new Error("The squabble's currency changed; retrying");
      const bills = (await transaction.get(group.collection("bills"))).docs.map((bill) => ({ id: bill.id, data: bill.data() as BillData }));
      // Every read before the first write, as transactions require.
      const settlements = await settlementsOf(transaction, group);
      const bill = bills.find(({ id }) => id === change.after.id);
      // An open bill's shares follow its claims; it closes once every item has someone, or once
      // the payer has closed it (docs/specs/claiming.md).
      if (bill && !bill.data.deletedAt && isInChapter(bill.data, chapterOf(data)) && hasClaims(bill.data)) {
        const claimed = claimedSplit(bill.id, bill.data, new Set(Object.keys(data.members ?? {})));
        const reference = group.collection("bills").doc(bill.id);
        if (claimed && (bill.data.open !== true || claimed.isComplete)) {
          const { open: _open, claims: _claims, ...rest } = bill.data;
          bill.data = { ...rest, items: claimed.items, shares: claimed.shares };
          transaction.update(reference, { items: claimed.items, shares: claimed.shares, open: FieldValue.delete(), claims: FieldValue.delete() });
        } else if (claimed && !sameBalances(claimed.shares, (bill.data.shares ?? {}) as Record<string, number>)) {
          bill.data = { ...bill.data, shares: claimed.shares };
          transaction.update(reference, { shares: claimed.shares });
        }
      }
      if (bill && !bill.data.deletedAt && isInChapter(bill.data, chapterOf(data)) && bill.data.currency !== data.currency && !currentFrozen(bill.data, data.currency)) {
        const frozen = refreshedFrozen(bill.data, data.currency)
          ?? (fetched && bill.data.date === written?.date ? freeze(bill.data, data.currency, fetched) : null);
        if (frozen) {
          bill.data = { ...bill.data, frozen };
          transaction.update(group.collection("bills").doc(bill.id), { frozen });
        }
      }
      storeBalances(transaction, group, data, bills, settlements);
    });
  });

/**
 * Settlements count against the balances too (docs/specs/settlements.md). They're always in
 * the squabble's currency, so there's nothing to convert: only the recount.
 */
export const updateBalancesForSettlement = functions
  .runWith({ failurePolicy: true, serviceAccount: "firebase-adminsdk-fbsvc@squabble-9c1df.iam.gserviceaccount.com" })
  .firestore.document("groups/{groupId}/settlements/{settlementId}")
  .onWrite(async (change, context) => {
    if (change.before.exists && change.after.exists && onlyReactionsChanged(change.before.data(), change.after.data())) return;
    const db = getFirestore();
    const group = db.doc(`groups/${context.params.groupId}`);
    await db.runTransaction(async (transaction) => {
      const data = (await transaction.get(group)).data();
      if (!data) return;
      const bills = (await transaction.get(group.collection("bills"))).docs.map((bill) => ({ id: bill.id, data: bill.data() as BillData }));
      const settlements = await settlementsOf(transaction, group);
      storeBalances(transaction, group, data, bills, settlements);
    });
  });

async function settlementsOf(transaction: FirebaseFirestore.Transaction, group: FirebaseFirestore.DocumentReference) {
  return (await transaction.get(group.collection("settlements"))).docs
    .map((settlement) => ({ id: settlement.id, data: settlement.data() as SettlementData }));
}

/** Recounts every bill and settlement and stores the result if it changed. */
function storeBalances(
  transaction: FirebaseFirestore.Transaction,
  group: FirebaseFirestore.DocumentReference,
  data: DocumentData,
  bills: { id: string; data: BillData }[],
  settlements: { id: string; data: SettlementData }[],
): void {
  const counted = countedBalances(group, data, data.currency, bills, settlements);
  if (data.balances && sameBalances(data.balances, counted.balances) && sameIDs(data.involvedIds, counted.involvedIds)
    && sameTotals(data.totals, counted.totals)) return;
  transaction.update(group, counted);
}

/** The balance fields of a group as its bills and settlements in `currency` make them. */
function countedBalances(
  group: FirebaseFirestore.DocumentReference,
  data: DocumentData,
  currency: string,
  bills: { id: string; data: BillData }[],
  settlements: { id: string; data: SettlementData }[],
) {
  const { balances, invalid, unconverted, involved, totals } = computeBalances(
    bills, currency, new Set(Object.keys(data.members ?? {})), settlements, chapterOf(data),
  );
  if (invalid.length > 0) functions.logger.warn("Skipped invalid bills or settlements", { group: group.id, invalid });
  if (unconverted.length > 0) functions.logger.warn("Bills or settlements without a conversion", { group: group.id, unconverted });
  return { balances, involvedIds: involved, totals };
}

/** Squabbles from before chapters are in their first. */
function chapterOf(data: DocumentData): number {
  return typeof data.chapter === "number" ? data.chapter : 0;
}

function onlyReactionsChanged(before: DocumentData | undefined, after: DocumentData | undefined): boolean {
  const { reactions: _before, ...restBefore } = before ?? {};
  const { reactions: _after, ...restAfter } = after ?? {};
  return isDeepStrictEqual(restBefore, restAfter);
}

/** A bill in another currency that has no conversion yet, nor one whose rate it can reuse. */
function needsRates(bill: BillData, groupCurrency: unknown): boolean {
  return typeof groupCurrency === "string"
    && !bill.deletedAt
    && typeof bill.date === "string"
    && typeof bill.currency === "string"
    && bill.currency !== groupCurrency
    && !currentFrozen(bill, groupCurrency)
    && !refreshedFrozen(bill, groupCurrency);
}

/**
 * The rates of a day: the ECB's latest published on or before it, and the wide source's for
 * that same day when a currency needed is one the ECB doesn't publish. Past days are kept in
 * `rates/{day}`, so each is fetched once; today's aren't, since the ECB may not have
 * published yet. Nil when Frankfurter has no answer for that day.
 */
async function ratesOn(day: string, needed: unknown[]): Promise<DayRates | null> {
  const cache = getFirestore().doc(`rates/${day}`);
  const cached = (await cache.get()).data() as Rates | undefined;
  let rates = cached ?? (await fetchRates(day));
  if (!rates) return null;
  let changed = !cached;
  const missing = needed.some((code) => typeof code === "string" && code !== "EUR" && !rates?.rates[code]);
  if (missing) {
    const wide = await fetchWideRates(rates.date);
    if (wide) {
      rates = withWideRates(rates, wide);
      changed = true;
    }
  }
  if (changed && day < new Date().toISOString().slice(0, 10)) await cache.set(rates);
  return { perEuro: { ...rates.rates, EUR: "1" }, rateDate: rates.date };
}

async function fetchRates(day: string): Promise<Rates | null> {
  const response = await fetch(`https://api.frankfurter.dev/v1/${day}`, { signal: AbortSignal.timeout(20_000) });
  // A day it has nothing for (before 1999, malformed) won't get better by retrying.
  if (response.status >= 400 && response.status < 500) {
    functions.logger.warn("No rates for that day", { day, status: response.status });
    return null;
  }
  if (!response.ok) throw new Error(`Rates answered ${response.status}`);
  return parseRates(await response.json());
}

/**
 * The wide source's rates for a day (free, public domain, no key), from jsDelivr or, when
 * that can't be reached, its Cloudflare mirror. Nil for a day it has nothing for.
 */
async function fetchWideRates(day: string): Promise<Record<string, string> | null> {
  const urls = [
    `https://cdn.jsdelivr.net/npm/@fawazahmed0/currency-api@${day}/v1/currencies/eur.json`,
    `https://${day}.currency-api.pages.dev/v1/currencies/eur.json`,
  ];
  let failure: unknown;
  for (const url of urls) {
    try {
      const response = await fetch(url, { signal: AbortSignal.timeout(20_000) });
      if (response.status === 404) {
        functions.logger.warn("No wide rates for that day", { day });
        return null;
      }
      if (!response.ok) throw new Error(`Wide rates answered ${response.status}`);
      return parseWideRates(await response.json());
    } catch (error) {
      failure = error;
    }
  }
  throw failure;
}

interface DayRates {
  perEuro: Record<string, string>;
  rateDate: string;
}

/**
 * Keeps `rates/latest` up to date (docs/specs/bills.md, "Exchange rates"). The ECB publishes
 * once a working day; looking a few times makes up for a failed run or a late publication.
 * The wide source fills in the rest for the same day; if it can't be had, the currencies it
 * gave last time stay, so the bill form's list doesn't shrink. Written only when there's
 * something new, since every write is a read for every phone.
 */
export const updateRates = functions
  .runWith({ serviceAccount: "firebase-adminsdk-fbsvc@squabble-9c1df.iam.gserviceaccount.com" })
  .pubsub.schedule("0 */6 * * *")
  .timeZone("Europe/Berlin")
  .onRun(async () => {
    const response = await fetch("https://api.frankfurter.dev/v1/latest", { signal: AbortSignal.timeout(20_000) });
    if (!response.ok) throw new Error(`Rates answered ${response.status}`);
    const ecb = parseRates(await response.json());
    const latest = getFirestore().doc("rates/latest");
    const current = (await latest.get()).data() as Rates | undefined;
    const hasWide = Object.keys(current?.rates ?? {}).length > Object.keys(ecb.rates).length;
    if (typeof current?.date === "string" && current.date >= ecb.date && hasWide) return;
    let wide: Record<string, string> | null = null;
    try {
      wide = await fetchWideRates(ecb.date);
    } catch (error) {
      functions.logger.warn("Wide rates unreachable", { error: String(error) });
    }
    if (!wide && typeof current?.date === "string" && current.date >= ecb.date) return;
    await latest.set(withWideRates(ecb, wide ?? current?.rates ?? {}));
  });

/**
 * Wipes everything stored for a user once their Auth account is deleted, so the app's own
 * deletion is a single call (delete the Auth user) that either happens or doesn't. Runs
 * with admin rights, outside the security rules, and is retried until it succeeds; every
 * step is safe to repeat.
 *
 * Auth's onDelete trigger only exists in the first-generation API.
 *
 * Covers (see docs/specs/data-and-sync.md): users/{uid} and its private documents, the
 * user's handles/{handle} lock, avatars/{uid}/ in Storage, their place in every group, and
 * their chat messages' texts and reactions (and a group's copy of their latest message), and
 * reports: the ones they filed, and the text copied into reports about their messages.
 * Anything new stored per user belongs here too.
 */
export const deleteUserData = functions
  // The Firebase Admin SDK account, which already has Firestore and Storage access: the
  // project has no default Compute Engine account for first-generation functions to use.
  .runWith({ failurePolicy: true, serviceAccount: "firebase-adminsdk-fbsvc@squabble-9c1df.iam.gserviceaccount.com" })
  .auth.user()
  .onDelete(async (user) => {
    const uid = user.uid;
    const db = getFirestore();

    // Found by owner rather than through the profile, so a retry after the profile is gone
    // still releases the handle.
    const handles = await db.collection("handles").where("uid", "==", uid).get();
    const batch = db.batch();
    handles.docs.forEach((handle) => batch.delete(handle.ref));
    await batch.commit();

    // Found through the user's own list, so this goes first.
    const people = await unlinkPeople(uid);
    // Their open invitations go too, and `invitationGone` tidies the squabbles.
    await db.recursiveDelete(db.doc(`users/${uid}`));

    const groups = await db.collection("groups").where("memberIds", "array-contains", uid).get();
    for (const group of groups.docs) {
      await stripInviter(group.id, group.data(), uid);
      await scrubMessages(group.ref, uid);
      await cancelDuelsOf(group.ref, uid);
      await leaveAsDeletedMember(group.ref, uid);
    }

    await scrubReports(uid);
    await scrubMembershipLines(uid);

    await getStorage().bucket().deleteFiles({ prefix: `avatars/${uid}/` });

    functions.logger.info("Deleted user data", { uid, handles: handles.size, groups: groups.size, people });
  });

/**
 * Takes a deleted account out of a group without breaking its bills: the uid leaves
 * memberIds, and its entry is reduced to `{ deleted: true }` so old bills can still say
 * "Deleted member". The creator's powers pass to the earliest-joined member who remains
 * (ties go by memberIds order); a group nobody is left in is deleted. See
 * docs/specs/groups.md.
 */
async function leaveAsDeletedMember(group: FirebaseFirestore.DocumentReference, uid: string): Promise<void> {
  const db = getFirestore();
  const isEmpty = await db.runTransaction(async (transaction) => {
    const snapshot = await transaction.get(group);
    const data = snapshot.data();
    if (!data) return false;
    const memberIds: string[] = data.memberIds ?? [];
    if (!memberIds.includes(uid)) return false;

    const remaining = memberIds.filter((id) => id !== uid);
    if (remaining.length === 0) return true;

    const update: Record<string, unknown> = {
      memberIds: remaining,
      [`members.${uid}`]: { deleted: true },
    };
    if (data.createdBy === uid) {
      update.createdBy = earliestJoined(remaining, data.members ?? {});
    }
    // The squabble lists quote the latest message; theirs is blanked like the rest.
    const activity = data.lastActivity;
    if (activity?.by === uid && activity.kind === "message") {
      update.lastActivity = { kind: "messageDeleted", by: uid, id: activity.id };
    }
    transaction.update(group, update);
    return false;
  });
  if (isEmpty) await deleteGroup(group);
}

/**
 * Blanks the name copied into membership lines about the user, in every squabble, including
 * ones they were only invited to (docs/specs/chat.md, "Membership lines").
 */
async function scrubMembershipLines(uid: string): Promise<void> {
  const lines = await getFirestore().collectionGroup("messages").where("subjectId", "==", uid).get();
  const writer = getFirestore().bulkWriter();
  for (const line of lines.docs) writer.update(line.ref, { subjectName: "" });
  await writer.close();
}

/**
 * Blanks the user's messages in a group and drops their reactions. The messages stay, shown
 * from "Deleted member", so replies to them still make sense (docs/specs/chat.md).
 */
async function scrubMessages(group: FirebaseFirestore.DocumentReference, uid: string): Promise<void> {
  const messages = group.collection("messages");
  const [authored, reacted] = await Promise.all([
    messages.where("authorId", "==", uid).get(),
    messages.where(new FieldPath("reactions", uid), "!=", null).get(),
  ]);
  // One write per message, as a message can be both the user's and reacted to by them.
  const updates = new Map<string, { ref: FirebaseFirestore.DocumentReference; fields: Record<string, unknown> }>();
  const fieldsFor = (message: FirebaseFirestore.QueryDocumentSnapshot) => {
    const entry = updates.get(message.id) ?? { ref: message.ref, fields: {} };
    updates.set(message.id, entry);
    return entry.fields;
  };
  for (const message of authored.docs) {
    const fields = fieldsFor(message);
    fields.text = FieldValue.delete();
    if (!message.get("deletedAt")) fields.deletedAt = FieldValue.serverTimestamp();
  }
  for (const message of reacted.docs) {
    fieldsFor(message)[`reactions.${uid}`] = FieldValue.delete();
  }
  const writer = getFirestore().bulkWriter();
  for (const { ref, fields } of updates.values()) writer.update(ref, fields);
  await writer.close();
}

/**
 * Deletes the reports the user filed, and blanks the message text copied into reports about
 * them, as their messages are blanked. Those reports stay, so a pattern is still visible.
 */
async function scrubReports(uid: string): Promise<void> {
  const reports = getFirestore().collection("reports");
  const [filed, about] = await Promise.all([
    reports.where("reportedBy", "==", uid).get(),
    reports.where("authorId", "==", uid).get(),
  ]);
  const writer = getFirestore().bulkWriter();
  const deleted = new Set(filed.docs.map((report) => report.id));
  for (const report of filed.docs) writer.delete(report.ref);
  for (const report of about.docs) {
    if (!deleted.has(report.id) && report.get("text") !== undefined) {
      writer.update(report.ref, { text: FieldValue.delete() });
    }
  }
  await writer.close();
}

/** Deletes a group with everything under it, its photo if it has one, and its invite. */
async function deleteGroup(group: FirebaseFirestore.DocumentReference): Promise<void> {
  await cleanUpGroup(group, (await group.get()).data());
}

async function cleanUpGroup(group: FirebaseFirestore.DocumentReference, data: DocumentData | undefined): Promise<void> {
  const image = data?.image;
  if (typeof data?.inviteCode === "string") {
    await getFirestore().doc(`invites/${data.inviteCode}`).delete();
  }
  await deleteInvitations(group.id, data);
  if (image?.kind === "photo" && typeof image.path === "string" && image.path.startsWith("groupImages/")) {
    // Already gone on a retry; that's fine.
    await getStorage().bucket().file(image.path).delete({ ignoreNotFound: true });
  }
  // Also deletes what's under a document that's already gone.
  await getFirestore().recursiveDelete(group);
}

/**
 * The creator deletes a squabble by deleting its document, which works offline; this then
 * deletes its messages, bills, settlements and reminders, its photo and its invite
 * (docs/specs/groups.md, "Leaving, archiving, deleting"). Reports about it stay.
 */
export const deleteGroupData = functions
  .runWith({ failurePolicy: true, serviceAccount: "firebase-adminsdk-fbsvc@squabble-9c1df.iam.gserviceaccount.com" })
  .firestore.document("groups/{groupId}")
  .onDelete(async (snapshot) => {
    await cleanUpGroup(snapshot.ref, snapshot.data());
    functions.logger.info("Deleted group data", { group: snapshot.id });
  });

function earliestJoined(memberIds: string[], members: Record<string, { joinedAt?: Timestamp }>): string {
  const joined = (id: string) => members[id]?.joinedAt?.toMillis() ?? Number.MAX_SAFE_INTEGER;
  // Array.prototype.sort is stable, so equal times keep memberIds order.
  return [...memberIds].sort((a, b) => joined(a) - joined(b))[0];
}

// Invites (docs/specs/groups.md, "Joining with an invite link"). A group's code lives on
// the group (`inviteCode`, so members can show it offline) and in invites/{code} -> groupId,
// which only these functions read or write. Callables run as the Admin SDK account, like
// deleteUserData, because the project has no default Compute Engine account.

/** 128 random bits, URL-safe. */
function newInviteCode(): string {
  return randomBytes(16).toString("base64url");
}

/** Safe to call twice, or at once: whoever gets there first makes the code. */
async function inviteCodeFor(groupId: string, checkAccess: (group: FirebaseFirestore.DocumentData | undefined) => void): Promise<string | null> {
  const db = getFirestore();
  const group = db.doc(`groups/${groupId}`);
  return db.runTransaction(async (transaction) => {
    const groupData = (await transaction.get(group)).data();
    checkAccess(groupData);
    if (!groupData) return null;
    if (typeof groupData.inviteCode === "string") return groupData.inviteCode;
    const fresh = newInviteCode();
    transaction.set(db.doc(`invites/${fresh}`), { groupId, createdAt: FieldValue.serverTimestamp() });
    transaction.update(group, { inviteCode: fresh });
    return fresh;
  });
}

/**
 * Makes a new squabble's invite link before anyone looks for it. A trigger rather than a call
 * from the app, which would race the squabble's own write to the server.
 */
export const createInviteForNewGroup = functions
  .runWith({ failurePolicy: true, serviceAccount: "firebase-adminsdk-fbsvc@squabble-9c1df.iam.gserviceaccount.com" })
  .firestore.document("groups/{groupId}")
  .onCreate(async (_snapshot, context) => {
    await inviteCodeFor(context.params.groupId, () => {});
  });

/** Returns the squabble's invite code, creating one if it has none yet. */
export const createInvite = callable.onCall(async (data, context) => {
  const uid = requireUid(context);
  const code = await inviteCodeFor(requireString(data?.groupId, "groupId"), (group) => {
    if (!group || !(group.memberIds ?? []).includes(uid)) {
      throw new functions.https.HttpsError("permission-denied", "Not a member.");
    }
    if (group.archivedAt) throw new functions.https.HttpsError("failed-precondition", "archived");
  });
  return { code };
});

/** The creator kills the current link and gets a new one. */
export const resetInvite = callable.onCall(async (data, context) => {
  const uid = requireUid(context);
  const groupId = requireString(data?.groupId, "groupId");
  const db = getFirestore();
  const group = db.doc(`groups/${groupId}`);
  const code = await db.runTransaction(async (transaction) => {
    const groupData = (await transaction.get(group)).data();
    if (!groupData || groupData.createdBy !== uid) {
      throw new functions.https.HttpsError("permission-denied", "Only the creator can reset the link.");
    }
    if (groupData.archivedAt) throw new functions.https.HttpsError("failed-precondition", "archived");
    if (typeof groupData.inviteCode === "string") transaction.delete(db.doc(`invites/${groupData.inviteCode}`));
    const fresh = newInviteCode();
    transaction.set(db.doc(`invites/${fresh}`), { groupId, createdAt: FieldValue.serverTimestamp() });
    transaction.update(group, { inviteCode: fresh });
    return fresh;
  });
  return { code };
});

async function groupForCode(code: string): Promise<FirebaseFirestore.DocumentReference> {
  const invite = (await getFirestore().doc(`invites/${code}`).get()).data();
  if (typeof invite?.groupId !== "string") throw new functions.https.HttpsError("not-found", "Unknown or reset link.");
  return getFirestore().doc(`groups/${invite.groupId}`);
}

/** What a non-member may see before joining: the name, picture and member count. */
export const previewInvite = callable.onCall(async (data, context) => {
  const uid = requireUid(context);
  const code = requireString(data?.code, "code");
  const group = await groupForCode(code);
  const groupData = (await group.get()).data();
  if (!groupData) throw new functions.https.HttpsError("not-found", "Unknown or reset link.");
  const memberIds: string[] = groupData.memberIds ?? [];
  return {
    groupId: group.id,
    name: groupData.name,
    image: groupData.image ?? null,
    memberCount: memberIds.length,
    isMember: memberIds.includes(uid),
    isArchived: Boolean(groupData.archivedAt),
  };
});

/**
 * Adds the caller to the squabble behind the code, copying their public profile into their
 * entry, as the app does for the creator, and their payment details into `paymentCopy`.
 * Joining again is a no-op.
 */
export const joinGroup = callable.onCall(async (data, context) => {
  const uid = requireUid(context);
  const code = requireString(data?.code, "code");
  const db = getFirestore();
  const group = await groupForCode(code);
  await db.runTransaction(async (transaction) => {
    const [groupSnapshot, profileSnapshot, paymentSnapshot] = await Promise.all([
      transaction.get(group),
      transaction.get(db.doc(`users/${uid}`)),
      transaction.get(db.doc(`users/${uid}/private/payment`)),
    ]);
    const groupData = groupSnapshot.data();
    // A reset between the lookup and here: the old code no longer belongs to this group.
    if (!groupData || groupData.inviteCode !== code) {
      throw new functions.https.HttpsError("not-found", "Unknown or reset link.");
    }
    const memberIds: string[] = groupData.memberIds ?? [];
    if (memberIds.includes(uid)) return;
    if (groupData.archivedAt) throw new functions.https.HttpsError("failed-precondition", "archived");
    // Someone invited who joins by link takes their invitation's seat.
    const isInvited = groupData.invited?.[uid] !== undefined;
    const seats = memberIds.length + Object.keys(groupData.invited ?? {}).length - (isInvited ? 1 : 0);
    if (seats >= maxMembers) throw new functions.https.HttpsError("resource-exhausted", "full");
    const profile = profileSnapshot.data();
    if (!profile) throw new functions.https.HttpsError("failed-precondition", "no-profile");

    const update: Record<string, unknown> = {
      memberIds: FieldValue.arrayUnion(uid),
      [`members.${uid}`]: memberEntry(profile),
      updatedAt: FieldValue.serverTimestamp(),
    };
    if (isInvited) {
      update[`invited.${uid}`] = FieldValue.delete();
      transaction.delete(db.doc(`users/${uid}/invitations/${group.id}`));
    }
    transaction.update(group, update);
    transaction.set(paymentCopy(group.id, uid), paymentCopyFields(paymentSnapshot.data()));
    addMembershipLine(transaction, group.id, "joined", uid, uid, profile.displayName);
  });
  return { groupId: group.id };
});

/**
 * Changes a squabble's currency (docs/specs/groups.md, "Currency"). Without payments in the
 * current chapter, every bill in it is converted again from its own amounts at the rate of
 * its own day, so changing back gives the same numbers. With payments, only while everyone is
 * settled: the chapter is closed (each of its entries stamped with it) and a new one starts
 * at zero. Refused while a bill is still being converted, and if any bill can't be.
 */
export const changeGroupCurrency = callable.onCall(async (data, context) => {
  const uid = requireUid(context);
  const groupId = requireString(data?.groupId, "groupId");
  const currency = requireString(data?.currency, "currency");
  if (!/^[A-Z]{3}$/.test(currency)) throw new functions.https.HttpsError("invalid-argument", "Bad currency.");
  const db = getFirestore();
  const group = db.doc(`groups/${groupId}`);
  // A bill added between reading the rates and the transaction needs a rate of its own.
  for (let attempt = 0; attempt < 3; attempt++) {
    const rates = await ratesForBills(group, currency);
    const done = await db.runTransaction(async (transaction) => {
      const groupData = (await transaction.get(group)).data();
      if (!groupData || !(groupData.memberIds ?? []).includes(uid)) {
        throw new functions.https.HttpsError("permission-denied", "Not a member.");
      }
      if (groupData.archivedAt) throw new functions.https.HttpsError("failed-precondition", "archived");
      if (groupData.currency === currency) return true;
      const chapter = chapterOf(groupData);
      const billDocs = (await transaction.get(group.collection("bills"))).docs;
      const settlementDocs = (await transaction.get(group.collection("settlements"))).docs;
      const bills = billDocs.map((bill) => ({ id: bill.id, ref: bill.ref, data: bill.data() as BillData }));
      const settlements = settlementDocs.map((settlement) => ({ id: settlement.id, ref: settlement.ref, data: settlement.data() as SettlementData }));
      const current = bills.filter(({ data }) => !data.deletedAt && isInChapter(data, chapter));
      if (current.some(({ data }) => data.currency !== groupData.currency && !currentFrozen(data, groupData.currency))) {
        throw new functions.https.HttpsError("failed-precondition", "converting");
      }

      // Its shares are still moving, and claims can't follow it into a closed chapter.
      if (current.some(({ data }) => hasClaims(data))) throw new functions.https.HttpsError("failed-precondition", "claiming");

      if (settlements.some(({ data }) => !data.deletedAt && isInChapter(data, chapter))) {
        if (Object.values(groupData.balances ?? {}).some((amount) => amount !== 0)) {
          throw new functions.https.HttpsError("failed-precondition", "unsettled");
        }
        for (const entry of [...bills, ...settlements]) {
          if (typeof entry.data.chapter !== "number") transaction.update(entry.ref, { chapter });
        }
        transaction.update(group, { currency, chapter: chapter + 1, balances: {}, involvedIds: [], totals: { spentMinor: 0, shares: {} } });
        return true;
      }

      const reconverted = new Map<string, BillData>();
      for (const bill of current) {
        if (bill.data.currency === currency) {
          const { frozen: _frozen, ...plain } = bill.data;
          reconverted.set(bill.id, plain);
          if (bill.data.frozen !== undefined) transaction.update(bill.ref, { frozen: FieldValue.delete() });
          continue;
        }
        const dayRates = rates.get(`${bill.data.date}`);
        if (dayRates === undefined) return false;
        const frozen = dayRates ? freeze(bill.data, currency, dayRates) : null;
        if (!frozen) throw new functions.https.HttpsError("failed-precondition", "unconvertible");
        reconverted.set(bill.id, { ...bill.data, frozen });
        transaction.update(bill.ref, { frozen });
      }
      const counted = countedBalances(
        group, groupData, currency,
        bills.map(({ id, data }) => ({ id, data: reconverted.get(id) ?? data })),
        settlements,
      );
      transaction.update(group, { currency, ...counted });
      return true;
    });
    if (done) return { currency };
  }
  throw new functions.https.HttpsError("aborted", "busy");
});

/** The rates of every day a bill in the current chapter needs converting on. */
async function ratesForBills(group: FirebaseFirestore.DocumentReference, currency: string): Promise<Map<string, DayRates | null>> {
  const [groupSnapshot, bills] = await Promise.all([group.get(), group.collection("bills").get()]);
  const chapter = chapterOf(groupSnapshot.data() ?? {});
  const needed = new Map<string, Set<unknown>>();
  for (const bill of bills.docs) {
    const data = bill.data() as BillData;
    if (data.deletedAt || !isInChapter(data, chapter) || data.currency === currency || typeof data.date !== "string") continue;
    needed.set(data.date, (needed.get(data.date) ?? new Set()).add(data.currency));
  }
  const rates = new Map<string, DayRates | null>();
  for (const [day, codes] of needed) rates.set(day, await ratesOn(day, [...codes, currency]));
  return rates;
}
