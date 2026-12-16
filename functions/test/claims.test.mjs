import assert from "node:assert/strict";
import { createRequire } from "node:module";
import { test } from "node:test";

const require = createRequire(import.meta.url);
const { claimedSplit, hasClaims, rotated } = require("../lib/claims.js");

// The same vectors as the app's BillClaimsTests: both sides must give the same shares.
const members = new Set(["anna", "bela", "cili"]);
const item = (id, amountMinor) => ({ id, name: id, amountMinor, sharedBy: [] });

test("each item goes to whoever claimed it, the tip in proportion", () => {
  const split = claimedSplit("dinner", { totalMinor: 4400, paidBy: "anna", items: [item("a", 3000), item("b", 1000)], claims: { anna: ["a"], bela: ["b"] } }, members);
  assert.deepEqual(split.shares, { anna: 3300, bela: 1100 });
  assert.equal(split.isComplete, true);
  assert.deepEqual(split.items.map((entry) => entry.sharedBy), [["anna"], ["bela"]]);
});

test("unclaimed items stay on the payer until someone claims them", () => {
  const split = claimedSplit("dinner", { totalMinor: 5000, paidBy: "anna", items: [item("a", 3000), item("b", 1000), item("c", 600)], claims: { bela: ["b"] } }, members);
  assert.deepEqual(split.shares, { anna: 3913, bela: 1087 });
  assert.equal(split.isComplete, false);
});

test("leftover cents rotate by bill, the same on every phone", () => {
  const shared = (id) => claimedSplit(id, { totalMinor: 1000, paidBy: "anna", items: [item("a", 1000)], claims: { anna: ["a"], bela: ["a"], cili: ["a"] } }, members).shares;
  assert.deepEqual(shared("x"), { cili: 334, anna: 333, bela: 333 });
  assert.deepEqual(shared("y"), { bela: 334, cili: 333, anna: 333 });
  assert.deepEqual(rotated(["cili", "anna", "bela"], "x"), ["cili", "anna", "bela"]);
  assert.deepEqual(rotated(["cili", "anna", "bela"], "y"), ["bela", "cili", "anna"]);
});

test("claims by strangers, of unknown items or of the wrong shape are ignored", () => {
  const split = claimedSplit("x", { totalMinor: 1000, paidBy: "anna", items: [item("a", 700), item("b", 200)], claims: { dora: ["a"], bela: ["zzz", "b"], cili: "a" } }, members);
  assert.deepEqual(split.shares, { anna: 778, bela: 222 });
  assert.equal(split.isComplete, false);
});

test("a discount line comes off whoever claimed it", () => {
  const split = claimedSplit("x", { totalMinor: 900, paidBy: "anna", items: [item("a", 1000), item("b", -100)], claims: { bela: ["a"], cili: ["a", "b"] } }, members);
  assert.deepEqual(split.shares, { bela: 500, cili: 400 });
});

test("only open bills, or closed ones not yet tidied up, have claims to work out", () => {
  assert.equal(hasClaims({ open: true }), true);
  assert.equal(hasClaims({ claims: {} }), true);
  assert.equal(hasClaims({ shares: {} }), false);
  assert.equal(claimedSplit("x", { totalMinor: 100, paidBy: "anna", items: [] }, members), null);
});
