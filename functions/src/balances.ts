/**
 * A group's balances from its bills and settlements (docs/specs/bills.md, "Balances";
 * docs/specs/settlements.md), free of Firebase.
 */

import { convertMinor, splitProportionally } from "./money";

export interface BillData {
  date?: unknown;
  currency?: unknown;
  totalMinor?: unknown;
  paidBy?: unknown;
  shares?: unknown;
  deletedAt?: unknown;
  frozen?: unknown;
  chapter?: unknown;
  items?: unknown;
  /** An open bill, still being claimed (docs/specs/claiming.md). */
  open?: unknown;
  claims?: unknown;
}

export interface SettlementData {
  from?: unknown;
  to?: unknown;
  amountMinor?: unknown;
  currency?: unknown;
  deletedAt?: unknown;
  chapter?: unknown;
}

/** A bill in another currency, converted into the group's at the rate of its day. */
export interface Frozen {
  /** The group's currency, which the amounts below are in. */
  currency: string;
  /** The day the bill was converted for; a new `date` means a new rate. */
  forDate: string;
  /** The day the ECB published the rate, on or before `forDate`. */
  rateDate: string;
  /** Units per euro of the bill's currency and the group's, as exact decimal text. */
  perEuro: Record<string, string>;
  totalMinor: number;
  shares: Record<string, number>;
}

export interface BalancesResult {
  /** Minor units by uid; members at zero are left out. Always adds up to zero. */
  balances: Record<string, number>;
  /** Bills and settlements that can't be trusted, so count for nothing. */
  invalid: string[];
  /**
   * Bills in another currency without a current conversion, which count for nothing yet; and
   * settlements in another currency, which only a currency change can leave behind.
   */
  unconverted: string[];
  /**
   * Who paid or has a share in a bill that counts, or paid or received a settlement, sorted. Someone at zero in here is settled
   * up; someone at zero who isn't has nothing to settle.
   */
  involved: string[];
  /** What the counted bills add up to, and each member's share of them (zeros left out). */
  totals: Totals;
}

export interface Totals {
  spentMinor: number;
  shares: Record<string, number>;
}

/**
 * Entries without a chapter belong to the current one: closing a chapter stamps everything in
 * it, so one made offline before a currency change lands in the new chapter (groups.md,
 * "Currency").
 */
export function isInChapter(entry: { chapter?: unknown }, chapter: number): boolean {
  return typeof entry.chapter !== "number" || entry.chapter === chapter;
}

/**
 * The security rules can't add up a map, so a tampered app could store shares that don't
 * match their total. Such a bill is skipped whole, which keeps the sum at zero.
 */
export function computeBalances(
  bills: { id: string; data: BillData }[],
  currency: string,
  memberIds: ReadonlySet<string>,
  settlements: { id: string; data: SettlementData }[] = [],
  chapter = 0,
): BalancesResult {
  const totals = new Map<string, number>();
  const spentShares = new Map<string, number>();
  let spentMinor = 0;
  const invalid: string[] = [];
  const unconverted: string[] = [];
  const involved = new Set<string>();
  for (const { id, data } of bills) {
    if (data.deletedAt || !isInChapter(data, chapter)) continue;
    if (!isValid(data, memberIds)) {
      invalid.push(id);
      continue;
    }
    let counted = { totalMinor: data.totalMinor as number, shares: data.shares as Record<string, number> };
    if (data.currency !== currency) {
      const frozen = currentFrozen(data, currency);
      if (!frozen) {
        unconverted.push(id);
        continue;
      }
      counted = frozen;
    }
    const effect = new Map<string, number>([[data.paidBy as string, counted.totalMinor]]);
    for (const [uid, share] of Object.entries(counted.shares)) effect.set(uid, (effect.get(uid) ?? 0) - share);
    for (const [uid, amount] of effect) totals.set(uid, (totals.get(uid) ?? 0) + amount);
    spentMinor += counted.totalMinor;
    for (const [uid, share] of Object.entries(counted.shares)) spentShares.set(uid, (spentShares.get(uid) ?? 0) + share);
    involved.add(data.paidBy as string);
    for (const [uid, share] of Object.entries(data.shares as Record<string, number>)) {
      if (share > 0) involved.add(uid);
    }
  }
  // Paying someone back moves the payer up and the receiver down by the amount.
  for (const { id, data } of settlements) {
    if (data.deletedAt || !isInChapter(data, chapter)) continue;
    if (!isValidSettlement(data, memberIds)) {
      invalid.push(id);
      continue;
    }
    if (data.currency !== currency) {
      unconverted.push(id);
      continue;
    }
    const amount = data.amountMinor as number;
    totals.set(data.from as string, (totals.get(data.from as string) ?? 0) + amount);
    totals.set(data.to as string, (totals.get(data.to as string) ?? 0) - amount);
    involved.add(data.from as string);
    involved.add(data.to as string);
  }
  const balances: Record<string, number> = {};
  for (const [uid, amount] of totals) if (amount !== 0) balances[uid] = amount;
  const shares: Record<string, number> = {};
  for (const [uid, amount] of spentShares) if (amount !== 0) shares[uid] = amount;
  return { balances, invalid, unconverted, involved: [...involved].sort(), totals: { spentMinor, shares } };
}

