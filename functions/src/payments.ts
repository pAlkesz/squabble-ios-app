import { FieldValue, getFirestore } from "firebase-admin/firestore";
import * as functions from "firebase-functions/v1";
import { paymentCopy, paymentCopyFields, retrying, serviceAccount } from "./common";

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

/**
 * One-off (Dec 2026): payment details used to be copied into the member entries on the group
 * document. Writes every current member's copy from their own document and takes the old
 * copies off the entries. Safe to run again; removed once it has run.
 */
export const migratePaymentCopies = functions
  .runWith({ serviceAccount, timeoutSeconds: 540 })
  .https.onRequest(async (_request, response) => {
    const db = getFirestore();
    const groups = await db.collection("groups").get();
    let copies = 0;
    let entries = 0;
    for (const group of groups.docs) {
      const data = group.data();
      for (const uid of (data.memberIds ?? []) as string[]) {
        const payment = await db.doc(`users/${uid}/private/payment`).get();
        await paymentCopy(group.id, uid).set(paymentCopyFields(payment.data()));
        copies += 1;
      }
      const stale = Object.entries<FirebaseFirestore.DocumentData>(data.members ?? {})
        .filter(([, entry]) => entry && "payment" in entry)
        .map(([uid]) => uid);
      if (stale.length > 0) {
        await group.ref.update(Object.fromEntries(stale.map((uid) => [`members.${uid}.payment`, FieldValue.delete()])));
        entries += stale.length;
      }
    }
    response.json({ groups: groups.size, copies, entries });
  });
