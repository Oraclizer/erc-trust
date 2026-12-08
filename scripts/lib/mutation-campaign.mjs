// SPDX-License-Identifier: BSD-3-Clause

import { createHash } from "node:crypto";
import { readFileSync } from "node:fs";

const ALGORITHM = "sha256-canonical-json-sorted-keys-v1";
const LEGACY_RECEIPT_HEAD = "1de893b8d6bf1e26669baf0d8e6a8d3216f5a44e";
const LEGACY_DEFINITION_SHA256 = "a56e9052820612032fd3be549c15593de2a09668c32628137017e0d36fe38acd";
const LEGACY_SCRIPT_BLOB = "a670d6edca358461dbc88ee2a209029099d5f83f";
const LEGACY_SCRIPT_RAW_SHA256 = "c28210bec081c305f4a364d7dc71fec04c08615f249ed2c3b3e058f000f14264";
const CLOSURE_BASELINE = "1e6375c66ec18a48759df80a1579961f27533e3a";

const sha256 = (value) => createHash("sha256").update(value).digest("hex");
const stable = (value) => {
  if (Array.isArray(value)) return value.map(stable);
  if (value !== null && typeof value === "object") {
    return Object.fromEntries(Object.keys(value).sort().map((key) => [key, stable(value[key])]));
  }
  return value;
};

export const canonicalMutationDefinitionsSha256 = (definitions) =>
  sha256(Buffer.from(JSON.stringify(stable(definitions)), "utf8"));

// Occurrences of a fault's anchor text in a source, counted as scripts/run-mutations.ps1 counts
// them: non-overlapping literal matches in the raw text.
export function anchorOccurrences(source, anchorText) {
  if (typeof source !== "string" || typeof anchorText !== "string" || anchorText.length === 0) return 0;
  return source.split(anchorText).length - 1;
}

const isObject = (value) => value !== null && typeof value === "object" && !Array.isArray(value);

// Succession of the current campaign from the campaign of the TRUST 1.2 anchor commit.
//   - A definition that keeps an anchor identifier equals the anchor definition (fault, target,
//     anchor text, replacement, occurrence count, first-only flag, and detector), so a kept fault
//     cannot be replaced by another fault under the same identifier.
//   - Definitions under new identifiers may be added.
//   - An anchor definition that the campaign no longer declares is retired. A retirement is
//     allowed when the target file is no longer tracked, or when the anchor text no longer occurs
//     in the target as often as the definition expects, because the code the fault mutated has
//     changed; the second kind must be listed under `retired` in the campaign, as { id, reason }.
//     A fault whose anchor text is still in its target can be neither changed nor retired.
// `readSource(path)` returns the text of a tracked target, or null when it cannot be read.
// Returns the violations, an empty list when the succession holds.
export function campaignSuccessionFailures({ anchorDefinitions, currentDefinitions, retired = [], trackedPaths, readSource }) {
  const problems = [];
  const current = new Map(currentDefinitions.map((definition) => [definition.id, definition]));
  const anchorIds = new Set(anchorDefinitions.map((definition) => definition.id));
  const declared = new Set();
  if (!Array.isArray(retired)) problems.push("retired must be a list of { id, reason } declarations");
  for (const entry of Array.isArray(retired) ? retired : []) {
    if (!isObject(entry) || Object.keys(entry).sort().join(",") !== "id,reason" || typeof entry.id !== "string"
      || typeof entry.reason !== "string" || entry.reason.trim().length === 0) {
      problems.push("a retired declaration needs exactly an id and a reason");
    } else if (declared.has(entry.id)) {
      problems.push(`mutation ${entry.id} is declared retired twice`);
    } else if (!anchorIds.has(entry.id)) {
      problems.push(`retired mutation ${entry.id} is not a definition of the campaign of the anchor commit`);
    } else if (current.has(entry.id)) {
      problems.push(`retired mutation ${entry.id} is still declared by the current campaign`);
    } else {
      declared.add(entry.id);
    }
  }
  for (const anchor of anchorDefinitions) {
    const definition = current.get(anchor.id);
    if (definition !== undefined) {
      if (JSON.stringify(stable(definition)) !== JSON.stringify(stable(anchor))) {
        problems.push(`mutation ${anchor.id} differs from its definition in the campaign of the anchor commit; only new identifiers may be added`);
      }
      continue;
    }
    if (!trackedPaths.has(anchor.file)) continue;
    const occurrences = anchorOccurrences(readSource(anchor.file), anchor.old);
    if (occurrences === anchor.expectedOccurrences) {
      problems.push(`anchor mutation ${anchor.id} is not in the current campaign, but its target ${anchor.file} still contains its anchor text as the definition expects (${occurrences}); a fault whose code is unchanged cannot be retired`);
    } else if (!declared.has(anchor.id)) {
      problems.push(`anchor mutation ${anchor.id} is not in the current campaign and its anchor text no longer occurs as expected in ${anchor.file} (${occurrences} of ${anchor.expectedOccurrences}), but the campaign does not list it under retired`);
    }
  }
  return problems;
}

