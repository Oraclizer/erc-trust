// SPDX-License-Identifier: BSD-3-Clause
//
// Negative controls of the mutation-definition binding.
//
// The committed receipt (evidence/mutation-results.json) is the campaign receipt of the TRUST 1.2
// anchor commit, so it is compared with the campaign of that commit, read from Git. The current
// campaign (scripts/mutation-campaign-v1.json) is run in full by the Mutation campaign job whenever
// its inputs change; here it must carry its canonical hash and succeed the anchor campaign
// (campaignSuccessionFailures in scripts/lib/mutation-campaign.mjs): every definition it keeps
// under an anchor identifier is the anchor definition unchanged, it may add definitions under new
// identifiers, and every anchor definition it no longer declares must mutate a file that is no
// longer tracked, so a definition whose target is still in the tree cannot be dropped.

import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import {
  campaignSuccessionFailures,
  canonicalMutationDefinitionsSha256,
  validateMutationDefinitionBinding,
} from "./lib/mutation-campaign.mjs";
import { TRUST12_ANCHOR_COMMIT } from "./lib/trust12-anchor.mjs";

const root = resolve(dirname(fileURLToPath(import.meta.url)), "..");
const campaignPath = "scripts/mutation-campaign-v1.json";
const anchorCampaignText = execFileSync("git", ["show", `${TRUST12_ANCHOR_COMMIT}:${campaignPath}`], {
  cwd: root,
  encoding: "utf8",
  maxBuffer: 64 * 1024 * 1024,
});
const anchorCampaign = JSON.parse(anchorCampaignText);
const current = JSON.parse(readFileSync(resolve(root, campaignPath), "utf8"));
const tracked = new Set(execFileSync("git", ["ls-files", "-z"], { cwd: root, encoding: "utf8", maxBuffer: 64 * 1024 * 1024 })
  .split("\0")
  .filter(Boolean));
const rebind = resolve(root, "evidence/mutation-definition-rebind-v1.json");
const receipt = JSON.parse(readFileSync(resolve(root, "evidence/mutation-results.json"), "utf8"));
const check = (condition, message) => { if (!condition) throw new Error(message); };

const work = mkdtempSync(join(tmpdir(), "erc-trust-mutation-binding-"));
try {
  const manifest = join(work, "anchor-campaign.json");
  writeFileSync(manifest, anchorCampaignText, "utf8");
  const validate = (value, manifestPath = manifest, rebindPath = rebind) =>
    validateMutationDefinitionBinding(value, root, manifestPath, rebindPath, check);
  const expectRejected = (mutate, label) => {
    const value = structuredClone(receipt);
    mutate(value);
    assert.throws(() => validate(value), label);
  };

  validate(receipt);
  expectRejected((value) => { value.campaignDefinition[0].old += " "; }, "old anchor drift");
  expectRejected((value) => { value.campaignDefinition[0].new += " "; }, "replacement drift");
  expectRejected((value) => { value.campaignDefinition[0].file = "implementation/src/Other.sol"; }, "target drift");
  expectRejected((value) => { value.campaignDefinition[0].expectedOccurrences += 1; }, "occurrence drift");
  expectRejected((value) => { value.campaignDefinition[0].detector.test += "Changed"; }, "detector drift");
  expectRejected((value) => { value.campaignDefinitionSha256 = "0".repeat(64); }, "campaign hash drift");

  const changedManifest = JSON.parse(anchorCampaignText);
  const changedReceipt = structuredClone(receipt);
  const changedRebind = JSON.parse(readFileSync(rebind, "utf8"));
  changedManifest.definitions[0].new += " ";
  const changedHash = canonicalMutationDefinitionsSha256(changedManifest.definitions);
  changedManifest.campaignDefinitionSha256 = changedHash;
  changedReceipt.campaignDefinition = changedManifest.definitions;
  changedReceipt.campaignDefinitionSha256 = changedHash;
  changedRebind.campaignDefinitionSha256 = changedHash;
  // The current receipt is a new nonlegacy campaign and may legitimately carry a new definition set.
  // Recast the correlated fixture as a claim to the frozen legacy head so the immutable legacy
  // constants, rather than current Git object reachability, must reject the coordinated drift.
  changedReceipt.candidateInput.gitHead = changedRebind.receiptGitHead;
  const changedManifestPath = join(work, "campaign.json");
  const rebindPath = join(work, "rebind.json");
  writeFileSync(changedManifestPath, JSON.stringify(changedManifest), "utf8");
  writeFileSync(rebindPath, JSON.stringify(changedRebind), "utf8");
  assert.throws(
    () => validate(changedReceipt, changedManifestPath, rebindPath),
    "correlated manifest, receipt, and rebind drift must not inherit legacy results",
  );
} finally {
  rmSync(work, { recursive: true, force: true });
}

check(current.schema === anchorCampaign.schema && current.algorithm === anchorCampaign.algorithm,
  "current mutation campaign schema or algorithm differs from the anchor campaign");
check(Array.isArray(current.definitions) && current.definitions.length > 0, "current mutation campaign is empty");
check(current.campaignDefinitionSha256 === canonicalMutationDefinitionsSha256(current.definitions),
  "current mutation campaign hash is not the canonical hash of its definitions");
const succession = (definitions) => campaignSuccessionFailures(anchorCampaign.definitions, definitions, tracked);
const problems = succession(current.definitions);
check(problems.length === 0, problems.join("\n"));
const declared = new Set(current.definitions.map((definition) => definition.id));
const retired = anchorCampaign.definitions.filter((definition) => !declared.has(definition.id));

// Controls of the succession rule on copies of the current campaign: dropping a definition whose
// target is still tracked, changing the replacement or the detector of a kept definition, and
// adding a definition under a new identifier.
const anchorIds = new Set(anchorCampaign.definitions.map((definition) => definition.id));
const kept = current.definitions.find((definition) => anchorIds.has(definition.id) && tracked.has(definition.file));
check(kept !== undefined, "no current definition is shared with the anchor campaign");
const withKept = (mutate) => current.definitions.map((definition) => {
  if (definition.id !== kept.id) return definition;
  const changed = structuredClone(definition);
  mutate(changed);
  return changed;
});
const reportsKept = (definitions, pattern) => succession(definitions).some((problem) => problem.includes(kept.id) && pattern.test(problem));
check(reportsKept(current.definitions.filter((definition) => definition.id !== kept.id), /still tracked/),
  "a dropped definition whose target is still tracked must be rejected");
check(reportsKept(withKept((definition) => { definition.new += " "; }), /differs from its definition/),
  "a changed replacement under a kept identifier must be rejected");
const otherDetector = current.definitions.find((definition) => definition.detector.test !== kept.detector.test)?.detector.test;
check(otherDetector !== undefined, "the current campaign has a single detector test");
check(reportsKept(withKept((definition) => { definition.detector.test = otherDetector; }), /differs from its definition/),
  "a changed detector under a kept identifier must be rejected");
const added = { ...structuredClone(kept), id: `${kept.id}-SUCCESSOR-CONTROL` };
check(!anchorIds.has(added.id) && succession([...current.definitions, added]).length === 0,
  "a definition under a new identifier must be accepted");

console.log(`mutation definition binding self-test PASS: the anchor receipt binds the anchor campaign of ${anchorCampaign.definitions.length} faults; six direct and one correlated definition-drift negatives rejected; the current campaign of ${current.definitions.length} faults has its canonical hash, keeps every anchor definition it declares unchanged, and retires ${retired.length} anchor faults with their untracked targets; a dropped tracked target, a changed replacement, and a changed detector rejected, and a new identifier accepted`);
