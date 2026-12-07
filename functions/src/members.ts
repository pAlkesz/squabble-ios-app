import { type DocumentData, FieldValue, getFirestore } from "firebase-admin/firestore";
import * as functions from "firebase-functions/v1";
import { addMembershipLine, callable, maxMembers, memberEntry, paymentCopy, paymentCopyFields, publicProfile, requireString, requireUid, retrying } from "./common";

// Adding people to a squabble (docs/specs/groups.md, "Adding people"). Someone on the adder's
// People list goes straight in; anyone else gets users/{uid}/invitations/{groupId} and an
// `invited.{uid}` entry on the group, until they accept or decline.

function refuse(code: functions.https.FunctionsErrorCode, message: string): never {
  throw new functions.https.HttpsError(code, message);
}

/** How many places are taken: members and open invitations alike. */
function seatsTaken(group: DocumentData): number {
  return (group.memberIds ?? []).length + Object.keys(group.invited ?? {}).length;
}

/**
 * A current member adds `uid`: straight in if they're on the caller's People list, else an
 * invitation. Returns `{ status: "added" | "invited" }`; adding a member or inviting again
 * changes nothing.
 */
export const addMember = callable.onCall(async (data, context) => {
  const caller = requireUid(context);
  const groupId = requireString(data?.groupId, "groupId");
  const uid = requireString(data?.uid, "uid");
  if (uid === caller) refuse("invalid-argument", "Can't add yourself.");
  const db = getFirestore();
  const group = db.doc(`groups/${groupId}`);
  const invitation = db.doc(`users/${uid}/invitations/${groupId}`);
  const status = await db.runTransaction(async (transaction) => {
    const [groupSnapshot, profileSnapshot, paymentSnapshot, known, callerProfile] = await Promise.all([
      transaction.get(group),
      transaction.get(db.doc(`users/${uid}`)),
      transaction.get(db.doc(`users/${uid}/private/payment`)),
      transaction.get(db.doc(`users/${caller}/people/${uid}`)),
      transaction.get(db.doc(`users/${caller}`)),
    ]);
    const groupData = groupSnapshot.data();
    const memberIds: string[] = groupData?.memberIds ?? [];
    if (!groupData || !memberIds.includes(caller)) refuse("permission-denied", "Not a member.");
    if (memberIds.includes(uid)) return "added";
    if (groupData.archivedAt) refuse("failed-precondition", "archived");
    const profile = profileSnapshot.data();
    if (!profile) refuse("not-found", "no-profile");
    const isInvited = groupData.invited?.[uid] !== undefined;

    if (known.exists) {
      // Their invitation's seat becomes their member seat.
      if (seatsTaken(groupData) - (isInvited ? 1 : 0) >= maxMembers) refuse("resource-exhausted", "full");
      const update: Record<string, unknown> = {
        memberIds: FieldValue.arrayUnion(uid),
        [`members.${uid}`]: memberEntry(profile),
        updatedAt: FieldValue.serverTimestamp(),
      };
      if (isInvited) {
        update[`invited.${uid}`] = FieldValue.delete();
        transaction.delete(invitation);
      }
      transaction.update(group, update);
      transaction.set(paymentCopy(groupId, uid), paymentCopyFields(paymentSnapshot.data()));
      addMembershipLine(transaction, groupId, "added", caller, uid, profile.displayName);
      return "added";
    }

    if (isInvited) return "invited";
    if (seatsTaken(groupData) >= maxMembers) refuse("resource-exhausted", "full");
    const inviter = callerProfile.data() ?? {};
    const sent: Record<string, unknown> = {
      name: groupData.name,
      invitedBy: caller,
      invitedByName: inviter.displayName ?? "",
      invitedAt: FieldValue.serverTimestamp(),
      // As it was when sent; the invited person can't read the group to count again.
      memberCount: memberIds.length,
    };
    if (groupData.image) sent.image = groupData.image;
    if (inviter.avatar) sent.invitedByAvatar = inviter.avatar;
    transaction.set(invitation, sent);
    transaction.update(group, {
      [`invited.${uid}`]: { ...publicProfile(profile), invitedBy: caller, invitedAt: FieldValue.serverTimestamp() },
    });
    addMembershipLine(transaction, groupId, "invited", caller, uid, profile.displayName);
    return "invited";
  });
  return { status };
});

/**
 * Why `caller` may not remove `uid` from the group, or `undefined` if they may: only the
 * creator removes others, never in an archived squabble, and only someone who's settled.
 */
