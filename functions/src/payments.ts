import { FieldValue, getFirestore } from "firebase-admin/firestore";
import { memberEntry, paymentCopy, paymentCopyFields, retrying } from "./common";

// Payment details in a squabble (docs/specs/groups.md, "Payment details in a squabble"): each
// member's in `groups/{groupId}/payments/{uid}`, which only members read. Only these functions
// write them, from the member's own `users/{uid}/private/payment`.

/** Copies a member's payment details into every squabble they're in, whenever they change. */
export const updatePaymentCopies = retrying
  .firestore.document("users/{uid}/private/payment")
  .onWrite(async (_change, context) => {
    const { uid } = context.params;
    const db = getFirestore();
    // The document as it is now, not as the event saw it: a retry, or two edits close
    // together, must never put back an older copy.
    const [payment, groups] = await Promise.all([
      db.doc(`users/${uid}/private/payment`).get(),
      db.collection("groups").where("memberIds", "array-contains", uid).get(),
    ]);
    const writer = db.bulkWriter();
    for (const group of groups.docs) {
      if (payment.exists) writer.set(paymentCopy(group.id, uid), paymentCopyFields(payment.data()));
      else writer.delete(paymentCopy(group.id, uid));
    }
    await writer.close();
  });

/**
 * What a new squabble needs that the app can't write (it writes the squabble, offline too): the
 * creator's payment copy, and the "started the squabble" line at the top of its chat
 * (docs/specs/chat.md, "Membership lines"), dated with the squabble so it sorts first.
 *
 * A squabble made from a person's page starts with them in it too (the rules allow one person
 * off the creator's People list): they get what `addMember` gives, their payment copy, their
 * entry as their own profile says (the app wrote its People-list copy) and an "added" line. One
 * whose account is gone by now is taken back out. Fixed line ids, so a retry writes nothing twice.
 */
export const setUpNewGroup = retrying
  .firestore.document("groups/{groupId}")
  .onCreate(async (snapshot, context) => {
    const creator = snapshot.get("createdBy");
    if (typeof creator !== "string") return;
    const { groupId } = context.params;
    const db = getFirestore();
    const memberIds: string[] = snapshot.get("memberIds") ?? [];
    const others = memberIds.filter((uid) => uid !== creator);
    const [payment, ...found] = await Promise.all([
      db.doc(`users/${creator}/private/payment`).get(),
      ...others.flatMap((uid) => [db.doc(`users/${uid}`).get(), db.doc(`users/${uid}/private/payment`).get()]),
    ]);
    const batch = db.batch();
    batch.set(paymentCopy(groupId, creator), paymentCopyFields(payment.data()));
    batch.set(db.doc(`groups/${groupId}/messages/started`), {
      kind: "event",
      event: "started",
      authorId: creator,
      subjectId: creator,
      subjectName: snapshot.get(`members.${creator}.displayName`) ?? "",
      createdAt: snapshot.get("createdAt") ?? FieldValue.serverTimestamp(),
      reactions: {},
    });
    others.forEach((uid, index) => {
      const profile = found[index * 2].data();
      if (!profile) {
        batch.update(snapshot.ref, {
          memberIds: FieldValue.arrayRemove(uid),
          [`members.${uid}`]: FieldValue.delete(),
        });
        return;
      }
      const entry: Record<string, unknown> = {
        ...memberEntry(profile),
        joinedAt: snapshot.get(`members.${uid}.joinedAt`) ?? FieldValue.serverTimestamp(),
      };
      batch.update(snapshot.ref, { [`members.${uid}`]: entry });
      batch.set(paymentCopy(groupId, uid), paymentCopyFields(found[index * 2 + 1].data()));
      batch.set(db.doc(`groups/${groupId}/messages/added-${uid}`), {
        kind: "event",
        event: "added",
        authorId: creator,
        subjectId: uid,
        subjectName: profile.displayName ?? "",
        createdAt: FieldValue.serverTimestamp(),
        reactions: {},
      });
    });
    await batch.commit();
  });
