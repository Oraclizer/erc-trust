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
// identifiers, and an anchor definition it no longer declares is retired only when its target
// file is no longer tracked, or when its anchor text no longer occurs as the definition expects
// and the campaign lists it under `retired`. The controls of that rule run on campaigns built from
// one anchor definition, so they do not depend on what the current campaign keeps.

import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { existsSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import {
  campaignSuccessionControlFailures,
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
const problems = campaignSuccessionFailures({
  anchorDefinitions: anchorCampaign.definitions,
  currentDefinitions: current.definitions,
  retired: current.retired ?? [],
  trackedPaths: tracked,
  readSource: (path) => (existsSync(resolve(root, path)) ? readFileSync(resolve(root, path), "utf8") : null),
});
check(problems.length === 0, problems.join("\n"));
const declared = new Set(current.definitions.map((definition) => definition.id));
const retired = anchorCampaign.definitions.filter((definition) => !declared.has(definition.id));
const declaredRetired = (current.retired ?? []).length;

// Controls of the succession rule: the rewritten-code reproduction is accepted, and a retirement
// while the anchor text is intact, a changed definition under a kept identifier, and an undeclared
// retirement are rejected (scripts/lib/mutation-campaign.mjs).
const controlFailures = campaignSuccessionControlFailures(anchorCampaign.definitions);
check(controlFailures.length === 0, `mutation campaign succession controls failed: ${controlFailures.join("; ")}`);

console.log(`mutation definition binding self-test PASS: the anchor receipt binds the anchor campaign of ${anchorCampaign.definitions.length} faults; six direct and one correlated definition-drift negatives rejected; the current campaign of ${current.definitions.length} faults has its canonical hash, keeps every anchor definition it declares unchanged, and retires ${retired.length} anchor faults (${declaredRetired} declared under retired, the others with their untracked targets); seven succession controls behave as required`);
