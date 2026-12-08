// SPDX-License-Identifier: BSD-3-Clause
//
// The TRUST 1.2 anchor. TRUST 1.2 completion evidence is bound to the source, theories,
// runtimes, and receipts of one commit. Later commits keep that evidence byte for byte and
// do not run the TRUST 1.2 gate on their own tree: the gate is replayed on the anchor commit
// with the anchor's own scripts (scripts/replay-trust12-anchor.sh). Every change checks only
// that the anchor is an ancestor of HEAD, that every pinned file still has its anchor bytes, and
// that the public claim documents limit TRUST 1.2 statements to the anchor commit.

import { execFileSync } from "node:child_process";
import { createHash } from "node:crypto";
import { existsSync, readFileSync } from "node:fs";
import { resolve } from "node:path";

export const TRUST12_ANCHOR_COMMIT = "af5a5c6ff96b6f41f6d5d232b9822840a8dc9da8";
export const anchorRecordPath = "evidence/trust12-anchor-v1.json";

// Public claim documents of a later tree must name the anchor commit and state the claim
// boundary for source that differs from it. The two disclosure documents must also keep the
// sentences the TRUST 1.2 policy requires. Those sentences are read from the policy module of the
// anchor commit and from the pinned anchor release notes, never from this tree's scripts.
export const anchorDisclosureDocuments = ["CONTRIBUTING.md", "FORMAL_VERIFICATION.md", "README.md",
  "docs/ERC-DRAFT.md", "evidence/claim-matrix.md", "evidence/known-limitations.md",
  "evidence/verification-summary.md"];
export const policyDisclosureDocuments = ["evidence/claim-matrix.md", "evidence/known-limitations.md"];
const boundaryPhrases = ["abstract model verified", "bounded implementation evidence"];

// The disclosure sentences the TRUST 1.2 policy of the anchor commit requires. Each must occur
// verbatim in the anchor policy source and in the pinned anchor release notes.
const policyLiteralSentences = ["mapped implementation evidence; end-to-end refinement incomplete",
  "TRUST 1.2 shipping exceptions: none."];
export function anchorPolicySentences(anchorPolicySource, anchorReleaseNotes) {
  const notes = anchorReleaseNotes.replace(/\s+/g, " ");
  const constant = (name) => anchorPolicySource.match(new RegExp(`export const ${name} = '([^'\n]+)';`))?.[1];
  const sentences = [constant("deferralDisclosure"), constant("registeredCompletionDisclosure"),
    ...policyLiteralSentences.filter((sentence) => anchorPolicySource.includes(`'${sentence}'`)),
    notes.match(/TRUST 1\.2 profile row grades: [^.]+\./)?.[0]];
  if (sentences.length !== 5 || sentences.some((sentence) => typeof sentence !== "string" || sentence.trim().length < 10
    || !notes.includes(sentence))) {
    throw new Error("TRUST 1.2 disclosure sentences cannot be read from the anchor policy and release notes");
  }
  return sentences;
}

export function disclosureFailures(readText, requiredSentences) {
  const failures = [];
  const flat = (path) => readText(path).replace(/\s+/g, " ");
  if (!Array.isArray(requiredSentences) || requiredSentences.length !== 5) failures.push("TRUST 1.2 disclosure sentence list is incomplete");
  for (const path of anchorDisclosureDocuments) {
    const text = flat(path);
    if (!text.includes(TRUST12_ANCHOR_COMMIT)) failures.push(`public claim document does not name the TRUST 1.2 anchor commit: ${path}`);
    for (const phrase of boundaryPhrases) {
      if (!text.includes(phrase)) failures.push(`public claim document lacks the claim boundary "${phrase}": ${path}`);
    }
  }
  for (const path of policyDisclosureDocuments) {
    const text = flat(path);
    for (const sentence of requiredSentences ?? []) {
      if (!text.includes(sentence)) failures.push(`TRUST 1.2 disclosure sentence missing from ${path}: ${sentence}`);
    }
  }
  return failures;
}

