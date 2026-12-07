import assert from "node:assert/strict";
import { createRequire } from "node:module";
import { test } from "node:test";

const require = createRequire(import.meta.url);
const { departed, leavers, removalRefusal, withdrawalRefusal } = require("../lib/members.js");

const group = { createdBy: "anna", memberIds: ["anna", "bela", "cili"], balances: { cili: -500, anna: 500 } };

test("the creator removes a settled member", () => {
  assert.equal(removalRefusal(group, "anna", "bela"), undefined);
});

test("nobody removes someone who still owes or is owed", () => {
  assert.deepEqual(removalRefusal(group, "anna", "cili"), ["failed-precondition", "unsettled"]);
});

test("only the creator removes others", () => {
  assert.deepEqual(removalRefusal(group, "bela", "cili"), ["permission-denied", "not-creator"]);
  assert.deepEqual(removalRefusal(group, "zoli", "bela"), ["permission-denied", "not-member"]);
  assert.deepEqual(removalRefusal(undefined, "anna", "bela"), ["permission-denied", "not-member"]);
});

test("the creator leaves rather than removing themselves", () => {
  assert.deepEqual(removalRefusal(group, "anna", "anna"), ["invalid-argument", "self"]);
});

test("an archived squabble keeps its members", () => {
  assert.deepEqual(removalRefusal({ ...group, archivedAt: new Date() }, "anna", "bela"), ["failed-precondition", "archived"]);
});

const inviting = { createdBy: "anna", memberIds: ["anna", "bela"], invited: { zoli: { invitedBy: "bela" } } };

test("whoever sent an invitation, or the creator, takes it back", () => {
  assert.equal(withdrawalRefusal(inviting, "bela", "zoli"), undefined);
  assert.equal(withdrawalRefusal(inviting, "anna", "zoli"), undefined);
});

test("other members leave someone else's invitation alone", () => {
  assert.deepEqual(withdrawalRefusal({ ...inviting, memberIds: ["anna", "bela", "cili"] }, "cili", "zoli"), ["permission-denied", "not-inviter"]);
  assert.deepEqual(withdrawalRefusal(inviting, "zoli", "zoli"), ["permission-denied", "not-member"]);
});

test("an invitation already answered is nothing to withdraw", () => {
  assert.equal(withdrawalRefusal(inviting, "bela", "dora"), undefined);
});

test("an archived squabble keeps its invitations", () => {
  assert.deepEqual(withdrawalRefusal({ ...inviting, archivedAt: new Date() }, "bela", "zoli"), ["failed-precondition", "archived"]);
});

test("only people who left on their own get a line", () => {
  const before = { memberIds: ["anna", "bela", "cili", "dora"], members: { anna: { displayName: "Anna" }, bela: { displayName: "Béla" }, cili: { displayName: "Cili" }, dora: { displayName: "Dóra" } } };
  const after = {
    memberIds: ["anna"],
    members: { anna: {}, bela: { leftAt: 1 }, cili: { leftAt: 1, removedBy: "anna" }, dora: { deleted: true } },
  };
  assert.deepEqual(leavers(before, after), [{ uid: "bela", name: "Béla" }]);
  assert.deepEqual(leavers(after, after), []);
});

test("everyone out of memberIds takes their payment details, however they went", () => {
  assert.deepEqual(departed({ memberIds: ["anna", "bela", "cili"] }, { memberIds: ["anna", "dora"] }), ["bela", "cili"]);
  assert.deepEqual(departed({ memberIds: ["anna"] }, { memberIds: ["anna"] }), []);
});
