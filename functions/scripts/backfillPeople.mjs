// Builds every user's People list from the squabbles that existed before `linkPeople`
// (docs/specs/people.md, "Backfill"). Safe to run again.
//
//   Emulator:   FIRESTORE_EMULATOR_HOST=127.0.0.1:8080 node scripts/backfillPeople.mjs demo-squabble
//   Production: with application default credentials (gcloud auth application-default login),
//               node scripts/backfillPeople.mjs <project-id>
import { createRequire } from "node:module";

const projectId = process.argv[2];
if (!projectId) {
  console.error("Usage: node scripts/backfillPeople.mjs <project-id>");
  process.exit(1);
}
const require = createRequire(import.meta.url);
const { initializeApp } = require("firebase-admin/app");
const { getFirestore } = require("firebase-admin/firestore");
const { linkAllPeople } = require("../lib/people.js");

initializeApp({ projectId });
const result = await linkAllPeople(getFirestore());
console.log(`Linked ${result.pairs} pairs across ${result.groups} squabbles.`);
