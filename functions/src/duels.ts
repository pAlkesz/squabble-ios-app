import { type DocumentData, FieldValue, getFirestore, Timestamp } from "firebase-admin/firestore";
import * as functions from "firebase-functions/v1";
import { claimedSplit, hasClaims } from "./claims";
import { callable, requireString, requireUid, serviceAccount } from "./common";

// Objection! (docs/specs/games.md): a member with a share in a bill challenges its payer to a
// three-question trivia quiz, each player in their own time. The questions, their answers and
// both players' answers sit in groups/{gid}/duels/{id}/sealed/quiz, which no rule lets anyone
// read, until the verdict; only these functions write duels. The bill never changes.

export type Result = "challenger" | "defender" | "draw";
export type Language = "en" | "hu";

export const questionsPerDuel = 3;
/** How long a question can be answered for, once it's been asked. */
export const questionTimeMs = 20_000;
/** Allowance for the network on top of `questionTimeMs`. */
export const graceMs = 3_000;
/** How long both players have, from the objection, to finish their quizzes. */
export const duelWindowMs = 48 * 60 * 60 * 1000;
/** Total times closer than this are a tie. */
export const tieMs = 100;
/** How many recent questions a player won't be asked again. */
export const seenLimit = 100;

/** A question as stored in `trivia/{id}` and copied into a duel. */
export interface Question {
  id: string;
  correct: number;
  en: { question: string; choices: string[] };
  hu: { question: string; choices: string[] };
}

/** One question asked of a player: when the server sent it, and their answer once it's in. */
export interface Asked {
  sentAt: number;
  answeredAt?: number;
  choice?: number | null;
}

export interface Sealed {
  questions: Question[];
  answers: Record<string, Asked[]>;
}

export interface Score {
  correct: number;
  ms: number;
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

/** Rock-paper-scissors duels from before trivia are ignored: they lapse on their own. */
export function isTrivia(duel: DocumentData): boolean {
  return duel.game === "trivia";
}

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
  const trivia = earlier.filter(isTrivia);
  if (trivia.some((duel) => duel.status === "open")) return ["already-exists", "open"];
  if (trivia.some((duel) => duel.challengerId === caller)) return ["already-exists", "already"];
  return undefined;
}

/**
 * Three question ids for a duel, at random: ones neither player has seen first, then any others
 * if there aren't enough. `random` returns [0, 1).
 */
export function pickQuestions(ids: readonly string[], seen: ReadonlySet<string>, random: () => number = Math.random): string[] {
  const shuffled = (list: string[]) => {
    const copy = [...list];
    for (let i = copy.length - 1; i > 0; i--) {
      const j = Math.floor(random() * (i + 1));
      [copy[i], copy[j]] = [copy[j], copy[i]];
    }
    return copy;
  };
  const unique = [...new Set(ids)];
  const fresh = shuffled(unique.filter((id) => !seen.has(id)));
  const stale = shuffled(unique.filter((id) => seen.has(id)));
  return [...fresh, ...stale].slice(0, questionsPerDuel);
}

/** A player's seen list with `added` on the end, keeping the latest `seenLimit`. */
export function withSeen(seen: readonly string[], added: readonly string[]): string[] {
  const kept = seen.filter((id) => !added.includes(id));
  return [...kept, ...added].slice(-seenLimit);
}

/** A question sent `asked.sentAt` that can no longer be answered at `now`. */
export function hasRunOut(asked: Asked, now: number): boolean {
  return asked.answeredAt === undefined && now > asked.sentAt + questionTimeMs + graceMs;
}

/** `answers` with every question that ran out marked as unanswered (no choice, the full time). */
export function settled(answers: readonly Asked[], now: number): Asked[] {
  return answers.map((asked) => (hasRunOut(asked, now) ? { ...asked, answeredAt: asked.sentAt + questionTimeMs, choice: null } : asked));
}

