/**
 * Open bills, whose items each member claims for themselves (docs/specs/claiming.md), free of
 * Firebase. A port of the app's `BillClaims` and `BillSplit.byItem`: the two must give the same
 * shares, which the test vectors in test/claims.test.mjs check on both sides.
 */

export interface ClaimableBill {
  totalMinor?: unknown;
  paidBy?: unknown;
  items?: unknown;
  claims?: unknown;
  open?: unknown;
  shares?: unknown;
}

export interface ClaimItem {
  id: string;
  amountMinor: number;
  sharedBy: string[];
  [key: string]: unknown;
}

export interface ClaimedSplit {
  shares: Record<string, number>;
  /** The items with their claimers in `sharedBy`; one nobody claimed is the payer's. */
  items: ClaimItem[];
  /** Every item has someone. */
  isComplete: boolean;
}

/** Whether the function has claims to work out on this bill: open, or closed but not yet tidied up. */
export function hasClaims(bill: ClaimableBill): boolean {
  return bill.open === true || (typeof bill.claims === "object" && bill.claims !== null);
}

/**
 * The shares the claims make: each item among whoever claimed it, an unclaimed one on the payer,
 * and the rest of the total (tax, tip, a discount) in proportion. Claims by anyone who isn't a
 * member, of items that aren't on the bill, or that aren't lists of ids are ignored. Nil when the
 * bill isn't one that can be split.
 */
export function claimedSplit(id: string, bill: ClaimableBill, memberIds: ReadonlySet<string>): ClaimedSplit | null {
  const { totalMinor, paidBy } = bill;
  if (!Number.isSafeInteger(totalMinor) || typeof paidBy !== "string") return null;
  if (!Array.isArray(bill.items) || bill.items.length === 0) return null;
  const items: ClaimItem[] = [];
  for (const item of bill.items as Record<string, unknown>[]) {
    if (typeof item?.id !== "string" || !Number.isSafeInteger(item.amountMinor)) return null;
    items.push({ ...item, id: item.id, amountMinor: item.amountMinor as number, sharedBy: [] });
  }
  const known = new Set(items.map((item) => item.id));
  const claimers = new Map<string, Set<string>>();
  const claims = typeof bill.claims === "object" && bill.claims !== null ? (bill.claims as Record<string, unknown>) : {};
  for (const [uid, ids] of Object.entries(claims)) {
    if (!memberIds.has(uid) || !Array.isArray(ids)) continue;
    for (const itemID of ids) {
      if (typeof itemID !== "string" || !known.has(itemID)) continue;
      if (!claimers.has(itemID)) claimers.set(itemID, new Set());
      claimers.get(itemID)?.add(uid);
    }
  }
  let isComplete = true;
  const people = new Set([paidBy]);
  for (const item of items) {
    const owners = [...(claimers.get(item.id) ?? [])].sort(compare);
    if (owners.length === 0) isComplete = false;
    item.sharedBy = owners.length > 0 ? owners : [paidBy];
    for (const uid of item.sharedBy) people.add(uid);
  }
  const order = rotated([...people], id);
  const split = byItem(totalMinor as number, items, order);
  if (!split) return null;
  const shares: Record<string, number> = {};
  for (const [uid, share] of Object.entries(split)) if (share !== 0) shares[uid] = share;
  return { shares, items, isComplete };
}

/**
 * The people in an order of the bill's own, so leftover cents don't always land on the same
 * ones: by uid, starting from one picked by the bill's id with FNV-1a over its UTF-8 bytes.
 */
export function rotated(participants: string[], billID: string): string[] {
  if (participants.length === 0) return [];
  const sorted = [...participants].sort(compare);
  let hash = 0xcbf29ce484222325n;
  for (const byte of new TextEncoder().encode(billID)) {
    hash ^= BigInt(byte);
    hash = (hash * 0x100000001b3n) & 0xffffffffffffffffn;
  }
  const start = Number(hash % BigInt(sorted.length));
  return [...sorted.slice(start), ...sorted.slice(0, start)];
}

/** Each item equally among its people; whatever the total has beyond the items in proportion. */
export function byItem(total: number, items: ClaimItem[], participants: string[]): Record<string, number> | null {
  if (participants.length === 0) return null;
  const result = new Map<string, bigint>(participants.map((uid) => [uid, 0n]));
  let itemsTotal = 0n;
  for (const item of items) {
    const people = participants.filter((uid) => item.sharedBy.includes(uid));
    if (people.length === 0) return null;
    itemsTotal += BigInt(item.amountMinor);
    const split = splitSigned(BigInt(item.amountMinor), people.map((uid) => [uid, 1n]));
    if (!split) return null;
    for (const [uid, share] of split) result.set(uid, (result.get(uid) ?? 0n) + share);
  }
  const extra = BigInt(total) - itemsTotal;
  if (extra !== 0n) {
    // On a refund the subtotals are negative; their size is what counts.
    const weights: [string, bigint][] = participants.map((uid) => {
      const subtotal = result.get(uid) ?? 0n;
      const counts = itemsTotal < 0n ? subtotal < 0n : subtotal > 0n;
      return [uid, counts ? (subtotal < 0n ? -subtotal : subtotal) : 0n];
    });
    const nobody = weights.every(([, weight]) => weight === 0n);
    const split = splitSigned(extra, nobody ? participants.map((uid) => [uid, 1n]) : weights);
    if (!split) return null;
    for (const [uid, share] of split) result.set(uid, (result.get(uid) ?? 0n) + share);
  }
  const shares: Record<string, number> = {};
  for (const [uid, share] of result) shares[uid] = Number(share);
  return shares;
}

/**
 * The leftover cents rule on the total's size, its sign given back: everyone's share
 * truncated, then one unit each to the largest remainders, ties in the given order.
 */
function splitSigned(total: bigint, weights: [string, bigint][]): Map<string, bigint> | null {
  const sum = weights.reduce((acc, [, weight]) => acc + weight, 0n);
  if (sum === 0n) return null;
  const negative = total < 0n;
  const magnitude = negative ? -total : total;
  const parts = weights.map(([uid, weight], index) => ({ uid, index, share: (magnitude * weight) / sum, remainder: (magnitude * weight) % sum }));
  let left = magnitude - parts.reduce((acc, part) => acc + part.share, 0n);
  const byRemainder = [...parts].sort((a, b) => (a.remainder === b.remainder ? a.index - b.index : a.remainder > b.remainder ? -1 : 1));
  for (const part of byRemainder) {
    if (left === 0n) break;
    part.share += 1n;
    left -= 1n;
  }
  return new Map(parts.map((part) => [part.uid, negative ? -part.share : part.share]));
}

/** By UTF-16 code unit, which for the ASCII uids Firebase makes is the same as Swift's order. */
function compare(a: string, b: string): number {
  return a < b ? -1 : a > b ? 1 : 0;
}
