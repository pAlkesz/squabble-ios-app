import { type DocumentData, FieldValue, getFirestore, Timestamp } from "firebase-admin/firestore";
import * as functions from "firebase-functions/v1";
import { claimedSplit, hasClaims } from "./claims";
import { callable, requireString, requireUid, serviceAccount } from "./common";

// Objection! (docs/specs/games.md): a member with a share in a bill challenges its payer to
// rock-paper-scissors. Moves sit in groups/{gid}/duels/{id}/sealed/moves, which no rule lets
// anyone read, until both are in; only these functions write duels. The bill never changes.

export type Move = "rock" | "paper" | "scissors";
export type Result = "challenger" | "defender" | "draw";

/** Three tied rounds and it's a hung jury. */
export const maxRounds = 3;
/** How long a player has to move in a round before it lapses. */
export const answerWindowMs = 48 * 60 * 60 * 1000;

const moves: readonly string[] = ["rock", "paper", "scissors"];

export function isMove(value: unknown): value is Move {
  return typeof value === "string" && moves.includes(value);
}

/** Who wins a round, or nil on a tie. */
export function roundWinner(challenger: Move, defender: Move): Exclude<Result, "draw"> | null {
  if (challenger === defender) return null;
  const beats: Record<Move, Move> = { rock: "scissors", paper: "rock", scissors: "paper" };
  return beats[challenger] === defender ? "challenger" : "defender";
}

/**
 * What `uid` pays of a bill, in its own currency: the claims' shares on an open bill, else its
 * stored shares. Nil when the bill can't be read that way.
 */
export function shareOf(bill: DocumentData, memberIds: ReadonlySet<string>, uid: string): number | null {
  if (hasClaims(bill)) {
    const split = claimedSplit("", bill, memberIds);
    return split ? (split.shares[uid] ?? 0) : null;
  }
  const shares = bill.shares;
  if (typeof shares !== "object" || shares === null) return null;
  const share = (shares as Record<string, unknown>)[uid];
  return Number.isSafeInteger(share) ? (share as number) : 0;
}

type Refusal = [functions.https.FunctionsErrorCode, string];

/** Why `caller` can't object to the bill, if they can't. `earlier` are the bill's duels so far. */
export function objectionRefusal(
  group: DocumentData | undefined,
  bill: DocumentData | undefined,
  caller: string,
  earlier: DocumentData[],
): Refusal | undefined {
  const memberIds: string[] = group?.memberIds ?? [];
  if (!group || !memberIds.includes(caller)) return ["permission-denied", "not-member"];
  if (group.archivedAt) return ["failed-precondition", "archived"];
  if (!bill || bill.deletedAt) return ["not-found", "no-bill"];
  const payer = bill.paidBy;
  if (typeof payer !== "string") return ["failed-precondition", "no-bill"];
  if (payer === caller) return ["invalid-argument", "own-bill"];
  if (!memberIds.includes(payer)) return ["failed-precondition", "payer-gone"];
  const share = shareOf(bill, new Set(memberIds), caller);
  if (!share) return ["failed-precondition", "no-share"];
  if (earlier.some((duel) => duel.status === "open")) return ["already-exists", "open"];
  if (earlier.some((duel) => duel.challengerId === caller)) return ["already-exists", "already"];
  return undefined;
}

export interface Sealed {
  round: number;
  moves: Record<string, Move>;
}

export interface DuelState {
  challengerId: string;
  defenderId: string;
  round: number;
  revealed: { round: number; challenger: Move; defender: Move }[];
}

/** The duel's next state once `sealed` holds this round's moves. */
export type Outcome =
  | { kind: "waiting"; moved: string[] }
  | { kind: "nextRound"; round: number; revealed: DuelState["revealed"] }
  | { kind: "decided"; result: Result; revealed: DuelState["revealed"] };

