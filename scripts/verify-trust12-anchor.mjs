// SPDX-License-Identifier: BSD-3-Clause
//
// Every-change check of the TRUST 1.2 anchor (see scripts/lib/trust12-anchor.mjs). It needs
// the full Git history and nothing else: no build, prover, or network access.
//
// Usage:
//   node scripts/verify-trust12-anchor.mjs              anchor is an ancestor; pinned files are the anchor's bytes
//   node scripts/verify-trust12-anchor.mjs --self-test  the comparison rejects each kind of drift

import { execFileSync } from "node:child_process";
import { readFileSync } from "node:fs";
import { dirname, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { TRUST12_ANCHOR_COMMIT, anchorPolicySentences, comparePinnedEntries, disclosureFailures, pinnedFiles,
  verifyTrust12Anchor } from "./lib/trust12-anchor.mjs";

const root = resolve(dirname(fileURLToPath(import.meta.url)), "..");

if (process.argv.includes("--self-test")) {
  const entry = (blob, mode = "100644") => ({ mode, type: "blob", blob });
  const anchor = new Map([
    ...pinnedFiles.map((path, index) => [path, entry(String(index).padStart(40, "0"))]),
    ["evidence/trust12/record.json", entry("a".repeat(40))],
  ]);
  const identical = new Map([...anchor].map(([path, value]) => [path, { ...value }]));
  if (comparePinnedEntries(anchor, identical, "fixture").length !== 0) throw new Error("self-test: identical inventory rejected");
  const controls = [
    ["changed byte", (map) => { map.get("evidence/trust12/record.json").blob = "b".repeat(40); }],
    ["removed record", (map) => { map.delete("evidence/trust12/record.json"); }],
    ["removed receipt", (map) => { map.delete(pinnedFiles[0]); }],
    ["added record", (map) => { map.set("evidence/trust12/new.json", entry("c".repeat(40))); }],
    ["mode change", (map) => { map.get(pinnedFiles[1]).mode = "100755"; }],
  ];
  for (const [label, mutate] of controls) {
    const changed = new Map([...anchor].map(([path, value]) => [path, { ...value }]));
    mutate(changed);
    if (comparePinnedEntries(anchor, changed, "fixture").length === 0) throw new Error(`self-test did not reject ${label}`);
  }
  const incompleteAnchor = new Map(anchor);
  incompleteAnchor.delete(pinnedFiles[2]);
  if (comparePinnedEntries(incompleteAnchor, incompleteAnchor, "fixture").length === 0) {
    throw new Error("self-test did not reject an anchor without a pinned receipt");
  }
  // Disclosure controls run on the committed documents with one edit applied in memory.
  const read = (path) => readFileSync(resolve(root, path), "utf8");
  const atAnchor = (path) => execFileSync("git", ["show", `${TRUST12_ANCHOR_COMMIT}:${path}`], { cwd: root, encoding: "utf8" });
  const anchorPolicy = atAnchor("scripts/lib/trust12-policy.mjs");
  const anchorNotes = atAnchor("evidence/trust12/release-notes.md");
  const sentences = anchorPolicySentences(anchorPolicy, anchorNotes);
  if (disclosureFailures(read, sentences).length !== 0) throw new Error("self-test: committed public claim documents rejected");
  if (disclosureFailures(read, []).length === 0) throw new Error("self-test did not reject an empty disclosure sentence list");
  let emptied = false;
  try { anchorPolicySentences(anchorPolicy.replace(/export const deferralDisclosure = '[^']+';/, "export const deferralDisclosure = '';"), anchorNotes); }
  catch { emptied = true; }
  if (!emptied) throw new Error("self-test did not reject an emptied anchor policy sentence");
  const disclosureControls = [
    ["anchor commit removed", "README.md", (text) => text.replaceAll(TRUST12_ANCHOR_COMMIT, "a later commit")],
    ["claim boundary removed", "evidence/known-limitations.md", (text) => text.replace(/bounded\s+implementation\s+evidence/g, "implementation evidence")],
    ["draft claim boundary removed", "docs/ERC-DRAFT.md", (text) => text.replace(/abstract\s+model\s+verified/g, "abstract model")],
    ["policy sentence removed", "evidence/claim-matrix.md", (text) => text.replace("TRUST 1.2 shipping exceptions: none.", "")],
  ];
  for (const [label, path, edit] of disclosureControls) {
    const edited = (name) => (name === path ? edit(read(name)) : read(name));
    if (disclosureFailures(edited, sentences).length === 0) throw new Error(`self-test did not reject ${label}`);
  }
  console.log(`TRUST 1.2 anchor self-test PASS: ${controls.length + 1} drift kinds, ${disclosureControls.length} disclosure removals, and 2 sentence-source defects rejected`);
  process.exit(0);
}

try {
  console.log(JSON.stringify(verifyTrust12Anchor(root), null, 2));
} catch (error) {
  console.error(error.message);
  process.exit(1);
}