export function removalRefusal(group: DocumentData | undefined, caller: string, uid: string): [functions.https.FunctionsErrorCode, string] | undefined {
  const memberIds: string[] = group?.memberIds ?? [];
  if (!group || !memberIds.includes(caller)) return ["permission-denied", "not-member"];
  if (group.createdBy !== caller) return ["permission-denied", "not-creator"];
  if (uid === caller) return ["invalid-argument", "self"];
  if (group.archivedAt) return ["failed-precondition", "archived"];
  if ((group.balances?.[uid] ?? 0) !== 0) return ["failed-precondition", "unsettled"];
  return undefined;
}

/**
 * The creator removes a settled member, as if they had left: out of `memberIds`, their entry
 * kept with `leftAt`. Removing someone who's already gone changes nothing. A function rather
 * than a rule, because a rule can't name which entry it should check, and so the server
 * checks the balance.
 */
export const removeMember = callable.onCall(async (data, context) => {
  const caller = requireUid(context);
  const groupId = requireString(data?.groupId, "groupId");
  const uid = requireString(data?.uid, "uid");
  const db = getFirestore();
  const group = db.doc(`groups/${groupId}`);
  await db.runTransaction(async (transaction) => {
    const groupData = (await transaction.get(group)).data();
    if (groupData && !(groupData.memberIds ?? []).includes(uid) && groupData.createdBy === caller) return;
    const refusal = removalRefusal(groupData, caller, uid);
    if (refusal) refuse(...refusal);
    transaction.update(group, {
      memberIds: FieldValue.arrayRemove(uid),
      [`members.${uid}.leftAt`]: FieldValue.serverTimestamp(),
      // So `membersLeft` knows this one has its line already.
      [`members.${uid}.removedBy`]: caller,
    });
    addMembershipLine(transaction, groupId, "removed", caller, uid, groupData?.members?.[uid]?.displayName);
  });
  return {};
});

/**
 * Why `caller` may not withdraw `uid`'s invitation, or `undefined` if they may: whoever sent
 * it, or the creator, while it's open and the squabble isn't archived.
 */
export function withdrawalRefusal(group: DocumentData | undefined, caller: string, uid: string): [functions.https.FunctionsErrorCode, string] | undefined {
  if (!group || !(group.memberIds ?? []).includes(caller)) return ["permission-denied", "not-member"];
  const invitation = group.invited?.[uid];
  if (invitation === undefined) return undefined;
  if (invitation?.invitedBy !== caller && group.createdBy !== caller) return ["permission-denied", "not-inviter"];
  if (group.archivedAt) return ["failed-precondition", "archived"];
  return undefined;
}

/** Takes back an open invitation: the invited person's copy and the group's entry both go. */
export const withdrawInvitation = callable.onCall(async (data, context) => {
  const caller = requireUid(context);
  const groupId = requireString(data?.groupId, "groupId");
  const uid = requireString(data?.uid, "uid");
  const db = getFirestore();
  const group = db.doc(`groups/${groupId}`);
  await db.runTransaction(async (transaction) => {
    const groupData = (await transaction.get(group)).data();
    const refusal = withdrawalRefusal(groupData, caller, uid);
    if (refusal) refuse(...refusal);
    // Already answered or withdrawn: nothing left to take back.
    if (groupData?.invited?.[uid] === undefined) return;
    transaction.delete(db.doc(`users/${uid}/invitations/${groupId}`));
    transaction.update(group, { [`invited.${uid}`]: FieldValue.delete() });
    addMembershipLine(transaction, groupId, "withdrawn", caller, uid, groupData?.invited?.[uid]?.displayName);
  });
  return {};
});

/** The invited person joins, as `joinGroup` adds someone, and the invitation goes. */
export const acceptInvitation = callable.onCall(async (data, context) => {
  const uid = requireUid(context);
  const groupId = requireString(data?.groupId, "groupId");
  const db = getFirestore();
  const group = db.doc(`groups/${groupId}`);
  const invitation = db.doc(`users/${uid}/invitations/${groupId}`);
  const isGone = await db.runTransaction(async (transaction) => {
    const [invitationSnapshot, groupSnapshot, profileSnapshot, paymentSnapshot] = await Promise.all([
      transaction.get(invitation),
      transaction.get(group),
      transaction.get(db.doc(`users/${uid}`)),
      transaction.get(db.doc(`users/${uid}/private/payment`)),
    ]);
    const groupData = groupSnapshot.data();
    // Throwing would roll back the clean-up, so a squabble that's gone is reported after it.
    if (!groupData) {
      if (invitationSnapshot.exists) transaction.delete(invitation);
      return true;
    }
    const memberIds: string[] = groupData.memberIds ?? [];
    if (memberIds.includes(uid)) {
      if (invitationSnapshot.exists) transaction.delete(invitation);
      return false;
    }
    if (!invitationSnapshot.exists) refuse("not-found", "gone");
    if (groupData.archivedAt) refuse("failed-precondition", "archived");
    // Their own invitation already holds a seat.
    if (seatsTaken(groupData) - 1 >= maxMembers) refuse("resource-exhausted", "full");
    const profile = profileSnapshot.data();
    if (!profile) refuse("failed-precondition", "no-profile");
    transaction.update(group, {
      memberIds: FieldValue.arrayUnion(uid),
      [`members.${uid}`]: memberEntry(profile),
      [`invited.${uid}`]: FieldValue.delete(),
      updatedAt: FieldValue.serverTimestamp(),
    });
    transaction.set(paymentCopy(groupId, uid), paymentCopyFields(paymentSnapshot.data()));
    transaction.delete(invitation);
    addMembershipLine(transaction, groupId, "joined", uid, uid, profile.displayName);
    return false;
  });
  if (isGone) refuse("not-found", "gone");
  return { groupId };
});

