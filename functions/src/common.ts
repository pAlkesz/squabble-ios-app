import { type DocumentData, FieldValue, getFirestore } from "firebase-admin/firestore";
import * as functions from "firebase-functions/v1";

/**
 * Every function runs as the Firebase Admin SDK account, which already has Firestore and
 * Storage access: the project has no default Compute Engine account for first-generation
 * functions to use.
 */
export const serviceAccount = "firebase-adminsdk-fbsvc@squabble-9c1df.iam.gserviceaccount.com";

export const callable = functions.runWith({ serviceAccount }).https;

/** Triggers retry until they succeed, so each must be safe to run twice. */
export const retrying = functions.runWith({ failurePolicy: true, serviceAccount });

/** Members and open invitations together (docs/specs/groups.md). */
export const maxMembers = 50;

export function requireUid(context: functions.https.CallableContext): string {
  const uid = context.auth?.uid;
  if (!uid) throw new functions.https.HttpsError("unauthenticated", "Sign in first.");
  return uid;
}

export function requireString(value: unknown, name: string): string {
  if (typeof value !== "string" || value.length === 0 || value.length > 200) {
    throw new functions.https.HttpsError("invalid-argument", `Missing ${name}.`);
  }
  return value;
}

/**
 * A member's entry as the app writes the creator's: a copy of their public profile. Their
 * payment details go in `paymentCopy` instead, which only members read.
 */
export function memberEntry(profile: DocumentData): Record<string, unknown> {
  const entry: Record<string, unknown> = {
    displayName: profile.displayName,
    avatar: profile.avatar,
    joinedAt: FieldValue.serverTimestamp(),
  };
  if (typeof profile.handle === "string") entry.handle = profile.handle;
  return entry;
}

/** A membership line in a squabble's chat (docs/specs/chat.md, "Membership lines"). */
export type MembershipEvent = "invited" | "added" | "joined" | "declined" | "withdrawn" | "removed" | "left" | "started";

/**
 * Writes a membership line into the group's chat, inside the caller's transaction. `by` is who
 * did it; `subjectName` is copied, as someone invited but never a member has no entry. A
 * trigger passes `lineId`, so a retry writes the same line again rather than a second one.
 */
export function addMembershipLine(
  transaction: FirebaseFirestore.Transaction,
  groupId: string,
  event: MembershipEvent,
  by: string,
  subject: string,
  subjectName: unknown,
  lineId?: string,
): void {
  const messages = getFirestore().collection(`groups/${groupId}/messages`);
  const line = lineId ? messages.doc(lineId) : messages.doc();
  transaction.set(line, {
    kind: "event",
    event,
    authorId: by,
    subjectId: subject,
    subjectName: typeof subjectName === "string" ? subjectName : "",
    createdAt: FieldValue.serverTimestamp(),
    reactions: {},
  });
}

/** The public part of a profile, as copied into People lists and invitations. */
export function publicProfile(source: DocumentData): Record<string, unknown> {
  const copy: Record<string, unknown> = { displayName: source.displayName, avatar: source.avatar };
  if (typeof source.handle === "string") copy.handle = source.handle;
  return copy;
}

/**
 * `groups/{groupId}/payments/{uid}`: a member's payment details, copied from their private
 * document so group-mates can pay them. Apart from the group document, because people with
 * an open invitation read that (docs/specs/groups.md, "Payment details in a squabble").
 */
export function paymentCopy(groupId: string, uid: string): FirebaseFirestore.DocumentReference {
  return getFirestore().doc(`groups/${groupId}/payments/${uid}`);
}

export function paymentCopyFields(payment: DocumentData | undefined): { methods: unknown[] } {
  return { methods: Array.isArray(payment?.methods) ? payment.methods : [] };
}
