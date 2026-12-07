import { getFirestore } from "firebase-admin/firestore";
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

/** The creator's copy in a new squabble; the app writes the squabble, offline too. */
export const copyCreatorPayment = retrying
  .firestore.document("groups/{groupId}")
  .onCreate(async (snapshot, context) => {
    const creator = snapshot.get("createdBy");
    if (typeof creator !== "string") return;
    const payment = await getFirestore().doc(`users/${creator}/private/payment`).get();
    await paymentCopy(context.params.groupId, creator).set(paymentCopyFields(payment.data()));
  });