// Controls of the succession rule on campaigns built from one anchor definition, so they hold
// whatever the current campaign keeps. The fault is the anchor definition
// MUT-54-AUTHORITY-ROTATION-EPOCH; the reproduction rewrites its anchor text to the equivalent
// statement below, retires it with a declaration, and adds its replacement under a new identifier.
// Returns the labels of the controls that did not behave as required.
export function campaignSuccessionControlFailures(anchorDefinitions) {
  const anchor = anchorDefinitions.find((definition) => definition.id === "MUT-54-AUTHORITY-ROTATION-EPOCH");
  if (anchor === undefined) return ["the reproduction fault is not a definition of the campaign of the anchor commit"];
  const rewrite = "authorityConfig.epoch = authorityConfig.epoch + 1;";
  const intact = `${anchor.old}\n`.repeat(anchor.expectedOccurrences);
  const rewritten = intact.split(anchor.old).join(rewrite);
  const replacement = {
    ...structuredClone(anchor),
    id: "MUT-54B-AUTHORITY-ROTATION-EPOCH",
    old: rewrite,
    new: "authorityConfig.epoch = authorityConfig.epoch + 0;",
  };
  const declaration = [{ id: anchor.id, reason: "control: the anchor text was rewritten" }];
  const run = ({ definitions, retired = [], source, tracked = [anchor.file] }) => campaignSuccessionFailures({
    anchorDefinitions: [anchor],
    currentDefinitions: definitions,
    retired,
    trackedPaths: new Set(tracked),
    readSource: () => source,
  });
  const rejected = (problems) => problems.some((problem) => problem.includes(anchor.id));
  const changed = (change) => {
    const definition = structuredClone(anchor);
    change(definition);
    return [definition];
  };
  const controls = [
    ["a rewritten anchor text with a declared retirement and a replacement under a new identifier is accepted",
      run({ definitions: [replacement], retired: declaration, source: rewritten }).length === 0],
    ["a declared retirement while the anchor text is intact is rejected",
      rejected(run({ definitions: [replacement], retired: declaration, source: intact }))],
    ["a changed replacement under a kept identifier is rejected",
      rejected(run({ definitions: changed((definition) => { definition.new += " "; }), source: intact }))],
    ["a changed detector under a kept identifier is rejected",
      rejected(run({ definitions: changed((definition) => { definition.detector.test += "Changed"; }), source: intact }))],
    ["a definition rewritten under its anchor identifier is rejected",
      rejected(run({ definitions: changed((definition) => { definition.old = rewrite; definition.new = replacement.new; }), source: rewritten }))],
    ["an undeclared retirement after the anchor text was rewritten is rejected",
      rejected(run({ definitions: [replacement], source: rewritten }))],
    ["a retirement whose target file is no longer tracked needs no declaration",
      run({ definitions: [], source: null, tracked: [] }).length === 0],
  ];
  return controls.filter(([, holds]) => !holds).map(([label]) => label);
}