/** All three questions asked and answered (or run out). */
export function isFinished(answers: readonly Asked[], now: number): boolean {
  const done = settled(answers, now);
  return done.length === questionsPerDuel && done.every((asked) => asked.answeredAt !== undefined);
}

function isRight(asked: Asked | undefined, question: Question): boolean {
  if (!asked || asked.answeredAt === undefined || asked.choice === null || asked.choice === undefined) return false;
  return asked.answeredAt - asked.sentAt <= questionTimeMs + graceMs && asked.choice === question.correct;
}

function timeOf(asked: Asked | undefined): number {
  if (!asked || asked.answeredAt === undefined) return questionTimeMs;
  return Math.min(Math.max(asked.answeredAt - asked.sentAt, 0), questionTimeMs);
}

/** Right answers, and the time taken over all three; one never asked or answered is wrong and takes the full time. */
export function scoreOf(answers: readonly Asked[], questions: readonly Question[], now: number): Score {
  const done = settled(answers, now);
  let correct = 0;
  let ms = 0;
  questions.forEach((question, index) => {
    if (isRight(done[index], question)) correct += 1;
    ms += timeOf(done[index]);
  });
  return { correct, ms };
}

/** More right answers wins; then the faster total; nothing right, or a dead heat, is a hung jury. */
export function verdict(challenger: Score, defender: Score): Result {
  if (challenger.correct !== defender.correct) return challenger.correct > defender.correct ? "challenger" : "defender";
  if (challenger.correct === 0) return "draw";
  if (Math.abs(challenger.ms - defender.ms) < tieMs) return "draw";
  return challenger.ms < defender.ms ? "challenger" : "defender";
}

/** A duel whose 48 hours ran out: a payer who never started loses; otherwise it's scored as it stands. */
export function lapsedVerdict(duel: DocumentData, sealed: Sealed, now: number): Result {
  const defenderAnswers = sealed.answers[duel.defenderId] ?? [];
  if (defenderAnswers.length === 0) return "challenger";
  return verdict(
    scoreOf(sealed.answers[duel.challengerId] ?? [], sealed.questions, now),
    scoreOf(defenderAnswers, sealed.questions, now),
  );
}

/** What the duel shows once decided: the questions, each player's answers and scores. */
export function revealedOf(duel: DocumentData, sealed: Sealed, now: number): Record<string, unknown> {
  const players: string[] = [duel.challengerId, duel.defenderId];
  const answers: Record<string, unknown> = {};
  const scores: Record<string, Score> = {};
  for (const uid of players) {
    const done = settled(sealed.answers[uid] ?? [], now);
    answers[uid] = sealed.questions.map((question, index) => {
      const asked = done[index];
      return { choice: typeof asked?.choice === "number" ? asked.choice : null, correct: isRight(asked, question), ms: timeOf(asked) };
    });
    scores[uid] = scoreOf(sealed.answers[uid] ?? [], sealed.questions, now);
  }
  return {
    questions: sealed.questions.map((question) => ({ id: question.id, correct: question.correct, en: question.en, hu: question.hu })),
    answers,
    scores,
  };
}

/** The squabble lists' line for a verdict (docs/specs/games.md). */
export function verdictActivity(duelId: string, duel: DocumentData, result: Result): Record<string, unknown> {
  const kind = { challenger: "objectionSustained", defender: "objectionOverruled", draw: "objectionHung" }[result];
  const by = result === "defender" ? duel.defenderId : duel.challengerId;
  return { kind, by, id: duelId, text: duel.billTitle ?? "" };
}

/** What a player is sent: one question in their language, and how long they have left. */
export function questionPayload(sealed: Sealed, index: number, language: Language, sentAt: number, now: number): Record<string, unknown> {
  const question = sealed.questions[index];
  const text = question[language] ?? question.en;
  return {
    index,
    count: questionsPerDuel,
    question: text.question,
    choices: text.choices,
    timeLimitMs: questionTimeMs,
    remainingMs: Math.max(questionTimeMs - (now - sentAt), 0),
  };
}

