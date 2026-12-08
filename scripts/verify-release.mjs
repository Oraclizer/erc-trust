// SPDX-License-Identifier: BSD-3-Clause

import { createHash } from "node:crypto";
import { execFileSync } from "node:child_process";
import { existsSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { campaignSuccessionFailures, validateMutationDefinitionBinding } from "./lib/mutation-campaign.mjs";
import { TRUST12_ANCHOR_COMMIT } from "./lib/trust12-anchor.mjs";

const root = resolve(dirname(fileURLToPath(import.meta.url)), "..");
const manifestPath = resolve(root, "evidence", "release-manifest.json");
const manifest = JSON.parse(readFileSync(manifestPath, "utf8"));
const evidenceModePath = resolve(root, "evidence", "evidence-mode.json");
const evidenceMode = existsSync(evidenceModePath)
  ? JSON.parse(readFileSync(evidenceModePath, "utf8"))
  : null;
const failures = [];
const modeArgument = process.argv.find((argument) => argument.startsWith("--mode="));
const mode = modeArgument?.slice("--mode=".length) ?? "full";
const sha256 = (data) => createHash("sha256").update(data).digest("hex");
const canonicalTextBytes = (absolute) =>
  Buffer.from(
    readFileSync(absolute, "utf8").replace(/\r\n?/g, "\n"),
    "utf8",
  );

if (!new Set(["pr", "full"]).has(mode)) {
  failures.push(`unsupported verification mode: ${mode}`);
}
if (manifest.candidate !== "0.2.0-candidate.1") {
  failures.push(`unexpected candidate: ${manifest.candidate}`);
}
if (evidenceMode?.schema !== "erc-trust-evidence-mode-v1") {
  failures.push("evidence mode identity drift");
}
if (manifest.sourceTree.scope !== "protected-release-inputs-v1") {
  failures.push(`unsupported source-tree scope: ${manifest.sourceTree.scope}`);
}
if (manifest.sourceTree.algorithm !== "sha256-canonical-utf8-lf-lines-v1") {
  failures.push(`unsupported source-tree algorithm: ${manifest.sourceTree.algorithm}`);
}

for (const [path, expected] of Object.entries(manifest.sourceTree.files)) {
  const absolute = resolve(root, path);
  if (!existsSync(absolute)) {
    failures.push(`missing: ${path}`);
    continue;
  }
  const actual = sha256(canonicalTextBytes(absolute));
  if (actual !== expected) failures.push(`hash mismatch: ${path}`);
}

const rootHash = sha256(
  Object.keys(manifest.sourceTree.files)
    .sort()
    .map((path) => `${manifest.sourceTree.files[path]}  ${path}\n`)
    .join(""),
);
if (mode === "full" && rootHash !== manifest.sourceTree.root) {
  failures.push("source tree root mismatch");
}

const artifact = JSON.parse(
  readFileSync(resolve(root, manifest.trustToken.artifact), "utf8"),
);
const creation = Buffer.from(artifact.bytecode.object.slice(2), "hex");
const runtime = Buffer.from(artifact.deployedBytecode.object.slice(2), "hex");
if (sha256(creation) !== manifest.trustToken.creationSha256) {
  failures.push("creation bytecode mismatch");
}
if (sha256(runtime) !== manifest.trustToken.runtimeSha256) {
  failures.push("runtime bytecode mismatch");
}
if (runtime.length > 24576) failures.push(`EIP-170 overflow: ${runtime.length}`);
for (const [key, expected] of Object.entries(manifest.profileRuntimes ?? {})) {
  const profileArtifact = JSON.parse(readFileSync(resolve(root, expected.artifact), "utf8"));
  const profileCreation = Buffer.from(profileArtifact.bytecode.object.slice(2), "hex");
  const profileRuntime = Buffer.from(profileArtifact.deployedBytecode.object.slice(2), "hex");
  if (sha256(profileCreation) !== expected.creationSha256 || profileCreation.length !== expected.creationBytes) failures.push(`${key} creation bytecode mismatch`);
  if (sha256(profileRuntime) !== expected.runtimeSha256 || profileRuntime.length !== expected.runtimeBytes) failures.push(`${key} runtime bytecode mismatch`);
  if (profileRuntime.length > 24576) failures.push(`EIP-170 overflow: ${key} ${profileRuntime.length}`);
}

// Receipts bind the source root of implementation/src, implementation/test, and foundry.toml.
// A successor receipt under evidence/successor/ takes precedence over the TRUST 1.2 anchor
// receipt at the original path. A receipt is compared with this build only when it binds the
// current source root; otherwise the lane is pending and the lane index decides whether that
// is acceptable (never in release mode).
const mutationInputs = execFileSync(
  "git",
  ["ls-files", "-z", "implementation/src", "implementation/test", "foundry.toml"],
  { cwd: root, encoding: "utf8" },
).split("\0").filter(Boolean).sort();
const currentSourceRoot = sha256(Buffer.from(
  mutationInputs.map((path) => `${sha256(readFileSync(resolve(root, path)))}  ${path}\n`).join(""),
  "utf8",
));
const receiptPath = (name) => {
  const successor = resolve(root, "evidence", "successor", name);
  return existsSync(successor) ? successor : resolve(root, "evidence", name);
};
const deterministicPath = receiptPath("deterministic-build.json");
const deterministicReceipt = existsSync(deterministicPath) ? JSON.parse(readFileSync(deterministicPath, "utf8")) : null;
if (deterministicReceipt === null) {
  console.log("deterministic build receipt absent: lane pending, governed by evidence/current-profile-release-index-v3.json");
} else if (deterministicReceipt.candidateInput?.sourceRootSha256 !== currentSourceRoot) {
  if (evidenceMode?.mode === "release") {
    failures.push("release mode: the deterministic build receipt binds a different source root");
  } else {
    console.log("deterministic build receipt binds a different source root: lane pending until the Last Call freeze, governed by evidence/current-profile-release-index-v3.json");
  }
} else {
  const deterministic = deterministicReceipt;
  for (const [key, expected] of Object.entries(manifest.profileRuntimes ?? {})) {
    for (const [name, build] of [["buildA", deterministic.buildA], ["buildB", deterministic.buildB]]) {
      const subject = build.subjects?.[key];
      if (!subject || subject.runtimeSha256 !== expected.runtimeSha256 || subject.creationSha256 !== expected.creationSha256) {
        failures.push(`deterministic ${name} ${key} identity mismatch`);
      }
    }
  }
  for (const [name, build] of [["buildA", deterministic.buildA], ["buildB", deterministic.buildB]]) {
    if (build.creationSha256 !== sha256(creation) || build.creationBytes !== creation.length) {
      failures.push(`deterministic ${name} creation identity mismatch`);
    }
    if (build.runtimeSha256 !== sha256(runtime) || build.runtimeBytes !== runtime.length) {
      failures.push(`deterministic ${name} runtime identity mismatch`);
    }
  }
  if (
    deterministic.buildA.creationSha256 !== deterministic.buildB.creationSha256
    || deterministic.buildA.runtimeSha256 !== deterministic.buildB.runtimeSha256
  ) failures.push("deterministic build pair mismatch");
}

// The current campaign succeeds the campaign of the TRUST 1.2 anchor commit, read from Git: a
// definition that keeps an anchor identifier is the anchor definition unchanged, definitions under
// new identifiers may be added, and a retired anchor definition targets a file that is no longer
// tracked (scripts/lib/mutation-campaign.mjs). Two controls on copies of the current campaign show
// that a changed replacement and a changed detector under a kept identifier are reported.
const currentCampaignPath = resolve(root, "scripts", "mutation-campaign-v1.json");
const currentCampaign = JSON.parse(readFileSync(currentCampaignPath, "utf8"));
const anchorCampaignText = execFileSync("git", ["show", `${TRUST12_ANCHOR_COMMIT}:scripts/mutation-campaign-v1.json`], {
  cwd: root,
  encoding: "utf8",
  maxBuffer: 64 * 1024 * 1024,
});
const anchorCampaign = JSON.parse(anchorCampaignText);
const trackedPaths = new Set(execFileSync("git", ["ls-files", "-z"], {
  cwd: root,
  encoding: "utf8",
  maxBuffer: 64 * 1024 * 1024,
}).split("\0").filter(Boolean));
for (const problem of campaignSuccessionFailures(anchorCampaign.definitions, currentCampaign.definitions, trackedPaths)) {
  failures.push(`mutation campaign succession: ${problem}`);
}
{
  const anchorIds = new Set(anchorCampaign.definitions.map((definition) => definition.id));
  const kept = currentCampaign.definitions.find((definition) => anchorIds.has(definition.id));
  const otherDetector = kept === undefined
    ? undefined
    : currentCampaign.definitions.find((definition) => definition.detector.test !== kept.detector.test)?.detector.test;
  for (const [label, mutate] of [
    ["replacement", (definition) => { definition.new += " "; }],
    ["detector", (definition) => { definition.detector.test = otherDetector; }],
  ]) {
    const changed = currentCampaign.definitions.map((definition) => {
      if (definition !== kept) return definition;
      const copy = structuredClone(definition);
      mutate(copy);
      return copy;
    });
    if (kept === undefined || otherDetector === undefined
      || !campaignSuccessionFailures(anchorCampaign.definitions, changed, trackedPaths).some((problem) => problem.includes(kept.id))) {
      failures.push(`mutation campaign succession control: a changed ${label} under a kept identifier was not reported`);
    }
  }
}

// The receipt path decides which campaign a mutation receipt lists. The receipt at
// evidence/mutation-results.json is pinned to the TRUST 1.2 anchor commit and lists the campaign of
// that commit, so it is compared with that campaign and the lane stays pending (the current
// campaign is run in full by the Mutation campaign job). A successor receipt at
// evidence/successor/mutation-results.json lists the current campaign and is compared with it.
// Release mode needs a successor receipt that ran on the exact frozen source.
const successorMutationPath = resolve(root, "evidence", "successor", "mutation-results.json");
const mutationPath = receiptPath("mutation-results.json");
const successorMutationReceipt = mutationPath === successorMutationPath;
const mutation = existsSync(mutationPath) ? JSON.parse(readFileSync(mutationPath, "utf8")) : null;
const mutationSourceRoot = currentSourceRoot;
const anchorCampaignDirectory = mutation === null || successorMutationReceipt
  ? null
  : mkdtempSync(join(tmpdir(), "erc-trust-anchor-campaign-"));
const campaignPath = anchorCampaignDirectory === null
  ? currentCampaignPath
  : join(anchorCampaignDirectory, "mutation-campaign-v1.json");
if (anchorCampaignDirectory !== null) writeFileSync(campaignPath, anchorCampaignText, "utf8");
const declaredMutationIds = (anchorCampaignDirectory === null ? currentCampaign : anchorCampaign)
  .definitions.map((definition) => definition.id);
const campaignLabel = anchorCampaignDirectory === null ? "declared campaign" : "campaign of the anchor commit";
if (mutation === null) {
  // A missing receipt is a pending lane in successor-development mode; the lane index decides
  // whether that is acceptable. Release mode is enforced by the lane verifier.
  console.log("mutation receipt absent: lane pending, governed by evidence/current-profile-release-index-v3.json");
} else {
  if (!successorMutationReceipt && evidenceMode?.mode === "release") {
    failures.push("release mode: the mutation receipt is the TRUST 1.2 anchor receipt, not a successor receipt of the frozen source");
  }
  validateMutationDefinitionBinding(
    mutation,
    root,
    campaignPath,
    resolve(root, "evidence", "mutation-definition-rebind-v1.json"),
    (condition, message) => { if (!condition) failures.push(message); },
  );
  const receiptRoot = mutation.candidateInput?.sourceRootSha256;
  if (receiptRoot !== mutationSourceRoot) {
    const mismatch = `mutation source root mismatch: ${receiptRoot} != ${mutationSourceRoot}`;
    if (evidenceMode?.mode === "release") {
      // A release candidate needs a campaign that ran on the exact frozen source.
      failures.push(mismatch);
    } else if (successorMutationReceipt) {
      // A successor receipt must bind the current source root; the lane index rejects one that
      // binds another.
      console.log("successor mutation receipt binds a different source root: evidence/current-profile-release-index-v3.json rejects it");
    } else {
      // Successor development keeps the historical campaign receipt without rerunning it. Whether
      // the lane passes (the TRUST 1.2 evidence-reuse contract still admits it because every
      // preserved input is unchanged) or is pending is decided by the lane index.
      console.log("historical mutation source differs: mutation lane eligibility is decided by evidence/current-profile-release-index-v3.json");
    }
  }
  const receiptIds = (mutation.results ?? []).map((result) => result.id);
  if (
    mutation.schema !== "erc-trust-mutation-result-v2" || !Array.isArray(mutation.results)
    || mutation.results.length !== mutation.total || mutation.killed !== mutation.total
    || mutation.survived !== 0 || declaredMutationIds.length === 0
    || JSON.stringify(receiptIds) !== JSON.stringify(declaredMutationIds)
  ) failures.push(`mutation receipt does not match the ${campaignLabel} of ${declaredMutationIds.length} faults`);
  // The commit the campaign ran on is provenance: the trunk is reached by merges that rewrite
  // commit identities, so it is never an ancestor of main. The source root comparison above binds
  // the receipt to the bytes of the tree; the commit only has to be a full identifier.
  if (!/^[0-9a-f]{40}$/.test(String(mutation.candidateInput?.gitHead ?? ""))) {
    failures.push("mutation receipt names no commit");
  }
  for (const result of mutation.results ?? []) {
    if (
      result.result !== "KILLED" || result.anchorOccurrences < 1
      || result.detectorDiscovered !== 1 || result.detectorExecuted !== 1
      || result.mutantCompiled !== true
    ) failures.push(`invalid mutation receipt: ${result.id}`);
  }
}
if (anchorCampaignDirectory !== null) rmSync(anchorCampaignDirectory, { recursive: true, force: true });

if (failures.length) {
  for (const failure of failures) console.error(failure);
  process.exit(1);
}
console.log(
  `release manifest integrity ${mode} PASS: ${Object.keys(manifest.sourceTree.files).length} protected files, runtime ${runtime.length} bytes; evidence eligibility is checked separately`,
);
