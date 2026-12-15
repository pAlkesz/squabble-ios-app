import Anthropic from "@anthropic-ai/sdk";
import { FieldValue, getFirestore } from "firebase-admin/firestore";
import * as functions from "firebase-functions/v1";
import { defineSecret } from "firebase-functions/params";
import { requireUid, serviceAccount } from "./common";

/**
 * The cloud receipt reader (docs/specs/receipt-scanning.md, "Claude (cloud)"): Claude Haiku
 * reads the photo, helped by the text the phone recognised, and returns the receipt's lines
 * with their amounts as printed. The app parses and checks the numbers; the model never adds
 * anything up. Nothing is stored but today's count, in users/{uid}/usage/receiptScans, which
 * goes with the account (deleteUserData deletes users/{uid} recursively).
 */

const anthropicKey = defineSecret("ANTHROPIC_API_KEY");

/** Mirrored in the app's ReceiptScanUsage.swift, which the scan page reads the count with. */
export const dailyLimit = 10;
const maxImages = 3;
/** A 1568 px JPEG is well under a megabyte; base64 adds a third. */
const maxImageLength = 2_000_000;
const maxTextLength = 20_000;
const maxLines = 200;
const extraKinds = ["serviceCharge", "tip", "discount", "rounding", "other"] as const;
/** What a line is, for its icon. Mirrored in the app's BillItem.Category; raw values are stored. */
export const lineCategories = [
  "food", "drinks", "alcohol", "coffee", "sweets", "groceries", "household",
  "clothing", "transport", "stay", "entertainment", "health", "other",
] as const;
/**
 * The app's languages: every line comes back translated into each, from the same call, so every
 * member reads the bill in their own. With more languages than a scan can quickly write, only the
 * scanner's would be filled here and the rest on first read (receipt-scanning.md, "Translating").
 */
export const translationLanguages = ["en", "hu"] as const;
type Translations = Partial<Record<(typeof translationLanguages)[number], string>>;

export interface ReceiptRequest {
  images: string[];
  text: string;
}

export interface ReceiptScan {
  merchant: string | null;
  /** What the place is ("Greek restaurant") in each app language, for a title when there's no name. */
  place: Translations;
  currency: string | null;
  /** The receipt's language, ISO 639-1. */
  language: string | null;
  lines: { name: string; quantity: number; amount: string; category: (typeof lineCategories)[number]; translations: Translations }[];
  extras: { kind: (typeof extraKinds)[number]; label: string; amount: string; translations: Translations }[];
  total: string | null;
}

/** The request's photos and text, or an error code saying what's wrong with them. */
export function parseRequest(data: unknown): ReceiptRequest | "invalid" {
  if (typeof data !== "object" || data === null) return "invalid";
  const { images, text } = data as { images?: unknown; text?: unknown };
  if (!Array.isArray(images) || images.length === 0 || images.length > maxImages) return "invalid";
  if (!images.every((image) => typeof image === "string" && image.length > 0 && image.length <= maxImageLength && /^[A-Za-z0-9+/=]+$/.test(image))) {
    return "invalid";
  }
  if (typeof text !== "string" || text.length > maxTextLength) return "invalid";
  return { images, text };
}

/** Today's count after one more scan, or null when the limit is reached. Days are UTC. */
export function nextCount(stored: unknown, today: string, limit = dailyLimit): number | null {
  const usage = (stored ?? {}) as { day?: unknown; count?: unknown };
  const count = usage.day === today && typeof usage.count === "number" ? usage.count : 0;
  return count >= limit ? null : count + 1;
}

export function utcDay(date: Date): string {
  return date.toISOString().slice(0, 10);
}

const nullableString = { anyOf: [{ type: "string" }, { type: "null" }] };
const translationsSchema = {
  type: "object",
  additionalProperties: false,
  required: [...translationLanguages],
  properties: Object.fromEntries(translationLanguages.map((language) => [language, nullableString])),
};

export const receiptSchema = {
  type: "object",
  additionalProperties: false,
  required: ["merchant", "place", "currency", "language", "lines", "extras", "total"],
  properties: {
    merchant: nullableString,
    place: translationsSchema,
    currency: nullableString,
    language: nullableString,
    lines: {
      type: "array",
      items: {
        type: "object",
        additionalProperties: false,
        required: ["name", "quantity", "amount", "category", "translations"],
        properties: {
          name: { type: "string" },
          quantity: { type: "integer" },
          amount: { type: "string" },
          category: { type: "string", enum: [...lineCategories] },
          translations: translationsSchema,
        },
      },
    },
    extras: {
      type: "array",
      items: {
        type: "object",
        additionalProperties: false,
        required: ["kind", "label", "amount", "translations"],
        properties: {
          kind: { type: "string", enum: [...extraKinds] },
          label: { type: "string" },
          amount: { type: "string" },
          translations: translationsSchema,
        },
      },
    },
    total: nullableString,
  },
};

