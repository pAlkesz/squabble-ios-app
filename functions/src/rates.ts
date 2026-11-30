/**
 * Daily exchange rates (docs/specs/bills.md, "Exchange rates"), free of Firebase: the ECB's
 * reference rates, filled in for the currencies it doesn't publish from a wider source.
 */

export interface Rates {
  base: "EUR";
  /** The day they were published for, yyyy-MM-dd. */
  date: string;
  /** Units per euro, as exact decimal text. */
  rates: Record<string, string>;
}

/** The ECB publishes about 30; far fewer means something is wrong with the answer. */
const minimumCount = 20;

/** Frankfurter's answer, or an error: a bad one must never replace good rates. */
export function parseRates(body: unknown): Rates {
  const { base, date, rates } = (body ?? {}) as { base?: unknown; date?: unknown; rates?: unknown };
  if (base !== "EUR") throw new Error(`Unexpected base: ${String(base)}`);
  if (typeof date !== "string" || !/^\d{4}-\d{2}-\d{2}$/.test(date)) throw new Error("Unexpected date");
  if (typeof rates !== "object" || rates === null) throw new Error("No rates");
  const parsed: Record<string, string> = {};
  for (const [code, rate] of Object.entries(rates)) {
    // The shortest text for a short decimal is that decimal, so nothing is lost here.
    const text = typeof rate === "number" ? String(rate) : "";
    if (!/^[A-Z]{3}$/.test(code) || !/^\d+(\.\d+)?$/.test(text) || Number(text) <= 0) {
      throw new Error(`Unexpected rate for ${code}`);
    }
    parsed[code] = text;
  }
  if (Object.keys(parsed).length < minimumCount) throw new Error("Too few rates");
  return { base, date, rates: parsed };
}

/** ISO codes that aren't money anyone pays a bill in: metals, drawing rights, test codes. */
const notMoney = new Set(["XAG", "XAU", "XBA", "XBB", "XBC", "XBD", "XDR", "XPD", "XPT", "XSU", "XTS", "XUA", "XXX"]);
const isoCurrencies = new Set(Intl.supportedValuesOf("currency"));

/** The wide source covers about 160 ISO currencies; far fewer means a bad answer. */
const minimumWideCount = 100;

/**
 * fawazahmed0's currency-api answer (`{ date, eur: { huf: 369.86, btc: …, … } }`), for the
 * currencies the ECB doesn't publish. Keeps ISO currencies only, dropping crypto and metals;
 * an entry it can't read is skipped rather than refusing the lot, since only the ECB's
 * currencies are essential.
 */
export function parseWideRates(body: unknown): Record<string, string> {
  const { eur } = (body ?? {}) as { eur?: unknown };
  if (typeof eur !== "object" || eur === null) throw new Error("No wide rates");
  const parsed: Record<string, string> = {};
  for (const [key, rate] of Object.entries(eur)) {
    const code = key.toUpperCase();
    if (code === "EUR" || !isoCurrencies.has(code) || notMoney.has(code)) continue;
    const text = typeof rate === "number" ? String(rate) : "";
    if (!/^\d+(\.\d+)?$/.test(text) || Number(text) <= 0) continue;
    parsed[code] = text;
  }
  if (Object.keys(parsed).length < minimumWideCount) throw new Error("Too few wide rates");
  return parsed;
}

/** The ECB's rates, with the wide source filling in only the currencies it lacks. */
export function withWideRates(ecb: Rates, wide: Record<string, string>): Rates {
  return { ...ecb, rates: { ...wide, ...ecb.rates } };
}
