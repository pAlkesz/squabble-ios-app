import assert from "node:assert/strict";
import { createRequire } from "node:module";
import { test } from "node:test";

const { parseRates } = createRequire(import.meta.url)("../lib/rates.js");
const many = Object.fromEntries(Array.from({ length: 25 }, (_, i) => [`A${String.fromCharCode(65 + i)}X`, 1.5]));
const answer = (more = {}) => ({ amount: 1, base: "EUR", date: "2026-11-25", rates: { ...many, HUF: 373.44, IDR: 20055.72 }, ...more });

test("rates are kept as exact text", () => {
  const { date, base, rates } = parseRates(answer());
  assert.equal(date, "2026-11-25");
  assert.equal(base, "EUR");
  assert.equal(rates.HUF, "373.44");
  assert.equal(rates.IDR, "20055.72");
});
for (const [name, body] of Object.entries({
  nothing: null,
  "an error message": { message: "not found" },
  "another base": answer({ base: "USD" }),
  "no date": answer({ date: undefined }),
  "no rates": answer({ rates: null }),
  "too few rates": answer({ rates: { HUF: 373.44 } }),
  "a zero": answer({ rates: { ...many, HUF: 0 } }),
  "a negative rate": answer({ rates: { ...many, HUF: -1 } }),
  "text for a rate": answer({ rates: { ...many, HUF: "373.44" } }),
  "a strange code": answer({ rates: { ...many, "forint!": 1 } }),
  "a rate too small to write out": answer({ rates: { ...many, HUF: 1e-9 } }),
})) {
  test(`refuses ${name}`, () => assert.throws(() => parseRates(body)));
}

const { parseWideRates, withWideRates } = createRequire(import.meta.url)("../lib/rates.js");
const wideMany = Object.fromEntries(Intl.supportedValuesOf("currency").slice(0, 120).map((code) => [code.toLowerCase(), 2.5]));
const wide = (more = {}) => ({ date: "2026-11-25", eur: { ...wideMany, vnd: 28216.25289074, btc: 0.00001824718, xau: 0.0003, eur: 1, ...more } });

test("wide rates keep ISO money only, as exact text", () => {
  const rates = parseWideRates(wide());
  assert.equal(rates.VND, "28216.25289074");
  assert.equal(rates.BTC, undefined);
  assert.equal(rates.XAU, undefined);
  assert.equal(rates.EUR, undefined);
});
test("wide rates skip an entry they can't read", () => {
  assert.equal(parseWideRates(wide({ vnd: "28216" })).VND, undefined);
});
for (const [name, body] of Object.entries({ nothing: null, "no rates": { date: "2026-11-25" }, "too few rates": { eur: { huf: 380 } } })) {
  test(`refuses wide rates with ${name}`, () => assert.throws(() => parseWideRates(body)));
}
test("the ECB wins where both have a currency", () => {
  const merged = withWideRates({ base: "EUR", date: "2026-11-25", rates: { HUF: "373.44" } }, { HUF: "369.86", VND: "28216.25" });
  assert.deepEqual(merged.rates, { HUF: "373.44", VND: "28216.25" });
  assert.equal(merged.date, "2026-11-25");
});