export function validateMutationDefinitionBinding(receipt, repoRoot, manifestPath, rebindPath, check) {
  const manifest = JSON.parse(readFileSync(manifestPath, "utf8"));
  const rebind = JSON.parse(readFileSync(rebindPath, "utf8"));
  check(manifest.schema === "erc-trust-mutation-campaign-v1", "mutation definition manifest schema");
  check(manifest.algorithm === ALGORITHM, "mutation definition manifest algorithm");
  check(Array.isArray(manifest.definitions) && manifest.definitions.length > 0, "mutation definition manifest is empty");
  check(manifest.campaignDefinitionSha256 === canonicalMutationDefinitionsSha256(manifest.definitions), "mutation definition manifest hash drift");
  check(receipt.campaignDefinitionAlgorithm === ALGORITHM, "mutation receipt definition algorithm");
  check(receipt.campaignDefinitionSha256 === manifest.campaignDefinitionSha256, "mutation receipt definition hash drift");
  check(JSON.stringify(receipt.campaignDefinition) === JSON.stringify(manifest.definitions), "mutation receipt definition set differs from the current manifest");
  check(receipt.campaignDefinition.length === receipt.results.length, "mutation definition/result count mismatch");

  const ids = new Set();
  for (let index = 0; index < receipt.campaignDefinition.length; index += 1) {
    const definition = receipt.campaignDefinition[index];
    const result = receipt.results[index];
    check(typeof definition.id === "string" && !ids.has(definition.id), `invalid or duplicate mutation definition id at ${index}`);
    ids.add(definition.id);
    check(typeof definition.fault === "string" && definition.fault.length > 0, `mutation definition fault: ${definition.id}`);
    check(typeof definition.file === "string" && !definition.file.includes("\\"), `mutation definition path is not normalized: ${definition.id}`);
    check(typeof definition.old === "string" && typeof definition.new === "string", `mutation definition replacement missing: ${definition.id}`);
    check(Number.isInteger(definition.expectedOccurrences) && definition.expectedOccurrences > 0, `mutation definition occurrence count: ${definition.id}`);
    check(typeof definition.firstOnly === "boolean", `mutation definition firstOnly: ${definition.id}`);
    check(typeof definition.detector?.contract === "string" && typeof definition.detector?.test === "string", `mutation definition detector: ${definition.id}`);
    check(result.id === definition.id && result.fault === definition.fault, `mutation definition/result identity mismatch: ${definition.id}`);
    check(result.anchorOccurrences === definition.expectedOccurrences, `mutation occurrence receipt mismatch: ${definition.id}`);
    check(result.detector === `${definition.detector.contract}.${definition.detector.test}`, `mutation detector receipt mismatch: ${definition.id}`);
  }

  if (receipt.candidateInput?.gitHead === LEGACY_RECEIPT_HEAD) {
    check(receipt.campaignDefinitionSha256 === LEGACY_DEFINITION_SHA256, "legacy mutation receipt cannot inherit a changed campaign");
    check(rebind.schema === "erc-trust-mutation-definition-rebind-v1", "mutation rebind schema");
    check(rebind.receiptGitHead === LEGACY_RECEIPT_HEAD, "mutation rebind receipt head");
    check(rebind.comparisonBaseline === CLOSURE_BASELINE, "mutation rebind comparison baseline");
    check(rebind.campaignDefinitionSource === "scripts/mutation-campaign-v1.json", "mutation rebind definition source");
    check(rebind.campaignDefinitionSha256 === LEGACY_DEFINITION_SHA256, "mutation rebind definition hash");
    check(rebind.historicalGitBlob === LEGACY_SCRIPT_BLOB && rebind.baselineGitBlob === LEGACY_SCRIPT_BLOB,
      "mutation rebind historical/baseline blob identity");
    check(rebind.historicalGitBlob === LEGACY_SCRIPT_BLOB && rebind.historicalRawSha256 === LEGACY_SCRIPT_RAW_SHA256,
      "mutation rebind historical identity differs from the frozen legacy constants");
    check(rebind.baselineGitBlob === LEGACY_SCRIPT_BLOB && rebind.baselineRawSha256 === LEGACY_SCRIPT_RAW_SHA256,
      "mutation rebind baseline identity differs from the frozen legacy constants");
    check(rebind.result === "BYTE_EXACT_DEFINITION_SOURCE", "mutation rebind disposition");
  }
}