export function afterMoves(duel: DuelState, sealed: Sealed): Outcome {
  const challenger = sealed.moves[duel.challengerId];
  const defender = sealed.moves[duel.defenderId];
  if (!challenger || !defender) return { kind: "waiting", moved: Object.keys(sealed.moves).sort() };
  const revealed = [...duel.revealed, { round: duel.round, challenger, defender }];
  const winner = roundWinner(challenger, defender);
  if (winner) return { kind: "decided", result: winner, revealed };
  if (duel.round >= maxRounds) return { kind: "decided", result: "draw", revealed };
  return { kind: "nextRound", round: duel.round + 1, revealed };
}

/**
 * A round nobody finished in time: whoever moved wins, as the other didn't show up; if
 * neither did, it's a hung jury.
 */
export function lapsedResult(duel: DuelState, moved: readonly string[]): Result {
  const challenger = moved.includes(duel.challengerId);
  const defender = moved.includes(duel.defenderId);
  if (challenger === defender) return "draw";
  return challenger ? "challenger" : "defender";
}

/** The squabble lists' line for a verdict (docs/specs/games.md, "In the chat"). */
export function verdictActivity(duelId: string, duel: DocumentData, result: Result): Record<string, unknown> {
  const kind = { challenger: "objectionSustained", defender: "objectionOverruled", draw: "objectionHung" }[result];
  const by = result === "defender" ? duel.defenderId : duel.challengerId;
  return { kind, by, id: duelId, text: duel.billTitle ?? "" };
}

function refuse(code: functions.https.FunctionsErrorCode, message: string): never {
  throw new functions.https.HttpsError(code, message);
}

function sealedRef(duel: FirebaseFirestore.DocumentReference): FirebaseFirestore.DocumentReference {
  return duel.collection("sealed").doc("moves");
}

function stateOf(data: DocumentData): DuelState {
  return {
    challengerId: data.challengerId,
    defenderId: data.defenderId,
    round: typeof data.round === "number" ? data.round : 1,
    revealed: Array.isArray(data.revealed) ? data.revealed : [],
  };
}

/** Writes a verdict into the transaction: the duel, the lists' line, and the sealed moves gone. */
function decide(
  transaction: FirebaseFirestore.Transaction,
  group: FirebaseFirestore.DocumentReference,
  duel: FirebaseFirestore.DocumentSnapshot,
  result: Result,
  revealed: DuelState["revealed"],
): void {
  const data = duel.data() ?? {};
  transaction.update(duel.ref, { status: "decided", result, revealed, moved: [], decidedAt: FieldValue.serverTimestamp() });
  transaction.delete(sealedRef(duel.ref));
  transaction.update(group, { lastActivity: verdictActivity(duel.id, data, result), updatedAt: FieldValue.serverTimestamp() });
}

function cancel(transaction: FirebaseFirestore.Transaction, duel: FirebaseFirestore.DocumentReference, reason: "billDeleted" | "playerGone"): void {
  transaction.update(duel, { status: "cancelled", cancelReason: reason, moved: [], decidedAt: FieldValue.serverTimestamp() });
  transaction.delete(sealedRef(duel));
}

/** Why an open duel can't go on, if it can't: its bill or one of its players has gone. */
function cancelReason(group: DocumentData | undefined, bill: DocumentData | undefined, duel: DocumentData): "billDeleted" | "playerGone" | undefined {
  if (!bill || bill.deletedAt) return "billDeleted";
  const memberIds: string[] = group?.memberIds ?? [];
  if (!memberIds.includes(duel.challengerId) || !memberIds.includes(duel.defenderId)) return "playerGone";
  return undefined;
}