// TRUST 1.2 records, and the receipts the successor lane index inherits from the anchor while
// their inputs are unchanged. A successor receipt never overwrites one of these paths.
export const pinnedDirectories = ["evidence/trust12", "evidence/runtime-binding-v3"];
export const pinnedFiles = [
  "evidence/certora-results-v3.json",
  "evidence/deterministic-build.json",
  "evidence/end-to-end-refinement/obligation-ledger-v3.json",
  "evidence/evidence-expectations-v3.json",
  "evidence/foundry-results-v3.json",
  "evidence/isabelle-results-v3.json",
  "evidence/kontrol-results-v3.json",
  "evidence/mutation-definition-rebind-v1.json",
  "evidence/mutation-results.json",
  "evidence/runtime-binding-v3.json",
];

const sha256 = (value) => createHash("sha256").update(value).digest("hex");
const git = (root, args, options = {}) =>
  execFileSync("git", args, { cwd: root, encoding: "utf8", maxBuffer: 64 * 1024 * 1024, ...options });

function treeEntries(root, revision) {
  const output = git(root, ["ls-tree", "-r", "-z", "--full-tree", revision, "--", ...pinnedDirectories, ...pinnedFiles]);
  return new Map(output.split("\0").filter(Boolean).map((line) => {
    const [meta, path] = line.split("\t");
    const [mode, type, blob] = meta.split(" ");
    return [path, { mode, type, blob }];
  }));
}

function workingTreeEntries(root) {
  const listed = git(root, ["ls-files", "-z", "--cached", "--others", "--exclude-standard", "--", ...pinnedDirectories, ...pinnedFiles])
    .split("\0").filter(Boolean);
  // A tracked file deleted from the working tree is reported by the comparison as missing.
  const paths = [...new Set(listed)].filter((path) => existsSync(resolve(root, path))).sort();
  if (paths.length === 0) return new Map();
  const blobs = git(root, ["hash-object", "--stdin-paths"], { input: `${paths.join("\n")}\n` }).trim().split("\n");
  if (blobs.length !== paths.length) throw new Error("working-tree hash inventory mismatch");
  return new Map(paths.map((path, index) => [path, { blob: blobs[index] }]));
}

// Pure comparison, exercised by the self-test of scripts/verify-trust12-anchor.mjs.
export function comparePinnedEntries(anchor, actual, label, { compareMode = true } = {}) {
  const failures = [];
  for (const path of pinnedFiles) if (!anchor.has(path)) failures.push(`pinned file absent at the anchor: ${path}`);
  for (const [path, expected] of anchor) {
    const found = actual.get(path);
    if (!found) failures.push(`${label}: pinned file missing: ${path}`);
    else if (found.blob !== expected.blob) failures.push(`${label}: pinned file differs from the anchor: ${path}`);
    else if (compareMode && found.mode !== expected.mode) failures.push(`${label}: pinned file mode differs from the anchor: ${path}`);
  }
  for (const path of actual.keys()) if (!anchor.has(path)) failures.push(`${label}: file added under a pinned path: ${path}`);
  return failures;
}

export function pinnedRootSha256(entries) {
  return sha256([...entries].sort(([left], [right]) => (left < right ? -1 : left > right ? 1 : 0))
    .map(([path, entry]) => `${entry.blob}  ${path}\n`).join(""));
}

