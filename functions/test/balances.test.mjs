import assert from "node:assert/strict";
import { createRequire } from "node:module";
import { test } from "node:test";

const { computeBalances, sameBalances, sameTotals } = createRequire(import.meta.url)("../lib/balances.js");
const members = new Set(["anna", "bela", "cili"]);
const bill = (id, more = {}) => ({
  id,
  data: { currency: "EUR", totalMinor: 1000, paidBy: "anna", shares: { anna: 334, bela: 333, cili: 333 }, ...more },
});
const compute = (...bills) => computeBalances(bills, "EUR", members);

test("the payer is owed what the others had", () => {
  assert.deepEqual(compute(bill("a")).balances, { anna: 666, bela: -333, cili: -333 });
});
test("paying without sharing", () => {
  assert.deepEqual(compute(bill("a", { shares: { bela: 1000 } })).balances, { anna: 1000, bela: -1000 });
});
test("bills cancel out, and zeros are left out", () => {
  const result = compute(bill("a", { shares: { bela: 1000 } }), bill("b", { paidBy: "bela", shares: { anna: 1000 } }));
  assert.deepEqual(result.balances, {});
});
test("deleted bills count for nothing", () => {
  assert.deepEqual(compute(bill("a", { deletedAt: {} })), { balances: {}, invalid: [], unconverted: [], involved: [], totals: { spentMinor: 0, shares: {} } });
});
for (const [name, more] of Object.entries({
  "shares that don't add up": { shares: { bela: 999 } },
  "a negative share": { shares: { bela: 1001, cili: -1 } },
  "a fractional share": { shares: { bela: 999.5, cili: 0.5 } },
  "a stranger's share": { shares: { dora: 1000 } },
  "a stranger paying": { paidBy: "dora" },
  "a malformed currency": { currency: "usd" },
  "no total": { totalMinor: 0, shares: {} },
  "a huge total": { totalMinor: 2e12, shares: { bela: 2e12 } },
  "no shares": { shares: null },
})) {
  test(`skips a bill with ${name}, keeping the rest`, () => {
    const result = compute(bill("bad", more), bill("good", { shares: { bela: 1000 } }));
    assert.deepEqual(result, {
      balances: { anna: 1000, bela: -1000 }, invalid: ["bad"], unconverted: [], involved: ["anna", "bela"],
      totals: { spentMinor: 1000, shares: { bela: 1000 } },
    });
  });
}
test("comparing", () => {
  assert.ok(sameBalances({ a: 1 }, { a: 1 }));
  assert.ok(!sameBalances({ a: 1 }, { a: 2 }));
  assert.ok(!sameBalances({ a: 1 }, {}));
});

test("who's involved: payers and anyone with a share, in bills that count", () => {
  assert.deepEqual(compute(bill("a", { shares: { bela: 1000 } })).involved, ["anna", "bela"]);
  // Cancelled out to zero, still involved: that's what settled up means.
  const evened = compute(bill("a", { shares: { bela: 1000 } }), bill("b", { paidBy: "bela", shares: { anna: 1000 } }));
  assert.deepEqual(evened.involved, ["anna", "bela"]);
  assert.deepEqual(compute(bill("a", { deletedAt: 1 }), bill("b", { totalMinor: 5 })).involved, []);
  assert.deepEqual(compute(bill("a", { shares: { anna: 1000, cili: 0 } })).involved, ["anna"]);
});

const settlement = (id, more = {}) => ({ id, data: { from: "bela", to: "anna", amountMinor: 333, currency: "EUR", ...more } });
const withSettlements = (bills, ...settlements) => computeBalances(bills, "EUR", members, settlements);

test("a settlement moves the payer up and the receiver down", () => {
  const result = withSettlements([bill("a")], settlement("s"));
  assert.deepEqual(result.balances, { anna: 333, cili: -333 });
  assert.deepEqual(result.involved, ["anna", "bela", "cili"]);
});
test("paying past zero turns the debt around", () => {
  assert.deepEqual(withSettlements([bill("a")], settlement("s", { amountMinor: 500 })).balances, { anna: 166, bela: 167, cili: -333 });
});
test("settlements alone involve both sides", () => {
  const result = withSettlements([], settlement("s"));
  assert.deepEqual(result.balances, { bela: 333, anna: -333 });
  assert.deepEqual(result.involved, ["anna", "bela"]);
});
test("a deleted settlement counts for nothing", () => {
  assert.deepEqual(withSettlements([bill("a")], settlement("s", { deletedAt: {} })).balances, { anna: 666, bela: -333, cili: -333 });
});
test("a settlement in another currency waits, unconverted", () => {
  const result = withSettlements([bill("a")], settlement("s", { currency: "HUF" }));
  assert.deepEqual(result.balances, { anna: 666, bela: -333, cili: -333 });
  assert.deepEqual(result.unconverted, ["s"]);
});
for (const [name, more] of Object.entries({
  "the same person on both sides": { to: "bela" },
  "a stranger": { to: "dora" },
  "no amount": { amountMinor: 0 },
  "a negative amount": { amountMinor: -5 },
  "a fractional amount": { amountMinor: 1.5 },
  "a huge amount": { amountMinor: 2e12 },
  "a malformed currency": { currency: "eur" },
})) {
  test(`skips a settlement with ${name}`, () => {
    const result = withSettlements([bill("a")], settlement("bad", more));
    assert.deepEqual(result.balances, { anna: 666, bela: -333, cili: -333 });
    assert.deepEqual(result.invalid, ["bad"]);
  });
}

test("totals: what the counted bills add up to, and each member's share", () => {
  const result = withSettlements([bill("a"), bill("b", { paidBy: "bela", totalMinor: 500, shares: { anna: 500 } }), bill("c", { deletedAt: 1 })], settlement("s"));
  assert.deepEqual(result.totals, { spentMinor: 1500, shares: { anna: 834, bela: 333, cili: 333 } });
});
test("totals count a converted bill at its conversion", () => {
  const frozen = { currency: "EUR", forDate: "2026-11-01", rateDate: "2026-11-01", perEuro: { EUR: "1", HUF: "400" }, totalMinor: 1000, shares: { bela: 1000 } };
  const result = compute(bill("a", { currency: "HUF", totalMinor: 4000, date: "2026-11-01", shares: { bela: 4000 }, frozen }));
  assert.deepEqual(result.totals, { spentMinor: 1000, shares: { bela: 1000 } });
});
test("only the current chapter counts; entries without one belong to it", () => {
  const result = computeBalances(
    [bill("old", { chapter: 0 }), bill("new", { chapter: 1, shares: { bela: 1000 } }), bill("offline", { shares: { cili: 1000 } })],
    "EUR",
    members,
    [settlement("old", { chapter: 0 })],
    1,
  );
  assert.deepEqual(result.balances, { anna: 2000, bela: -1000, cili: -1000 });
  assert.equal(result.totals.spentMinor, 2000);
});
test("comparing totals", () => {
  assert.ok(sameTotals({ spentMinor: 1, shares: { a: 1 } }, { spentMinor: 1, shares: { a: 1 } }));
  assert.ok(!sameTotals(undefined, { spentMinor: 0, shares: {} }));
  assert.ok(!sameTotals({ spentMinor: 1, shares: {} }, { spentMinor: 1, shares: { a: 1 } }));
});
