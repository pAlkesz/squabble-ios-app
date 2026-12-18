import assert from "node:assert/strict";
import { createRequire } from "node:module";
import { test } from "node:test";

const require = createRequire(import.meta.url);
const {
  isFinished, lapsedVerdict, objectionRefusal, pickQuestions, questionFrom, questionPayload, revealedOf,
  scoreOf, settled, shareOf, verdict, verdictActivity, withSeen,
} = require("../lib/duels.js");

const group = { memberIds: ["anna", "bela", "cili"] };
const bill = { paidBy: "anna", totalMinor: 3000, shares: { anna: 1000, bela: 2000 } };

test("someone with a share objects to the payer", () => {
  assert.equal(objectionRefusal(group, bill, "bela", []), undefined);
});

test("nobody objects without a share, or to their own bill", () => {
  assert.deepEqual(objectionRefusal(group, bill, "cili", []), ["failed-precondition", "no-share"]);
  assert.deepEqual(objectionRefusal(group, bill, "anna", []), ["invalid-argument", "own-bill"]);
  assert.deepEqual(objectionRefusal(group, bill, "zoli", []), ["permission-denied", "not-member"]);
});

test("no objection to a deleted bill, in an archive, or once the payer has left", () => {
  assert.deepEqual(objectionRefusal(group, { ...bill, deletedAt: new Date() }, "bela", []), ["not-found", "no-bill"]);
  assert.deepEqual(objectionRefusal({ ...group, archivedAt: new Date() }, bill, "bela", []), ["failed-precondition", "archived"]);
  assert.deepEqual(objectionRefusal({ memberIds: ["bela", "cili"] }, bill, "bela", []), ["failed-precondition", "payer-gone"]);
});

test("one open objection per bill, and once per member; old rock-paper-scissors duels don't count", () => {
  const trivia = { game: "trivia" };
  assert.deepEqual(objectionRefusal(group, bill, "bela", [{ ...trivia, status: "open", challengerId: "cili" }]), ["already-exists", "open"]);
  assert.deepEqual(objectionRefusal(group, bill, "bela", [{ ...trivia, status: "decided", challengerId: "bela" }]), ["already-exists", "already"]);
  assert.equal(objectionRefusal(group, bill, "bela", [{ status: "open", challengerId: "bela" }]), undefined);
});

test("on an open bill the share is what the claims give", () => {
  const open = {
    paidBy: "anna", totalMinor: 1000, open: true,
    items: [{ id: "a", amountMinor: 600 }, { id: "b", amountMinor: 400 }],
    claims: { cili: ["b"] },
  };
  assert.equal(shareOf(open, new Set(group.memberIds), "cili"), 400);
  assert.equal(shareOf(open, new Set(group.memberIds), "bela"), 0);
  assert.deepEqual(objectionRefusal(group, open, "cili", []), undefined);
});

test("questions neither player has seen come first", () => {
  const picked = pickQuestions(["a", "b", "c", "d", "e"], new Set(["a", "b"]));
  assert.deepEqual([...picked].sort(), ["c", "d", "e"]);
  const fill = pickQuestions(["a", "b", "c", "d"], new Set(["a", "b", "c"]));
  assert.equal(fill.length, 3);
  assert.ok(fill.includes("d"));
  assert.equal(pickQuestions(["a", "a", "b"], new Set()).length, 2);
});

test("the seen list keeps the latest hundred", () => {
  const long = Array.from({ length: 100 }, (_, i) => `q${i}`);
  const next = withSeen(long, ["x", "q5"]);
  assert.equal(next.length, 100);
  assert.deepEqual(next.slice(-2), ["x", "q5"]);
  assert.ok(!next.includes("q0"));
});

const question = (id, correct) => ({ id, correct, en: { question: id, choices: ["a", "b", "c", "d"] }, hu: { question: `${id} hu`, choices: ["á", "b", "c", "d"] } });
const questions = [question("q1", 0), question("q2", 1), question("q3", 2)];
const at = (sentAt, ms, choice) => ({ sentAt, answeredAt: sentAt + ms, choice });

test("a score counts right answers and the time over all three", () => {
  assert.deepEqual(scoreOf([at(0, 5000, 0), at(0, 4000, 3), at(0, 1000, 2)], questions, 100_000), { correct: 2, ms: 10_000 });
});

