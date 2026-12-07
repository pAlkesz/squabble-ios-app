import { FieldValue, getFirestore } from "firebase-admin/firestore";
import { paymentCopy, paymentCopyFields, retrying } from "./common";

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
 */
export const setUpNewGroup = retrying
  .firestore.document("groups/{groupId}")
  .onCreate(async (snapshot, context) => {
    const creator = snapshot.get("createdBy");
    if (typeof creator !== "string") return;
    const { groupId } = context.params;
    const db = getFirestore();
    const payment = await db.doc(`users/${creator}/private/payment`).get();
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
    await batch.commit();
  });
