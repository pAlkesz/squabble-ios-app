import assert from "node:assert/strict";
import { createRequire } from "node:module";
import { test } from "node:test";

const require = createRequire(import.meta.url);
const { cleanScan, merchantName, nextCount, parseRequest, utcDay } = require("../lib/receipts.js");

test("ten scans a day, counted from zero each UTC day", () => {
  assert.equal(nextCount(undefined, "2026-12-11"), 1);
  assert.equal(nextCount({ day: "2026-12-11", count: 9 }, "2026-12-11"), 10);
  assert.equal(nextCount({ day: "2026-12-11", count: 10 }, "2026-12-11"), null);
  assert.equal(nextCount({ day: "2026-12-10", count: 10 }, "2026-12-11"), 1);
  assert.equal(utcDay(new Date("2026-12-11T23:30:00-05:00")), "2026-12-12");
});

test("a request needs one to three base64 pages and some text", () => {
  assert.deepEqual(parseRequest({ images: ["abc="], text: "" }), { images: ["abc="], text: "" });
  assert.equal(parseRequest({ images: [], text: "" }), "invalid");
  assert.equal(parseRequest({ images: ["a", "b", "c", "d"], text: "" }), "invalid");
  assert.equal(parseRequest({ images: ["not base64!"], text: "" }), "invalid");
  assert.equal(parseRequest({ images: ["abc="] }), "invalid");
  assert.equal(parseRequest(null), "invalid");
});

test("a model's answer is kept to the expected shape", () => {
  const scan = cleanScan({
    merchant: " ",
    currency: "huf",
    lines: [{ name: "Sör", quantity: 3, amount: "4 470" }, { name: "Sajt", quantity: 0.5, amount: "1 200" }, "junk"],
    extras: [{ kind: "tip", label: "Borravaló", amount: "500" }, { kind: "bribe", label: "?", amount: "1" }],
    total: "6 170",
  });
  assert.deepEqual(scan, {
    merchant: null,
    place: {},
    currency: "HUF",
    language: null,
    lines: [{ name: "Sör", quantity: 3, amount: "4 470", category: "other", translations: {} }, { name: "Sajt", quantity: 1, amount: "1 200", category: "other", translations: {} }],
    extras: [{ kind: "tip", label: "Borravaló", amount: "500", translations: {} }, { kind: "other", label: "?", amount: "1", translations: {} }],
    total: "6 170",
  });
  assert.equal(cleanScan("nope"), null);
  assert.equal(cleanScan({ currency: "Ft", lines: [], extras: [] }).currency, null);
});

test("translations keep only real ones, in the app's languages", () => {
  const scan = cleanScan({
    currency: "EUR",
    language: "IT",
    lines: [
      { name: "BIRRA MEDIA", quantity: 2, amount: "11,00", translations: { en: "Medium beer", hu: " Közepes sör ", de: "Bier" } },
      { name: "Tiramisù", quantity: 1, amount: "6,50", translations: { en: "tiramisù", hu: null } },
    ],
    extras: [{ kind: "serviceCharge", label: "Coperto", amount: "2,00", translations: { en: "Cover charge", hu: "" } }],
    total: "19,50",
  });
  assert.equal(scan.language, "it");
  assert.deepEqual(scan.lines.map((line) => line.translations), [{ en: "Medium beer", hu: "Közepes sör" }, {}]);
  assert.deepEqual(scan.extras[0].translations, { en: "Cover charge" });
  assert.equal(cleanScan({ language: "ita", lines: [], extras: [] }).language, null);
});

test("a line's category is one of the list, else other", () => {
  const scan = cleanScan({
    lines: [
      { name: "Sör", quantity: 1, amount: "990", category: "alcohol" },
      { name: "Lángos", quantity: 1, amount: "1 490", category: "street food" },
    ],
    extras: [],
  });
  assert.deepEqual(scan.lines.map((line) => line.category), ["alcohol", "other"]);
});

test("a note about the merchant's name is dropped, and a name that's only a note is none", () => {
  assert.equal(merchantName("Taverna Ela (name not clearly legible)"), "Taverna Ela");
  assert.equal(merchantName("Bistro [partially readable]"), "Bistro");
  assert.equal(merchantName("(Name not legible)"), null);
  assert.equal(merchantName("Unknown"), null);
  assert.equal(merchantName("Café (Budapest)"), "Café (Budapest)");
});

test("the place comes in each app language", () => {
  const scan = cleanScan({ merchant: null, place: { en: "Greek restaurant", hu: "Görög étterem", de: "x" }, lines: [], extras: [] });
  assert.deepEqual(scan.place, { en: "Greek restaurant", hu: "Görög étterem" });
});
