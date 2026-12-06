import assert from "node:assert/strict";
import { createRequire } from "node:module";
import { test } from "node:test";

const require = createRequire(import.meta.url);
const { pairsToLink } = require("../lib/people.js");

test("a newcomer is linked with everyone else, once", () => {
  assert.deepEqual(pairsToLink(["anna", "bela", "cili"], ["cili"]), [["anna", "cili"], ["bela", "cili"]]);
});

test("two newcomers are linked with each other once", () => {
  assert.deepEqual(pairsToLink(["anna", "bela", "cili"], ["bela", "cili"]), [["anna", "bela"], ["bela", "cili"], ["anna", "cili"]]);
});

test("a squabble's creator alone links nobody", () => {
  assert.deepEqual(pairsToLink(["anna"], ["anna"]), []);
});

test("every pair of a squabble, for the backfill", () => {
  assert.equal(pairsToLink(["a", "b", "c", "d"], ["a", "b", "c", "d"]).length, 6);
});