function isValid(bill: BillData, memberIds: ReadonlySet<string>): boolean {
  const { currency, totalMinor, paidBy, shares } = bill;
  if (typeof currency !== "string" || !/^[A-Z]{3}$/.test(currency)) return false;
  if (!isAmount(totalMinor) || totalMinor === 0) return false;
  if (typeof paidBy !== "string" || !memberIds.has(paidBy)) return false;
  if (typeof shares !== "object" || shares === null) return false;
  let sum = 0;
  for (const [uid, share] of Object.entries(shares)) {
    if (!memberIds.has(uid) || !isAmount(share)) return false;
    sum += share;
  }
  return sum === totalMinor;
}

function isValidSettlement(settlement: SettlementData, memberIds: ReadonlySet<string>): boolean {
  const { from, to, amountMinor, currency } = settlement;
  if (typeof currency !== "string" || !/^[A-Z]{3}$/.test(currency)) return false;
  if (!isAmount(amountMinor) || amountMinor === 0) return false;
  if (typeof from !== "string" || typeof to !== "string" || from === to) return false;
  return memberIds.has(from) && memberIds.has(to);
}

/**
 * Converts a bill at the given rates: the total rounded half away from zero, then split in
 * proportion to the original shares by the leftover cents rule, ties broken by uid. Nil when
 * a rate is missing or the bill isn't one that counts.
 */
export function freeze(
  bill: BillData,
  currency: string,
  rates: { perEuro: Record<string, string>; rateDate: string },
): Frozen | null {
  const { currency: from, totalMinor, shares, date } = bill;
  if (typeof from !== "string" || typeof date !== "string" || !isAmount(totalMinor)) return null;
  if (typeof shares !== "object" || shares === null) return null;
  const perEuroFrom = rates.perEuro[from];
  const perEuroTo = rates.perEuro[currency];
  if (!perEuroFrom || !perEuroTo) return null;
  const converted = convertMinor(totalMinor, from, currency, perEuroFrom, perEuroTo);
  const weights = Object.entries(shares as Record<string, number>).sort(([a], [b]) => (a < b ? -1 : a > b ? 1 : 0));
  const split = splitProportionally(converted, weights);
  if (!split || converted <= 0 || converted > maxAmount) return null;
  return {
    currency,
    forDate: date,
    rateDate: rates.rateDate,
    perEuro: { [from]: perEuroFrom, [currency]: perEuroTo },
    totalMinor: converted,
    shares: split,
  };
}

/**
 * The bill's stored conversion if it still describes the bill: same currency and day, and
 * the amounts it holds are what its own rates give for the bill as it is now. An edit to the
 * amounts keeps the rate (the day didn't change), so the function recomputes from it.
 */
export function currentFrozen(bill: BillData, currency: string): Frozen | null {
  const stored = bill.frozen as Partial<Frozen> | undefined;
  if (!stored || stored.currency !== currency || stored.forDate !== bill.date) return null;
  if (typeof stored.rateDate !== "string" || typeof stored.perEuro !== "object" || stored.perEuro === null) return null;
  const fresh = freeze(bill, currency, { perEuro: stored.perEuro, rateDate: stored.rateDate });
  if (!fresh || fresh.totalMinor !== stored.totalMinor || !sameBalances(fresh.shares, stored.shares ?? {})) return null;
  return fresh;
}

/** The conversion to store when the bill has none that's current, reusing its rate if it can. */
export function refreshedFrozen(bill: BillData, currency: string): Frozen | null {
  const stored = bill.frozen as Partial<Frozen> | undefined;
  if (!stored || stored.currency !== currency || stored.forDate !== bill.date) return null;
  if (typeof stored.rateDate !== "string" || typeof stored.perEuro !== "object" || stored.perEuro === null) return null;
  return freeze(bill, currency, { perEuro: stored.perEuro, rateDate: stored.rateDate });
}

/** The rules' limit too. Well inside what a double holds exactly, even summed over bills. */
const maxAmount = 1_000_000_000_000;

function isAmount(value: unknown): value is number {
  return Number.isSafeInteger(value) && (value as number) >= 0 && (value as number) <= maxAmount;
}

export function sameIDs(a: unknown, b: string[]): boolean {
  return Array.isArray(a) && a.length === b.length && a.every((id, index) => id === b[index]);
}

export function sameTotals(a: unknown, b: Totals): boolean {
  const stored = a as Partial<Totals> | undefined;
  return stored?.spentMinor === b.spentMinor && sameBalances(stored.shares ?? {}, b.shares);
}

export function sameBalances(a: Record<string, number>, b: Record<string, number>): boolean {
  const keys = Object.keys(a);
  return keys.length === Object.keys(b).length && keys.every((key) => a[key] === b[key]);
}