const instructions = `You read photographed shop and restaurant receipts, often Hungarian, for a bill-splitting app.
The text recognised on the phone is given too: use it to read small print, but trust the photo for which price belongs to which item.
Copy every amount exactly as printed, digits and separators included. Never calculate, convert or round anything.
- merchant: the shop or restaurant's name as printed, or null if there's none or you can't read it. Only the name: never a note about it.
- place: what kind of place it is, short, in English (en) and Hungarian (hu): "Greek restaurant" / "Görög étterem", "Supermarket" / "Szupermarket".
- currency: the ISO 4217 code (HUF for Ft, EUR for €), or null if you can't tell.
- language: the receipt's language as a two-letter ISO 639-1 code (hu, en, it, de), or null.
- lines: everything bought, in order. For "2 db x 1 490" or "3 x Beer", quantity is the count and amount is the whole line's price. A weighed or measured item (1,25 kg) has quantity 1. A discount printed right under an item is taken off that item: give the item's price after it.
  Each line also gets a category: food (meals, starters, snacks), drinks (soft drinks, water, juice), alcohol, coffee (and tea), sweets (desserts, cakes, ice cream), groceries (shop food to take home), household, clothing, transport (fuel, tickets, parking), stay (rooms, accommodation), entertainment (tickets, games, events), health (pharmacy), or other.
- extras: service charge (szervizdíj), tip (borravaló), a discount on the whole bill, rounding (kerekítés), and anything else added to or taken off the total, each with its printed amount; a discount or a rounding down starts with "-".
- total: the amount to pay (összesen, fizetendő, végösszeg, total), or null.
Leave out VAT summaries (ÁFA), payment and card lines, cash given and change, and the VAT letters printed after prices (A, B, C, 5%, 27%).
Copy names and labels as printed. Then give each line and extra its translations: what it is in English (en) and in Hungarian (hu), the way a menu would say it, short, with abbreviations spelled out ("CSIRKEMELL FIL." is "Chicken breast fillet"). Keep brand names as they are. Null for the receipt's own language.
If the photo isn't a receipt, return no lines.`;

/** The name without a note the model may add about it, like "(name not clearly legible)". */
export function merchantName(value: unknown): string | null {
  if (typeof value !== "string" || value.trim() === "") return null;
  const name = value.slice(0, 120);
  const note = /\s*[([][^)\]]*\b(legib|illegib|unclear|unreadable|readable|partial|uncertain|unknown|not clear)[^)\]]*[)\]]\s*/gi;
  const cleaned = name.replace(note, " ").replace(/\s+/g, " ").trim().slice(0, 80);
  if (cleaned === "" || /^(unknown|illegible|unreadable|n\/a)$/i.test(cleaned)) return null;
  return cleaned;
}

