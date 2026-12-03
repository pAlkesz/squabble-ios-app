import assert from "node:assert/strict";
import { createRequire } from "node:module";
import { test } from "node:test";

const require = createRequire(import.meta.url);
const { convertMinor, splitProportionally, fractionDigits } = require("../lib/money.js");
const { computeBalances, currentFrozen, freeze, refreshedFrozen } = require("../lib/balances.js");

test("HUF has no decimals, JPY none, EUR two", () => {
  assert.equal(fractionDigits("HUF"), 0);
  assert.equal(fractionDigits("JPY"), 0);
  assert.equal(fractionDigits("EUR"), 2);
  assert.equal(fractionDigits("KWD"), 3);
});

test("converts exactly and rounds half away from zero", () => {
  // €10.00 at 400 HUF per euro.
  assert.equal(convertMinor(1000, "EUR", "HUF", "1", "400"), 4000);
  // 1 HUF at 400.5 HUF per euro: 0.002496… EUR, so 0 cents.
  assert.equal(convertMinor(1, "HUF", "EUR", "400.5", "1"), 0);
  // 2 HUF at 400 per euro is exactly half a cent: rounds up.
  assert.equal(convertMinor(2, "HUF", "EUR", "400", "1"), 1);
  // Between two non-euro currencies through the euro: $12.34 at 1.08 USD and 162.5 JPY per euro.
  assert.equal(convertMinor(1234, "USD", "JPY", "1.08", "162.5"), 1857);
});

test("splits in proportion with the leftover going to the largest remainders", () => {
  assert.deepEqual(splitProportionally(1000, [["a", 1], ["b", 1], ["c", 1]]), { a: 334, b: 333, c: 333 });
  assert.deepEqual(splitProportionally(10, [["a", 3], ["b", 0], ["c", 7]]), { a: 3, b: 0, c: 7 });
  assert.equal(splitProportionally(10, [["a", 0]]), null);
});

const members = new Set(["anna", "bela", "cili"]);
const rates = { perEuro: { EUR: "1", HUF: "400", USD: "1.08" }, rateDate: "2026-11-27" };
const euroBill = { date: "2026-11-28", currency: "EUR", totalMinor: 1000, paidBy: "anna", shares: { anna: 334, bela: 333, cili: 333 } };

test("freezes a bill into the group's currency, shares adding up", () => {
  const frozen = freeze(euroBill, "HUF", rates);
  assert.deepEqual(frozen, {
    currency: "HUF",
    forDate: "2026-11-28",
    rateDate: "2026-11-27",
    perEuro: { EUR: "1", HUF: "400" },
    totalMinor: 4000,
    shares: { anna: 1336, bela: 1332, cili: 1332 },
  });
});

test("a converted bill counts in the group's currency", () => {
  const bill = { ...euroBill, frozen: freeze(euroBill, "HUF", rates) };
  const result = computeBalances([{ id: "a", data: bill }], "HUF", members);
  assert.deepEqual(result.balances, { anna: 2664, bela: -1332, cili: -1332 });
  assert.deepEqual(result.unconverted, []);
});

test("a bill without its conversion counts for nothing yet", () => {
  const result = computeBalances([{ id: "a", data: euroBill }], "HUF", members);
  assert.deepEqual(result, { balances: {}, invalid: [], unconverted: ["a"], involved: [], totals: { spentMinor: 0, shares: {} } });
});

test("an edit to the amounts keeps the day's rate; a new day needs a new one", () => {
  const frozen = freeze(euroBill, "HUF", rates);
  const edited = { ...euroBill, totalMinor: 2000, shares: { anna: 1000, bela: 1000 }, frozen };
  assert.equal(currentFrozen(edited, "HUF"), null);
  assert.equal(refreshedFrozen(edited, "HUF").totalMinor, 8000);
  assert.equal(refreshedFrozen({ ...edited, date: "2026-11-29" }, "HUF"), null);
});

test("a stored conversion that doesn't match its own rate is not trusted", () => {
  const frozen = { ...freeze(euroBill, "HUF", rates), totalMinor: 9999 };
  assert.equal(currentFrozen({ ...euroBill, frozen }, "HUF"), null);
});

test("no rate for the currency, no conversion", () => {
  assert.equal(freeze({ ...euroBill, currency: "XYZ" }, "HUF", rates), null);
});