/** A stored question, or nil when it isn't a usable one. */
export function questionFrom(id: string, data: DocumentData | undefined): Question | null {
  if (!data || !Number.isInteger(data.correct) || data.correct < 0 || data.correct > 3) return null;
  const side = (value: unknown) => {
    const entry = value as { question?: unknown; choices?: unknown } | undefined;
    if (typeof entry?.question !== "string" || !Array.isArray(entry.choices) || entry.choices.length !== 4) return null;
    if (!entry.choices.every((choice) => typeof choice === "string")) return null;
    return { question: entry.question, choices: entry.choices as string[] };
  };
  const en = side(data.en);
  const hu = side(data.hu);
  if (!en || !hu) return null;
  return { id, correct: data.correct, en, hu };
}

function refuse(code: functions.https.FunctionsErrorCode, message: string): never {
  throw new functions.https.HttpsError(code, message);
}

function language(value: unknown): Language {
  return value === "hu" ? "hu" : "en";
}

function sealedRef(duel: FirebaseFirestore.DocumentReference): FirebaseFirestore.DocumentReference {
  return duel.collection("sealed").doc("quiz");
}

function sealedFrom(data: DocumentData | undefined): Sealed | null {
  if (!data || !Array.isArray(data.questions) || data.questions.length !== questionsPerDuel) return null;
  return { questions: data.questions as Question[], answers: (data.answers ?? {}) as Record<string, Asked[]> };
}

function seenRef(uid: string): FirebaseFirestore.DocumentReference {
  return getFirestore().doc(`users/${uid}/trivia/seen`);
}

/** Writes a verdict into the transaction: the duel, the lists' line, and the sealed quiz gone. */
function decide(
  transaction: FirebaseFirestore.Transaction,
  group: FirebaseFirestore.DocumentReference,
  duel: FirebaseFirestore.DocumentSnapshot,
  sealed: Sealed,
  result: Result,
  now: number,
  lapsed = false,
): void {
  const data = duel.data() ?? {};
  const update: Record<string, unknown> = {
    status: "decided",
    result,
    revealed: revealedOf(data, sealed, now),
    decidedAt: FieldValue.serverTimestamp(),
  };
  if (lapsed) update.lapsed = true;
  transaction.update(duel.ref, update);
  transaction.delete(sealedRef(duel.ref));
  transaction.update(group, { lastActivity: verdictActivity(duel.id, data, result), updatedAt: FieldValue.serverTimestamp() });
}

function cancel(transaction: FirebaseFirestore.Transaction, duel: FirebaseFirestore.DocumentReference, reason: "billDeleted" | "playerGone"): void {
  transaction.update(duel, { status: "cancelled", cancelReason: reason, decidedAt: FieldValue.serverTimestamp() });
  transaction.delete(sealedRef(duel));
  transaction.delete(duel.collection("sealed").doc("moves"));
}

/** Why an open duel can't go on, if it can't: its bill or one of its players has gone. */
function cancelReason(group: DocumentData | undefined, bill: DocumentData | undefined, duel: DocumentData): "billDeleted" | "playerGone" | undefined {
  if (!bill || bill.deletedAt) return "billDeleted";
  const memberIds: string[] = group?.memberIds ?? [];
  if (!memberIds.includes(duel.challengerId) || !memberIds.includes(duel.defenderId)) return "playerGone";
  return undefined;
}

function nameOf(group: DocumentData | undefined, uid: string): string {
  const name = group?.members?.[uid]?.displayName;
  return typeof name === "string" ? name : "";
}

/**
 * `{ groupId, billId, language }`: objects to the bill and asks the challenger the first
 * question. Returns `{ duelId, question }`.
 */
