/**
 * Exact money arithmetic shared by the functions (docs/specs/bills.md), free of Firebase.
 * Amounts are integer minor units; anything that can't be exact uses BigInt fractions.
 */

/** Currencies whose subunit nobody uses. Must match the app's `CurrencyPrecision`. */
const overrides: Record<string, number> = { HUF: 0 };

/** ISO 4217 exponents other than 2. Must match the app's `CurrencyPrecision`. */
const iso4217: Record<string, number> = {
  BIF: 0, CLP: 0, DJF: 0, GNF: 0, ISK: 0, JPY: 0, KMF: 0, KRW: 0, PYG: 0,
  RWF: 0, UGX: 0, UYI: 0, VND: 0, VUV: 0, XAF: 0, XOF: 0, XPF: 0,
  BHD: 3, IQD: 3, JOD: 3, KWD: 3, LYD: 3, OMR: 3, TND: 3,
  CLF: 4, UYW: 4,
};

export function fractionDigits(currency: string): number {
  return overrides[currency] ?? iso4217[currency] ?? 2;
}

/** A positive decimal text ("1.2345") as a fraction. */
function fraction(text: string): { numerator: bigint; denominator: bigint } {
  const [whole, decimals = ""] = text.split(".");
  return { numerator: BigInt(whole + decimals), denominator: 10n ** BigInt(decimals.length) };
}

/**
 * Converts minor units of one currency into another's, given each one's units per euro as
 * exact decimal text. Rounded half away from zero to the target's precision.
 */
export function convertMinor(amount: number, from: string, to: string, perEuroFrom: string, perEuroTo: string): number {
  const rateFrom = fraction(perEuroFrom);
  const rateTo = fraction(perEuroTo);
  // amount / 10^dFrom × (rateTo / rateFrom) × 10^dTo
  let numerator = BigInt(amount) * rateTo.numerator * rateFrom.denominator;
  let denominator = rateTo.denominator * rateFrom.numerator;
  const shift = fractionDigits(to) - fractionDigits(from);
  if (shift >= 0) numerator *= 10n ** BigInt(shift);
  else denominator *= 10n ** BigInt(-shift);
  const negative = numerator < 0n;
  const magnitude = negative ? -numerator : numerator;
  const rounded = (2n * magnitude + denominator) / (2n * denominator);
  return Number(negative ? -rounded : rounded);
}

/**
 * Splits a non-negative total in proportion to non-negative weights, by the leftover cents
 * rule: everyone's share truncated, then one unit each to the largest remainders, ties in
 * the given order. Nil when every weight is zero.
 */
export function splitProportionally(total: number, weights: [string, number][]): Record<string, number> | null {
  const sum = weights.reduce((acc, [, weight]) => acc + BigInt(weight), 0n);
  if (sum === 0n) return null;
  const parts = weights.map(([id, weight], index) => {
    const exact = BigInt(total) * BigInt(weight);
    return { id, index, share: exact / sum, remainder: exact % sum };
  });
  let left = BigInt(total) - parts.reduce((acc, part) => acc + part.share, 0n);
  const byRemainder = [...parts].sort((a, b) => (a.remainder === b.remainder ? a.index - b.index : a.remainder > b.remainder ? -1 : 1));
  for (const part of byRemainder) {
    if (left === 0n) break;
    part.share += 1n;
    left -= 1n;
  }
  const shares: Record<string, number> = {};
  for (const part of parts) shares[part.id] = Number(part.share);
  return shares;
}
