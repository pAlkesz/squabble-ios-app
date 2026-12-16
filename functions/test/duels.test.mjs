import assert from "node:assert/strict";
import { createRequire } from "node:module";
import { test } from "node:test";

const require = createRequire(import.meta.url);
const { afterMoves, lapsedResult, objectionRefusal, roundWinner, shareOf, verdictActivity } = require("../lib/duels.js");

const group = { memberIds: ["anna", "bela", "cili"] };
const bill = { paidBy: "anna", totalMinor: 3000, shares: { anna: 1000, bela: 2000 } };

test("rock beats scissors, scissors paper, paper rock", () => {
  assert.equal(roundWinner("rock", "scissors"), "challenger");
  assert.equal(roundWinner("scissors", "paper"), "challenger");
  assert.equal(roundWinner("paper", "rock"), "challenger");
  assert.equal(roundWinner("rock", "paper"), "defender");
  assert.equal(roundWinner("paper", "paper"), null);
});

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

test("one open objection per bill, and once per member", () => {
  assert.deepEqual(objectionRefusal(group, bill, "bela", [{ status: "open", challengerId: "cili" }]), ["already-exists", "open"]);
  assert.deepEqual(objectionRefusal(group, bill, "bela", [{ status: "decided", challengerId: "bela" }]), ["already-exists", "already"]);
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

const duel = { challengerId: "bela", defenderId: "anna", round: 1, revealed: [] };

test("one move waits for the other", () => {
  assert.deepEqual(afterMoves(duel, { round: 1, moves: { bela: "rock" } }), { kind: "waiting", moved: ["bela"] });
});

test("a decided round reveals both moves", () => {
  assert.deepEqual(afterMoves(duel, { round: 1, moves: { bela: "rock", anna: "paper" } }), {
    kind: "decided", result: "defender", revealed: [{ round: 1, challenger: "rock", defender: "paper" }],
  });
});

test("a tie goes another round, and the third is a hung jury", () => {
  const tie = afterMoves(duel, { round: 1, moves: { bela: "rock", anna: "rock" } });
  assert.equal(tie.kind, "nextRound");
  assert.equal(tie.round, 2);
  const third = { ...duel, round: 3, revealed: tie.revealed };
  assert.equal(afterMoves(third, { round: 3, moves: { bela: "paper", anna: "paper" } }).result, "draw");
});

test("a lapsed round goes to whoever showed up", () => {
  assert.equal(lapsedResult(duel, ["bela"]), "challenger");
  assert.equal(lapsedResult(duel, ["anna"]), "defender");
  assert.equal(lapsedResult(duel, []), "draw");
});

test("the lists credit the winner", () => {
  const data = { ...duel, billTitle: "Pizza" };
  assert.deepEqual(verdictActivity("d", data, "defender"), { kind: "objectionOverruled", by: "anna", id: "d", text: "Pizza" });
  assert.deepEqual(verdictActivity("d", data, "challenger"), { kind: "objectionSustained", by: "bela", id: "d", text: "Pizza" });
  assert.deepEqual(verdictActivity("d", data, "draw"), { kind: "objectionHung", by: "bela", id: "d", text: "Pizza" });
});