export const objectToBill = callable.onCall(async (data, context) => {
  const caller = requireUid(context);
  const groupId = requireString(data?.groupId, "groupId");
  const billId = requireString(data?.billId, "billId");
  const lang = language(data?.language);
  const db = getFirestore();
  const group = db.doc(`groups/${groupId}`);
  const duel = group.collection("duels").doc();
  const line = group.collection("messages").doc();
  const question = await db.runTransaction(async (transaction) => {
    const [groupSnapshot, billSnapshot, earlier, index] = await Promise.all([
      transaction.get(group),
      transaction.get(group.collection("bills").doc(billId)),
      transaction.get(group.collection("duels").where("billId", "==", billId)),
      transaction.get(db.doc("triviaMeta/index")),
    ]);
    const groupData = groupSnapshot.data();
    const bill = billSnapshot.data();
    const refusal = objectionRefusal(groupData, bill, caller, earlier.docs.map((doc) => doc.data()));
    if (refusal) refuse(...refusal);
    const defender: string = bill?.paidBy;
    const [challengerSeen, defenderSeen] = await Promise.all([transaction.get(seenRef(caller)), transaction.get(seenRef(defender))]);
    const seenLists = [challengerSeen, defenderSeen].map((snapshot) => (Array.isArray(snapshot.get("ids")) ? (snapshot.get("ids") as string[]) : []));
    const ids = pickQuestions(Array.isArray(index.get("ids")) ? index.get("ids") : [], new Set(seenLists.flat()));
    const snapshots = await Promise.all(ids.map((id) => transaction.get(db.doc(`trivia/${id}`))));
    const questions = snapshots.map((snapshot) => questionFrom(snapshot.id, snapshot.data())).filter((found): found is Question => found !== null);
    if (questions.length < questionsPerDuel) refuse("failed-precondition", "no-questions");

    const now = Date.now();
    const title = typeof bill?.title === "string" ? bill.title.slice(0, 120) : "";
    const sealed: Sealed = { questions, answers: { [caller]: [{ sentAt: now }] } };
    transaction.set(duel, {
      kind: "objection",
      game: "trivia",
      billId,
      billTitle: title,
      challengerId: caller,
      defenderId: defender,
      playerIds: [caller, defender],
      status: "open",
      progress: { [caller]: 1, [defender]: 0 },
      seenBy: [],
      createdAt: FieldValue.serverTimestamp(),
      expiresAt: Timestamp.fromMillis(now + duelWindowMs),
      reactions: {},
    });
    transaction.set(sealedRef(duel), sealed);
    transaction.set(seenRef(caller), { ids: withSeen(seenLists[0], ids) });
    transaction.set(seenRef(defender), { ids: withSeen(seenLists[1], ids) });
    transaction.set(line, {
      kind: "event",
      event: "objection",
      authorId: caller,
      subjectId: defender,
      subjectName: nameOf(groupData, defender),
      duelId: duel.id,
      createdAt: FieldValue.serverTimestamp(),
      reactions: {},
    });
    transaction.update(group, {
      lastActivity: { kind: "objectionRaised", by: caller, id: duel.id, text: title },
      updatedAt: FieldValue.serverTimestamp(),
    });
    return questionPayload(sealed, 0, lang, now, now);
  });
  return { duelId: duel.id, question };
});

/** Reads an open duel for one of its players, cancelling it if its bill or a player has gone. */
async function openDuel(transaction: FirebaseFirestore.Transaction, group: FirebaseFirestore.DocumentReference, duelRef: FirebaseFirestore.DocumentReference, caller: string) {
  const [groupSnapshot, duel, sealedSnapshot] = await Promise.all([
    transaction.get(group),
    transaction.get(duelRef),
    transaction.get(sealedRef(duelRef)),
  ]);
  const duelData = duel.data();
  if (!duelData || !isTrivia(duelData)) refuse("not-found", "no-duel");
  if (caller !== duelData.challengerId && caller !== duelData.defenderId) refuse("permission-denied", "not-player");
  if (duelData.status !== "open") refuse("failed-precondition", "not-open");
  const billSnapshot = await transaction.get(group.collection("bills").doc(duelData.billId));
  const reason = cancelReason(groupSnapshot.data(), billSnapshot.data(), duelData);
  const sealed = sealedFrom(sealedSnapshot.data());
  if (!reason && !sealed) refuse("internal", "no-quiz");
  return { duel, duelData, sealed: sealed as Sealed, reason };
}