test("an answer past the clock and grace is wrong, and takes the full time", () => {
  assert.deepEqual(scoreOf([at(0, 23_001, 0), at(0, 1000, 1), at(0, 1000, 2)], questions, 100_000), { correct: 2, ms: 22_000 });
  assert.deepEqual(scoreOf([at(0, 22_000, 0), at(0, 1000, 1), at(0, 1000, 2)], questions, 100_000), { correct: 3, ms: 22_000 });
});

test("no answer is a wrong answer", () => {
  assert.deepEqual(scoreOf([at(0, 20_000, null), at(0, 1000, 1), at(0, 1000, 2)], questions, 100_000), { correct: 2, ms: 22_000 });
});

test("questions never answered or never asked are wrong and take the full time", () => {
  assert.deepEqual(scoreOf([at(0, 1000, 0), { sentAt: 0 }], questions, 100_000), { correct: 1, ms: 41_000 });
  assert.deepEqual(settled([{ sentAt: 0 }], 10_000), [{ sentAt: 0 }]);
  assert.deepEqual(settled([{ sentAt: 0 }], 30_000), [{ sentAt: 0, answeredAt: 20_000, choice: null }]);
});

test("a quiz is finished with three answers, counting ones that ran out", () => {
  assert.equal(isFinished([at(0, 1, 0), at(0, 1, 0)], 0), false);
  assert.equal(isFinished([at(0, 1, 0), at(0, 1, 0), { sentAt: 0 }], 10_000), false);
  assert.equal(isFinished([at(0, 1, 0), at(0, 1, 0), { sentAt: 0 }], 30_000), true);
});

test("more right answers wins, then the faster total, else a hung jury", () => {
  assert.equal(verdict({ correct: 2, ms: 50_000 }, { correct: 1, ms: 3000 }), "challenger");
  assert.equal(verdict({ correct: 1, ms: 3000 }, { correct: 2, ms: 50_000 }), "defender");
  assert.equal(verdict({ correct: 2, ms: 9000 }, { correct: 2, ms: 9500 }), "challenger");
  assert.equal(verdict({ correct: 2, ms: 9000 }, { correct: 2, ms: 9050 }), "draw");
  assert.equal(verdict({ correct: 0, ms: 1000 }, { correct: 0, ms: 60_000 }), "draw");
});

test("a lapsed duel goes against a payer who never started", () => {
  const duel = { challengerId: "bela", defenderId: "anna" };
  assert.equal(lapsedVerdict(duel, { questions, answers: { bela: [{ sentAt: 0 }] } }, 1e9), "challenger");
  const both = { questions, answers: { bela: [at(0, 1000, 3)], anna: [at(0, 1000, 0)] } };
  assert.equal(lapsedVerdict(duel, both, 1e9), "defender");
});

test("the verdict reveals the questions and both players' answers", () => {
  const duel = { challengerId: "bela", defenderId: "anna" };
  const revealed = revealedOf(duel, { questions, answers: { bela: [at(0, 1000, 0)], anna: [] } }, 1e9);
  assert.deepEqual(revealed.questions[0], { id: "q1", correct: 0, en: questions[0].en, hu: questions[0].hu });
  assert.deepEqual(revealed.answers.bela[0], { choice: 0, correct: true, ms: 1000 });
  assert.deepEqual(revealed.answers.bela[1], { choice: null, correct: false, ms: 20_000 });
  assert.deepEqual(revealed.scores.anna, { correct: 0, ms: 60_000 });
});

test("a question goes out in the player's language with the time it has left", () => {
  const payload = questionPayload({ questions, answers: {} }, 1, "hu", 1000, 6000);
  assert.deepEqual(payload, { index: 1, count: 3, question: "q2 hu", choices: ["á", "b", "c", "d"], timeLimitMs: 20_000, remainingMs: 15_000 });
});

test("only complete questions in both languages are used", () => {
  assert.deepEqual(questionFrom("q1", questions[0]), questions[0]);
  assert.equal(questionFrom("q", { ...questions[0], correct: 4 }), null);
  assert.equal(questionFrom("q", { ...questions[0], hu: { question: "x", choices: ["a"] } }), null);
});

test("the lists credit the winner", () => {
  const data = { challengerId: "bela", defenderId: "anna", billTitle: "Pizza" };
  assert.deepEqual(verdictActivity("d", data, "defender"), { kind: "objectionOverruled", by: "anna", id: "d", text: "Pizza" });
  assert.deepEqual(verdictActivity("d", data, "challenger"), { kind: "objectionSustained", by: "bela", id: "d", text: "Pizza" });
  assert.deepEqual(verdictActivity("d", data, "draw"), { kind: "objectionHung", by: "bela", id: "d", text: "Pizza" });
});