/** `{ groupId, billId, move }`: objects to the bill with the first move. Returns `{ duelId }`. */
export const objectToBill = callable.onCall(async (data, context) => {
  const caller = requireUid(context);
  const groupId = requireString(data?.groupId, "groupId");
  const billId = requireString(data?.billId, "billId");
  const move = data?.move;
  if (!isMove(move)) refuse("invalid-argument", "move");
  const db = getFirestore();
  const group = db.doc(`groups/${groupId}`);
  const duel = group.collection("duels").doc();
  await db.runTransaction(async (transaction) => {
    const [groupSnapshot, billSnapshot, earlier] = await Promise.all([
      transaction.get(group),
      transaction.get(group.collection("bills").doc(billId)),
      transaction.get(group.collection("duels").where("billId", "==", billId)),
    ]);
    const bill = billSnapshot.data();
    const refusal = objectionRefusal(groupSnapshot.data(), bill, caller, earlier.docs.map((doc) => doc.data()));
    if (refusal) refuse(...refusal);
    const title = typeof bill?.title === "string" ? bill.title.slice(0, 120) : "";
    transaction.set(duel, {
      kind: "objection",
      billId,
      billTitle: title,
      challengerId: caller,
      defenderId: bill?.paidBy,
      status: "open",
      round: 1,
      moved: [caller],
      revealed: [],
      createdAt: FieldValue.serverTimestamp(),
      expiresAt: Timestamp.fromMillis(Date.now() + answerWindowMs),
      reactions: {},
    });
    transaction.set(sealedRef(duel), { round: 1, moves: { [caller]: move } });
    transaction.update(group, {
      lastActivity: { kind: "objectionRaised", by: caller, id: duel.id, text: title },
      updatedAt: FieldValue.serverTimestamp(),
    });
  });
  return { duelId: duel.id };
});

/**
 * `{ groupId, duelId, move }`: a player's move in the current round. Returns `{ status }`: the
 * duel's, which is `cancelled` when its bill or a player has gone meanwhile.
 */
export const playDuelMove = callable.onCall(async (data, context) => {
  const caller = requireUid(context);
  const groupId = requireString(data?.groupId, "groupId");
  const duelId = requireString(data?.duelId, "duelId");
  const move = data?.move;
  if (!isMove(move)) refuse("invalid-argument", "move");
  const db = getFirestore();
  const group = db.doc(`groups/${groupId}`);
  const duelRef = group.collection("duels").doc(duelId);
  const status = await db.runTransaction(async (transaction) => {
    const [groupSnapshot, duel, sealedSnapshot] = await Promise.all([
      transaction.get(group),
      transaction.get(duelRef),
      transaction.get(sealedRef(duelRef)),
    ]);
    const duelData = duel.data();
    if (!duelData) refuse("not-found", "no-duel");
    if (caller !== duelData.challengerId && caller !== duelData.defenderId) refuse("permission-denied", "not-player");
    if (duelData.status !== "open") refuse("failed-precondition", "not-open");
    const billSnapshot = await transaction.get(group.collection("bills").doc(duelData.billId));
    const reason = cancelReason(groupSnapshot.data(), billSnapshot.data(), duelData);
    if (reason) {
      cancel(transaction, duelRef, reason);
      return "cancelled";
    }
    const state = stateOf(duelData);
    const stored = sealedSnapshot.data();
    const sealed: Sealed = stored?.round === state.round ? { round: state.round, moves: { ...stored.moves } } : { round: state.round, moves: {} };
    if (sealed.moves[caller]) refuse("failed-precondition", "moved");
    sealed.moves[caller] = move;
    const outcome = afterMoves(state, sealed);
    switch (outcome.kind) {
      case "waiting":
        transaction.set(sealedRef(duelRef), sealed);
        transaction.update(duelRef, { moved: outcome.moved });
        return "open";
      case "nextRound":
        transaction.delete(sealedRef(duelRef));
        transaction.update(duelRef, {
          round: outcome.round,
          revealed: outcome.revealed,
          moved: [],
          expiresAt: Timestamp.fromMillis(Date.now() + answerWindowMs),
        });
        return "open";
      case "decided":
        decide(transaction, group, duel, outcome.result, outcome.revealed);
        return "decided";
    }
  });
  return { status };
});