/**
 * Records a finished quiz, deciding the duel if the other player has finished too. Returns the
 * duel's status.
 */
function afterAnswers(
  transaction: FirebaseFirestore.Transaction,
  group: FirebaseFirestore.DocumentReference,
  duel: FirebaseFirestore.DocumentSnapshot,
  duelData: DocumentData,
  sealed: Sealed,
  caller: string,
  now: number,
): "open" | "decided" {
  const both = [duelData.challengerId, duelData.defenderId];
  const finished = both.every((uid) => isFinished(sealed.answers[uid] ?? [], now));
  if (finished) {
    const [challenger, defender] = both.map((uid) => scoreOf(sealed.answers[uid] ?? [], sealed.questions, now));
    decide(transaction, group, duel, sealed, verdict(challenger, defender), now);
    return "decided";
  }
  transaction.set(sealedRef(duel.ref), sealed);
  transaction.update(duel.ref, { [`progress.${caller}`]: (sealed.answers[caller] ?? []).length });
  return "open";
}

/**
 * `{ groupId, duelId, language }`: the caller's current question, or the next one, starting its
 * clock. A question already asked is sent again with the time it has left, never afresh.
 * Returns `{ status, question? }`; no question once the caller has answered all three.
 */
export const nextQuestion = callable.onCall(async (data, context) => {
  const caller = requireUid(context);
  const groupId = requireString(data?.groupId, "groupId");
  const duelId = requireString(data?.duelId, "duelId");
  const lang = language(data?.language);
  const db = getFirestore();
  const group = db.doc(`groups/${groupId}`);
  const duelRef = group.collection("duels").doc(duelId);
  return db.runTransaction(async (transaction) => {
    const { duel, duelData, sealed, reason } = await openDuel(transaction, group, duelRef, caller);
    if (reason) {
      cancel(transaction, duelRef, reason);
      return { status: "cancelled" };
    }
    const now = Date.now();
    const answers = settled(sealed.answers[caller] ?? [], now);
    const pending = answers.findIndex((asked) => asked.answeredAt === undefined);
    if (pending >= 0) {
      return { status: "open", question: questionPayload(sealed, pending, lang, answers[pending].sentAt, now) };
    }
    if (answers.length >= questionsPerDuel) {
      sealed.answers[caller] = answers;
      const status = afterAnswers(transaction, group, duel, duelData, sealed, caller, now);
      return { status };
    }
    answers.push({ sentAt: now });
    sealed.answers[caller] = answers;
    transaction.set(sealedRef(duelRef), sealed);
    transaction.update(duelRef, { [`progress.${caller}`]: answers.length });
    return { status: "open", question: questionPayload(sealed, answers.length - 1, lang, now, now) };
  });
});

/**
 * `{ groupId, duelId, choice }`: the caller's answer (0–3, or null for none) to their current question. Returns
 * `{ status, correct, correctChoice, ranOut, finished }`; `finished` once all three are answered.
 */
export const answerQuestion = callable.onCall(async (data, context) => {
  const caller = requireUid(context);
  const groupId = requireString(data?.groupId, "groupId");
  const duelId = requireString(data?.duelId, "duelId");
  // Null when the player's clock ran out on their phone: no answer, so wrong.
  const choice: number | null = data?.choice ?? null;
  if (choice !== null && (!Number.isInteger(choice) || choice < 0 || choice > 3)) refuse("invalid-argument", "choice");
  const db = getFirestore();
  const group = db.doc(`groups/${groupId}`);
  const duelRef = group.collection("duels").doc(duelId);
  return db.runTransaction(async (transaction) => {
    const { duel, duelData, sealed, reason } = await openDuel(transaction, group, duelRef, caller);
    if (reason) {
      cancel(transaction, duelRef, reason);
      return { status: "cancelled" };
    }
    const now = Date.now();
    const answers = [...(sealed.answers[caller] ?? [])];
    const index = answers.findIndex((asked) => asked.answeredAt === undefined);
    if (index < 0) refuse("failed-precondition", "no-question");
    const ranOut = now - answers[index].sentAt > questionTimeMs + graceMs;
    answers[index] = { ...answers[index], answeredAt: now, choice };
    sealed.answers[caller] = answers;
    const question = sealed.questions[index];
    const correct = isRight(answers[index], question);
    const finished = isFinished(answers, now);
    let status: "open" | "decided" = "open";
    if (finished) status = afterAnswers(transaction, group, duel, duelData, sealed, caller, now);
    else transaction.set(sealedRef(duelRef), sealed);
    return { status, correct, correctChoice: question.correct, ranOut, finished };
  });
});