/** Keeps a model's answer to the shape and sizes the app expects. */
export function cleanScan(value: unknown): ReceiptScan | null {
  if (typeof value !== "object" || value === null) return null;
  const raw = value as Record<string, unknown>;
  const text = (item: unknown, max = 200) => (typeof item === "string" ? item.slice(0, max) : "");
  const nullable = (item: unknown, max = 200) => (typeof item === "string" && item.trim() !== "" ? item.slice(0, max) : null);
  const list = (item: unknown) => (Array.isArray(item) ? item.slice(0, maxLines) : []);
  // Only real translations: a blank, or the printed name again, is none.
  const translations = (item: unknown, printed: string): Translations => {
    const raw = typeof item === "object" && item !== null ? (item as Record<string, unknown>) : {};
    const result: Translations = {};
    for (const language of translationLanguages) {
      const value = typeof raw[language] === "string" ? (raw[language] as string).trim().slice(0, 80) : "";
      if (value !== "" && value.toLocaleLowerCase() !== printed.trim().toLocaleLowerCase()) result[language] = value;
    }
    return result;
  };
  const lines = list(raw.lines)
    .filter((line): line is Record<string, unknown> => typeof line === "object" && line !== null)
    .map((line) => ({
      name: text(line.name, 80),
      quantity: Number.isInteger(line.quantity) ? Math.min(Math.max(line.quantity as number, 1), 99) : 1,
      amount: text(line.amount, 40),
      category: lineCategories.includes(line.category as (typeof lineCategories)[number]) ? (line.category as (typeof lineCategories)[number]) : "other",
      translations: translations(line.translations, text(line.name, 80)),
    }));
  const extras = list(raw.extras)
    .filter((extra): extra is Record<string, unknown> => typeof extra === "object" && extra !== null)
    .map((extra) => ({
      kind: extraKinds.includes(extra.kind as (typeof extraKinds)[number]) ? (extra.kind as (typeof extraKinds)[number]) : "other",
      label: text(extra.label, 80),
      amount: text(extra.amount, 40),
      translations: translations(extra.translations, text(extra.label, 80)),
    }));
  const currency = nullable(raw.currency, 3);
  const language = nullable(raw.language, 10);
  return {
    merchant: merchantName(raw.merchant),
    place: translations(raw.place, ""),
    currency: currency && /^[A-Za-z]{3}$/.test(currency) ? currency.toUpperCase() : null,
    language: language && /^[A-Za-z]{2}$/.test(language) ? language.toLowerCase() : null,
    lines,
    extras,
    total: nullable(raw.total, 40),
  };
}

async function read(request: ReceiptRequest, apiKey: string): Promise<ReceiptScan> {
  const client = new Anthropic({ apiKey });
  const response = await client.messages.create({
    model: "claude-haiku-5-5",
    max_tokens: 8000,
    system: instructions,
    // Copying a receipt needs care, not deep thought.
    output_config: { effort: "low", format: { type: "json_schema", schema: receiptSchema } },
    messages: [
      {
        role: "user",
        content: [
          ...request.images.map((data) => ({ type: "image" as const, source: { type: "base64" as const, media_type: "image/jpeg" as const, data } })),
          { type: "text", text: `Text recognised on the phone:\n\n${request.text || "(none)"}` },
        ],
      },
    ],
  });
  if (response.stop_reason !== "end_turn") {
    functions.logger.warn("Receipt reading stopped early", { stopReason: response.stop_reason });
    throw new functions.https.HttpsError("internal", "unreadable");
  }
  const answer = response.content.find((block) => block.type === "text");
  let parsed: unknown = null;
  try {
    parsed = answer && answer.type === "text" ? JSON.parse(answer.text) : null;
  } catch {
    parsed = null;
  }
  const scan = cleanScan(parsed);
  if (!scan) throw new functions.https.HttpsError("internal", "unreadable");
  functions.logger.info("Read a receipt", { lines: scan.lines.length, usage: response.usage });
  return scan;
}

export const parseReceipt = functions
  .runWith({
    serviceAccount,
    secrets: [anthropicKey],
    // Only the real app may spend the budget. The emulator has no App Check.
    enforceAppCheck: process.env.FUNCTIONS_EMULATOR !== "true",
    timeoutSeconds: 120,
    memory: "512MB",
  })
  .https.onCall(async (data, context) => {
    const uid = requireUid(context);
    const request = parseRequest(data);
    if (request === "invalid") throw new functions.https.HttpsError("invalid-argument", "Send one to three JPEG pages and their text.");

    const db = getFirestore();
    const usage = db.doc(`users/${uid}/usage/receiptScans`);
    const today = utcDay(new Date());
    await db.runTransaction(async (transaction) => {
      const count = nextCount((await transaction.get(usage)).data(), today);
      if (count === null) throw new functions.https.HttpsError("resource-exhausted", "daily-limit");
      transaction.set(usage, { day: today, count });
    });

    try {
      const scan = await read(request, anthropicKey.value());
      if (scan.lines.length === 0) throw new functions.https.HttpsError("failed-precondition", "not-a-receipt");
      return scan;
    } catch (error) {
      // A scan that read nothing doesn't count.
      await usage.update({ count: FieldValue.increment(-1) }).catch(() => undefined);
      if (error instanceof functions.https.HttpsError) throw error;
      if (error instanceof Anthropic.APIConnectionError || error instanceof Anthropic.RateLimitError || error instanceof Anthropic.InternalServerError) {
        functions.logger.warn("Claude unavailable", { error: String(error) });
        throw new functions.https.HttpsError("internal", "busy");
      }
      functions.logger.error("Receipt reading failed", error);
      throw new functions.https.HttpsError("internal", "unreadable");
    }
  });