/**
 * However an invitation goes (accepted, declined from the app, the account deleted), the
 * squabble stops showing the person as invited.
 */
export const invitationGone = retrying
  .firestore.document("users/{uid}/invitations/{groupId}")
  .onDelete(async (_snapshot, context) => {
    const { uid, groupId } = context.params;
    const group = getFirestore().doc(`groups/${groupId}`);
    await getFirestore().runTransaction(async (transaction) => {
      const data = (await transaction.get(group)).data();
      const invited = data?.invited?.[uid];
      if (invited === undefined) return;
      transaction.update(group, { [`invited.${uid}`]: FieldValue.delete() });
      // Joining and withdrawing take the entry off themselves, with their own line; what's
      // left is the invitation going unanswered: declined, or the account deleted.
      if (!(data?.memberIds ?? []).includes(uid)) addMembershipLine(transaction, groupId, "declined", uid, uid, invited.displayName);
    });
  });

/**
 * Who left the squabble on their own between two versions of it: out of `memberIds` with a
 * `leftAt` (which leaving sets) and no `removedBy` (which removing sets, with its own line).
 * A deleted account has neither, and no line.
 */
export function leavers(before: DocumentData | undefined, after: DocumentData | undefined): { uid: string; name: unknown }[] {
  const now: string[] = after?.memberIds ?? [];
  return ((before?.memberIds ?? []) as string[])
    .filter((uid) => !now.includes(uid))
    .filter((uid) => after?.members?.[uid]?.leftAt && !after?.members?.[uid]?.removedBy)
    .map((uid) => ({ uid, name: before?.members?.[uid]?.displayName }));
}

/** Everyone out of `memberIds` between two versions: left, removed or deleted. */
export function departed(before: DocumentData | undefined, after: DocumentData | undefined): string[] {
  const now: string[] = after?.memberIds ?? [];
  return ((before?.memberIds ?? []) as string[]).filter((uid) => !now.includes(uid));
}

/**
 * Whoever is out of a squabble, however they went, takes their payment details with them.
 * Leaving is the app's own write (it works offline), so its line comes from here too
 * (docs/specs/chat.md, "Membership lines"). The last one out deletes the squabble instead.
 */
export const membersLeft = retrying
  .firestore.document("groups/{groupId}")
  .onUpdate(async (change, context) => {
    const out = departed(change.before.data(), change.after.data());
    if (out.length === 0) return;
    const gone = leavers(change.before.data(), change.after.data());
    const { groupId } = context.params;
    await getFirestore().runTransaction(async (transaction) => {
      for (const uid of out) transaction.delete(paymentCopy(groupId, uid));
      for (const { uid, name } of gone) {
        addMembershipLine(transaction, groupId, "left", uid, uid, name, `left-${uid}-${context.eventId}`);
      }
    });
  });

/** A deleted squabble's open invitations go with it. */
export async function deleteInvitations(groupId: string, group: DocumentData | undefined): Promise<void> {
  const invited = Object.keys(group?.invited ?? {});
  if (invited.length === 0) return;
  const db = getFirestore();
  const writer = db.bulkWriter();
  for (const uid of invited) writer.delete(db.doc(`users/${uid}/invitations/${groupId}`));
  await writer.close();
}

/** A deleted account's name and avatar come off the invitations it sent that are still open. */
export async function stripInviter(groupId: string, group: DocumentData, uid: string): Promise<void> {
  const invited = Object.entries<DocumentData>(group.invited ?? {})
    .filter(([, entry]) => entry?.invitedBy === uid)
    .map(([invitee]) => invitee);
  if (invited.length === 0) return;
  const db = getFirestore();
  const writer = db.bulkWriter();
  writer.onWriteError((error) => error.code !== 5 && error.failedAttempts < 5);
  for (const invitee of invited) {
    writer.update(db.doc(`users/${invitee}/invitations/${groupId}`), {
      invitedByName: "",
      invitedByAvatar: FieldValue.delete(),
    }).catch(() => {});
  }
  await writer.close();
}