/** `{ groupId, duelId }`: the payer won't play. Nobody wins. */
export const declineDuel = callable.onCall(async (data, context) => {
  return endWithoutVerdict(data, context, "declined");
});

/** `{ groupId, duelId }`: the challenger takes it back, before the payer has started. */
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
    const [duelSnapshot, sealedSnapshot] = await Promise.all([transaction.get(duelRef), transaction.get(sealedRef(duelRef))]);
    const duelData = duelSnapshot.data();
    if (!duelData || !isTrivia(duelData)) refuse("not-found", "no-duel");
    if (duelData.status !== "open") refuse("failed-precondition", "not-open");
    const expected = status === "declined" ? duelData.defenderId : duelData.challengerId;
    if (caller !== expected) refuse("permission-denied", status === "declined" ? "not-defender" : "not-challenger");
    const defenderAnswers = sealedFrom(sealedSnapshot.data())?.answers[duelData.defenderId] ?? [];
    // Once the payer has seen a question, it's a duel.
    if (defenderAnswers.length > 0) refuse("failed-precondition", "answered");
    transaction.update(duelRef, { status, decidedAt: FieldValue.serverTimestamp() });
    transaction.delete(sealedRef(duelRef));
  });
  return { status };
}

/**
 * Every hour: open duels whose 48 hours ran out, decided on what's there (a payer who never
 * started loses). One whose bill or player has gone is cancelled instead, and so is any
 * rock-paper-scissors duel left from before trivia. Needs the (status, expiresAt)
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
        const [groupSnapshot, duel, sealedSnapshot] = await Promise.all([
          transaction.get(group),
          transaction.get(found.ref),
          transaction.get(sealedRef(found.ref)),
        ]);
        const duelData = duel.data();
        if (!duelData || duelData.status !== "open" || duelData.expiresAt.toMillis() > Date.now()) return;
        const billSnapshot = await transaction.get(group.collection("bills").doc(duelData.billId));
        const sealed = sealedFrom(sealedSnapshot.data());
        const reason = cancelReason(groupSnapshot.data(), billSnapshot.data(), duelData);
        if (reason || !isTrivia(duelData) || !sealed) {
          cancel(transaction, found.ref, reason ?? "playerGone");
          return;
        }
        const now = Date.now();
        decide(transaction, group, duel, sealed, lapsedVerdict(duelData, sealed, now), now, true);
      });
    }
    functions.logger.info("Lapsed duels", { count: due.size });
  });

/** An account being deleted: its open duels in the group are cancelled, sealed quizzes and all. */
export async function cancelDuelsOf(group: FirebaseFirestore.DocumentReference, uid: string): Promise<void> {
  const open = await group.collection("duels").where("status", "==", "open").get();
  const writer = getFirestore().bulkWriter();
  for (const duel of open.docs) {
    if (duel.get("challengerId") !== uid && duel.get("defenderId") !== uid) continue;
    writer.update(duel.ref, { status: "cancelled", cancelReason: "playerGone", decidedAt: FieldValue.serverTimestamp() });
    writer.delete(sealedRef(duel.ref));
    writer.delete(duel.ref.collection("sealed").doc("moves"));
  }
  await writer.close();
}