/** `{ groupId, duelId }`: the payer won't play. Nobody wins. */
export const declineDuel = callable.onCall(async (data, context) => {
  return endWithoutVerdict(data, context, "declined");
});

/** `{ groupId, duelId }`: the challenger takes it back, before the payer has answered. */
export const withdrawObjection = callable.onCall(async (data, context) => {
  return endWithoutVerdict(data, context, "withdrawn");
});

async function endWithoutVerdict(data: { groupId?: unknown; duelId?: unknown } | undefined, context: functions.https.CallableContext, status: "declined" | "withdrawn") {
  const caller = requireUid(context);
  const groupId = requireString(data?.groupId, "groupId");
  const duelId = requireString(data?.duelId, "duelId");
  const db = getFirestore();
  const duelRef = db.doc(`groups/${groupId}/duels/${duelId}`);
  await db.runTransaction(async (transaction) => {
    const duelData = (await transaction.get(duelRef)).data();
    if (!duelData) refuse("not-found", "no-duel");
    if (duelData.status !== "open") refuse("failed-precondition", "not-open");
    if (status === "declined") {
      if (caller !== duelData.defenderId) refuse("permission-denied", "not-defender");
      // Once they've played a round, it's too late to back out.
      if (duelData.round > 1 || (duelData.moved ?? []).includes(caller)) refuse("failed-precondition", "answered");
    } else {
      if (caller !== duelData.challengerId) refuse("permission-denied", "not-challenger");
      if (duelData.round > 1 || (duelData.moved ?? []).includes(duelData.defenderId)) refuse("failed-precondition", "answered");
    }
    transaction.update(duelRef, { status, moved: [], decidedAt: FieldValue.serverTimestamp() });
    transaction.delete(sealedRef(duelRef));
  });
  return { status };
}

/**
 * Every hour: open duels whose round ran out. Whoever moved in it wins; neither, a hung jury.
 * One whose bill or player has gone is cancelled instead. Needs the (status, expiresAt)
 * collection-group index in firestore.indexes.json.
 */
export const lapseDuels = functions
  .runWith({ serviceAccount })
  .pubsub.schedule("15 * * * *")
  .timeZone("Europe/Berlin")
  .onRun(async () => {
    const db = getFirestore();
    const due = await db.collectionGroup("duels").where("status", "==", "open").where("expiresAt", "<=", Timestamp.now()).get();
    for (const found of due.docs) {
      const group = found.ref.parent.parent;
      if (!group) continue;
      await db.runTransaction(async (transaction) => {
        const [groupSnapshot, duel] = await Promise.all([transaction.get(group), transaction.get(found.ref)]);
        const duelData = duel.data();
        if (!duelData || duelData.status !== "open" || duelData.expiresAt.toMillis() > Date.now()) return;
        const billSnapshot = await transaction.get(group.collection("bills").doc(duelData.billId));
        const reason = cancelReason(groupSnapshot.data(), billSnapshot.data(), duelData);
        if (reason) {
          cancel(transaction, found.ref, reason);
          return;
        }
        const state = stateOf(duelData);
        decide(transaction, group, duel, lapsedResult(state, duelData.moved ?? []), state.revealed);
        transaction.update(found.ref, { lapsed: true });
      });
    }
    functions.logger.info("Lapsed duels", { count: due.size });
  });

/** An account being deleted: its open duels in the group are cancelled, sealed moves and all. */
export async function cancelDuelsOf(group: FirebaseFirestore.DocumentReference, uid: string): Promise<void> {
  const open = await group.collection("duels").where("status", "==", "open").get();
  const writer = getFirestore().bulkWriter();
  for (const duel of open.docs) {
    if (duel.get("challengerId") !== uid && duel.get("defenderId") !== uid) continue;
    writer.update(duel.ref, { status: "cancelled", cancelReason: "playerGone", moved: [], decidedAt: FieldValue.serverTimestamp() });
    writer.delete(sealedRef(duel.ref));
  }
  await writer.close();
}
