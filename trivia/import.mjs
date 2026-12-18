// Loads the Objection! question bank into Firestore: `trivia/{id}` plus `triviaMeta/index`, the
// list of ids `objectToBill` picks from (docs/specs/games.md, "Questions"). Questions no longer
// in the file are removed from the bank.
//
//   node trivia/import.mjs [file]          the local emulator (default file: trivia/bank.json,
//                                          else trivia/sample.json)
//   node trivia/import.mjs [file] --live   the live project; needs GOOGLE_APPLICATION_CREDENTIALS
//
// The full bank is gitignored: the repo is public, and a public bank is a public answer key.
import { existsSync, readFileSync } from "node:fs";
import { createRequire } from "node:module";
import { fileURLToPath } from "node:url";

const require = createRequire(new URL("../functions/package.json", import.meta.url));
const languages = ["en", "hu"];

/** Problems with a bank, by question; empty when it can be imported. */
export function problems(questions) {
  const found = [];
  const ids = new Set();
  if (!Array.isArray(questions)) return ["The bank must be a list of questions."];
  for (const [index, q] of questions.entries()) {
    const where = `#${index} (${q?.id ?? "no id"})`;
    if (typeof q?.id !== "string" || !/^[a-z0-9-]{1,64}$/.test(q.id)) found.push(`${where}: id must be a-z, 0-9 and -`);
    else if (ids.has(q.id)) found.push(`${where}: duplicate id`);
    ids.add(q?.id);
    if (!Number.isInteger(q?.correct) || q.correct < 0 || q.correct > 3) found.push(`${where}: correct must be 0–3`);
    if (typeof q?.category !== "string") found.push(`${where}: no category`);
    if (typeof q?.source !== "string" || !q.source.startsWith("https://")) found.push(`${where}: source must be an https URL`);
    for (const language of languages) {
      const side = q?.[language];
      if (typeof side?.question !== "string" || side.question.length === 0 || side.question.length > 200) found.push(`${where}: ${language} question missing or over 200 characters`);
      if (!Array.isArray(side?.choices) || side.choices.length !== 4 || !side.choices.every((c) => typeof c === "string" && c.length > 0 && c.length <= 60)) {
        found.push(`${where}: ${language} needs 4 choices of up to 60 characters`);
      } else if (new Set(side.choices).size !== 4) found.push(`${where}: ${language} choices repeat`);
    }
  }
  return found;
}

/** Writes the bank, replacing whatever was there. */
export async function importTrivia(db, questions) {
  const found = problems(questions);
  if (found.length > 0) throw new Error(`The bank has problems:\n${found.join("\n")}`);
  const existing = await db.collection("trivia").listDocuments();
  const keep = new Set(questions.map((q) => q.id));
  const writer = db.bulkWriter();
  for (const q of questions) {
    writer.set(db.doc(`trivia/${q.id}`), { category: q.category, source: q.source, correct: q.correct, en: q.en, hu: q.hu });
  }
  for (const ref of existing) if (!keep.has(ref.id)) writer.delete(ref);
  await writer.close();
  await db.doc("triviaMeta/index").set({ ids: [...keep] });
  return questions.length;
}

export function defaultBank() {
  const bank = fileURLToPath(new URL("./bank.json", import.meta.url));
  return existsSync(bank) ? bank : fileURLToPath(new URL("./sample.json", import.meta.url));
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const live = process.argv.includes("--live");
  const file = process.argv.slice(2).find((arg) => !arg.startsWith("--")) ?? defaultBank();
  if (!live) process.env.FIRESTORE_EMULATOR_HOST = "127.0.0.1:8080";
  const { initializeApp } = require("firebase-admin/app");
  const { getFirestore } = require("firebase-admin/firestore");
  initializeApp({ projectId: live ? "squabble-9c1df" : "demo-squabble" });
  const count = await importTrivia(getFirestore(), JSON.parse(readFileSync(file, "utf8")));
  console.log(`Imported ${count} questions from ${file} into ${live ? "the live project" : "the emulator"}.`);
}