// Fails closed: the anchor must be present and an ancestor of HEAD, and the pinned files of
// HEAD and of the working tree must be exactly the anchor's (no change, removal, or addition).
export function verifyTrust12Anchor(root) {
  const failures = [];
  const record = JSON.parse(readFileSync(resolve(root, anchorRecordPath), "utf8"));
  if (record.schema !== "erc-trust-trust12-anchor-v1") failures.push("anchor record schema");
  if (record.anchorCommit !== TRUST12_ANCHOR_COMMIT) failures.push("anchor record names a different commit");
  if (JSON.stringify(record.pinned?.directories) !== JSON.stringify(pinnedDirectories)
    || JSON.stringify(record.pinned?.files) !== JSON.stringify(pinnedFiles)) {
    failures.push("anchor record pinned path list differs from scripts/lib/trust12-anchor.mjs");
  }
  let resolved = "";
  try {
    resolved = git(root, ["rev-parse", "--verify", "--quiet", `${TRUST12_ANCHOR_COMMIT}^{commit}`]).trim();
  } catch {
    resolved = "";
  }
  if (resolved !== TRUST12_ANCHOR_COMMIT) {
    failures.push(`anchor commit ${TRUST12_ANCHOR_COMMIT} is not in this clone; fetch the full history`);
    throw new Error(failures.join("\n"));
  }
  try {
    git(root, ["merge-base", "--is-ancestor", TRUST12_ANCHOR_COMMIT, "HEAD"], { stdio: "ignore" });
  } catch {
    failures.push(`anchor commit ${TRUST12_ANCHOR_COMMIT} is not an ancestor of HEAD`);
  }
  const anchor = treeEntries(root, TRUST12_ANCHOR_COMMIT);
  failures.push(...comparePinnedEntries(anchor, treeEntries(root, "HEAD"), "HEAD"));
  failures.push(...comparePinnedEntries(anchor, workingTreeEntries(root), "working tree", { compareMode: false }));
  const rootSha256 = pinnedRootSha256(anchor);
  if (record.pinned?.fileCount !== anchor.size || record.pinned?.rootSha256 !== rootSha256) {
    failures.push("anchor record pinned count or root differs from the anchor tree");
  }
  if (failures.length > 0) throw new Error(failures.join("\n"));
  // The identities the anchor replay must reproduce are read from the pinned receipts, which the
  // comparison above has just shown to be the anchor bytes.
  const pinnedJson = (path) => JSON.parse(readFileSync(resolve(root, path), "utf8"));
  const recorded = record.anchorIdentity ?? {};
  const runtimeIdentity = pinnedJson("evidence/trust12/runtime-identity.json");
  const anchorRuntimes = ["ERC3643TrustAdapter", "ProfileGovernor", "TrustToken"];
  if (recorded.sourceRootSha256 !== pinnedJson("evidence/deterministic-build.json").candidateInput?.sourceRootSha256) {
    failures.push("anchor record source root differs from the anchor deterministic build receipt");
  }
  if (recorded.formalRootSha256 !== pinnedJson("evidence/isabelle-results-v3.json").formalSource?.rootSha256) {
    failures.push("anchor record formal root differs from the anchor Isabelle receipt");
  }
  if (JSON.stringify(Object.keys(recorded.runtimes ?? {}).sort()) !== JSON.stringify(anchorRuntimes)) {
    failures.push("anchor record runtime inventory differs");
  }
  for (const name of anchorRuntimes) {
    const expected = runtimeIdentity.runtimes?.[name];
    if (!expected || recorded.runtimes?.[name]?.runtimeSha256 !== expected.runtimeSha256
      || recorded.runtimes?.[name]?.runtimeBytes !== expected.runtimeBytes) {
      failures.push(`anchor record runtime differs from the anchor runtime identity record: ${name}`);
    }
  }
  const requiredSentences = anchorPolicySentences(
    git(root, ["show", `${TRUST12_ANCHOR_COMMIT}:scripts/lib/trust12-policy.mjs`]),
    git(root, ["show", `${TRUST12_ANCHOR_COMMIT}:evidence/trust12/release-notes.md`]));
  failures.push(...disclosureFailures((path) => readFileSync(resolve(root, path), "utf8"), requiredSentences));
  if (failures.length > 0) throw new Error(failures.join("\n"));
  return {
    status: "PASS",
    anchorCommit: TRUST12_ANCHOR_COMMIT,
    ancestorOfHead: true,
    pinnedFiles: anchor.size,
    pinnedRootSha256: rootSha256,
    record: { path: anchorRecordPath, sha256: sha256(readFileSync(resolve(root, anchorRecordPath))) },
  };
}
