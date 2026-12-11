// SPDX-License-Identifier: BSD-3-Clause
//
// Machine check of the central obligation ledger of the kernel version 4
// native token and ERC-3643 adapters in this tree
// (evidence/end-to-end-refinement/obligation-ledger-v3-kernel-v4.json).
// The ledger is a chain of generations, each kept byte for byte:
//   - the ledger of the TRUST 1.2 anchor commit
//     (evidence/end-to-end-refinement/obligation-ledger-v3.json, verified on that
//     commit by the anchor replay), which also covered the ERC-3643 profile
//     adapter and the profile governor;
//   - the post-anchor ledger of the kernel version 2 tree
//     (evidence/end-to-end-refinement/obligation-ledger-v3-post-anchor.json). It
//     keeps the native and shared rows of the anchor ledger: this script
//     requires the two to have the same rows except retired rows of those two
//     endpoints, and every kept row to equal its anchor row except for citations
//     of the targets the post-anchor ledger lists as removed with those endpoints
//     and the fields the row declares as amended. The assumptions of the two are
//     the same, each equal to its anchor assumption except for the fields it
//     declares as amended;
//   - the current generation, which names the ledger it replaces with its sha256
//     and keeps every row and assumption of it, each equal to the replaced entry
//     except for the fields it lists in `generationAmended`, and lists every row
//     and assumption it adds, with its reason, under `generation`.
// The citations are verified only for the current generation; the earlier
// generations are records of the trees they described.
//
// Every ledger row names one load-bearing abstract condition and the four
// pieces of evidence that connect it to the final code: the exact source
// consumer, the positive activation test, the consumer-removal negative, and
// the compiled or downstream consumer. This script verifies that every anchor
// the ledger cites exists in the current tree (theorem and definition names in
// the Isabelle theories, source snippets with their exact occurrence counts,
// test functions, declared mutations, Kontrol proofs, bridge schema fields,
// conformance vectors, and kernel machine-source pointers; supporting facts
// that a row names in the child session TRUST12_Accounting_Obstruction are
// checked by name and are not rendered, because that session builds on this
// one) and that every
// receipt-dependent item is backed by a receipt of the current identity when
// that receipt exists. It then renders three artifacts from the ledger:
//   formal/isabelle/ERC_TRUST/TRUST_Obligation_Ledger_Generated.thy
//     (the row inventory as Isabelle facts; the build fails if an abstract
//     anchor disappears or if the bridge schema changes without regenerating)
//   evidence/end-to-end-refinement/obligation-ledger-summary-v3.json
//   evidence/end-to-end-refinement/central-closure-v3.json
//
// Usage:
//   node scripts/verify-obligation-ledger-v3.mjs            verify; fail on drift of the rendered artifacts
//   node scripts/verify-obligation-ledger-v3.mjs --source-only    check source and rendered artifacts without a build
//   node scripts/verify-obligation-ledger-v3.mjs --write    verify and rewrite the rendered artifacts
//   node scripts/verify-obligation-ledger-v3.mjs --write-theory-only
//     rewrite only the generated Isabelle ledger after a bridge-schema change,
//     before replaying the proof receipt that imports that theory
//
// A row whose status is CURRENT-MANDATORY fails the check: the ledger is only
// acceptable when no unresolved row is required for the current claim. A row
// whose status is SUCCESSOR-MANDATORY is required for the next rung of the
// claim ladder only; while one exists the closure status must stay CONDITIONAL.

import { createHash } from "node:crypto";
import { execFileSync } from "node:child_process";
import { mutationInputMatches } from "./verify-trust12-evidence-reuse.mjs";
import { TRUST12_ANCHOR_COMMIT, verifyTrust12Anchor } from "./lib/trust12-anchor.mjs";
import { existsSync, readdirSync, readFileSync, statSync, writeFileSync } from "node:fs";
import { dirname, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const root = resolve(dirname(fileURLToPath(import.meta.url)), "..");
const theoryOnly = process.argv.includes("--write-theory-only");
// The TRUST 1.2 gate runs on the anchor commit (scripts/replay-trust12-anchor.sh); this tree only
// keeps the anchor records and receipts byte for byte.
const trust12Anchor = theoryOnly
  ? { status: "THEORY_ONLY_BOOTSTRAP_NONCLAIM" }
  : verifyTrust12Anchor(root);
const writeMode = process.argv.includes("--write") || theoryOnly;
const paths = {
  ledger: "evidence/end-to-end-refinement/obligation-ledger-v3-kernel-v4.json",
  previousLedger: "evidence/end-to-end-refinement/obligation-ledger-v3-kernel-v3.json",
  postAnchorLedger: "evidence/end-to-end-refinement/obligation-ledger-v3-post-anchor.json",
  anchorLedger: "evidence/end-to-end-refinement/obligation-ledger-v3.json",
  bridgeSchema: "evidence/end-to-end-refinement/runtime-bridge-v2/schema.json",
  bridgeManifest: "evidence/end-to-end-refinement/runtime-bridge-v2/generated-manifest.json",
  kernelSchema: "spec/erc-trust-kernel-v4.json",
  mutations: "scripts/mutation-campaign-v1.json",
  expectations: "evidence/evidence-expectations-v3.json",
  vectors: "vectors/conformance-v4.json",
  theoryDir: "formal/isabelle/ERC_TRUST",
  supportingTheoryDirs: { ERC_TRUST: "formal/isabelle/ERC_TRUST", TRUST12_Accounting_Obstruction: "formal/isabelle/TRUST12_OBSTRUCTIONS" },
  testDir: "implementation/test",
  kontrolDir: "implementation/kontrol",
  theory: "formal/isabelle/ERC_TRUST/TRUST_Obligation_Ledger_Generated.thy",
  summary: "evidence/end-to-end-refinement/obligation-ledger-summary-v3.json",
  closure: "evidence/end-to-end-refinement/central-closure-v3.json",
  receipts: {
    mutation: "evidence/mutation-results.json",
    kontrol: "evidence/kontrol-results-v3.json",
    foundry: "evidence/foundry-results-v3.json",
    deterministic: "evidence/deterministic-build.json",
  },
};
const statuses = new Set(["CLOSED", "CURRENT-MANDATORY", "SUCCESSOR-MANDATORY", "SEPARATE-PROFILE", "NOT-APPLICABLE"]);
const endpoints = new Set(["native", "profileAdapter", "profileGovernor", "shared"]);

const sha256 = (value) => createHash("sha256").update(value).digest("hex");
const abs = (path) => resolve(root, path);
const exists = (path) => existsSync(abs(path));
const readText = (path) => readFileSync(abs(path), "utf8").replace(/\r\n?/g, "\n");
const readJson = (path) => JSON.parse(readFileSync(abs(path), "utf8"));
const stable = (value) => {
  if (Array.isArray(value)) return value.map(stable);
  if (value !== null && typeof value === "object") {
    return Object.fromEntries(Object.keys(value).sort().map((key) => [key, stable(value[key])]));
  }
  return value;
};
const text = (value) => `${JSON.stringify(stable(value), null, 2)}\n`;
const failures = [];
const fail = (message) => failures.push(message);

function walk(path) {
  if (!exists(path)) return [];
  return readdirSync(abs(path), { withFileTypes: true }).flatMap((entry) => {
    const child = `${path}/${entry.name}`;
    return entry.isDirectory() ? walk(child) : [child];
  });
}

// ---------------------------------------------------------------------------
// Inputs
// ---------------------------------------------------------------------------

const canonical = (path) => Buffer.from(readText(path), "utf8");
const ledgerBytes = canonical(paths.ledger);
const ledger = JSON.parse(ledgerBytes.toString("utf8"));
const ledgerSha256 = sha256(ledgerBytes);
if (ledger.schema !== "erc-trust-obligation-ledger-v3") fail("ledger schema drift");
const previousLedgerBytes = canonical(paths.previousLedger);
const previousLedger = JSON.parse(previousLedgerBytes.toString("utf8"));
const previousLedgerSha256 = sha256(previousLedgerBytes);
if (previousLedger.schema !== "erc-trust-obligation-ledger-v3") fail("replaced ledger schema drift");
const bridgeBytes = canonical(paths.bridgeSchema);
const bridge = JSON.parse(bridgeBytes.toString("utf8"));
const bridgeSchemaSha256 = sha256(bridgeBytes);
const bridgeManifest = readJson(paths.bridgeManifest);
if (bridgeManifest.schema.sha256 !== bridgeSchemaSha256) fail("bridge manifest does not bind the current bridge schema");
const kernel = readJson(paths.kernelSchema);
const vectors = readJson(paths.vectors);

const theories = new Map(
  walk(paths.theoryDir).filter((path) => path.endsWith(".thy")).map((path) => {
    const name = path.slice(path.lastIndexOf("/") + 1, -4);
    return [name, readText(path)];
  }),
);
const factsOf = (source) => {
  const facts = new Set();
  for (const match of source.matchAll(/^(?:theorem|lemma|corollary)\s+([A-Za-z0-9_']+)\s*:/gm)) facts.add(match[1]);
  for (const match of source.matchAll(/^(?:definition|abbreviation)\s+([A-Za-z0-9_']+)\s*::/gm)) facts.add(`${match[1]}_def`);
  for (const match of source.matchAll(/^fun\s+([A-Za-z0-9_']+)\s*::/gm)) facts.add(`${match[1]}.simps`);
  for (const match of source.matchAll(/^locale\s+([A-Za-z0-9_']+)/gm)) facts.add(`locale:${match[1]}`);
  return facts;
};
const theoryFacts = new Map([...theories].map(([name, source]) => [name, factsOf(source)]));
// Theories of child sessions that build on ERC_TRUST, by session. A row may name facts there as
// supporting facts; they are checked by name and are not rendered into the generated theory.
const supportingTheoryFacts = new Map(Object.entries(paths.supportingTheoryDirs).map(([session, dir]) => [session, new Map(
  walk(dir).filter((path) => path.endsWith(".thy")).map((path) => [path.slice(path.lastIndexOf("/") + 1, -4), factsOf(readText(path))]),
)]));

const testSources = new Map(
  [...walk(paths.testDir), ...walk(paths.kontrolDir)].filter((path) => path.endsWith(".sol")).map((path) => [path, readText(path)]),
);
const contractFiles = new Map();
for (const [path, source] of testSources) {
  for (const match of source.matchAll(/^(?:abstract\s+)?contract\s+([A-Za-z0-9_]+)/gm)) {
    if (contractFiles.has(match[1])) fail(`test contract defined twice: ${match[1]}`);
    contractFiles.set(match[1], path);
  }
}
function testExists(contract, test) {
  const path = contractFiles.get(contract);
  if (!path) return false;
  return new RegExp(`function\\s+${test.replace(/[.*+?^${}()|[\]\\]/g, "\\$&")}\\s*\\(`).test(testSources.get(path));
}

const mutationCampaign = readJson(paths.mutations);
const expectations = readJson(paths.expectations);
const declaredMutations = new Map();
for (const definition of mutationCampaign.definitions ?? []) {
  declaredMutations.set(definition.id, {
    file: definition.file,
    contract: definition.detector.contract,
    test: definition.detector.test,
  });
}
if (declaredMutations.size === 0) fail("no mutations declared in scripts/mutation-campaign-v1.json");

const receipts = {};
for (const [lane, path] of Object.entries(paths.receipts)) {
  receipts[lane] = exists(path) ? { path, sha256: sha256(canonical(path)), data: readJson(path) } : null;
}
// A mutation receipt is current only when it lists exactly the declared campaign and binds
// the current source root (implementation sources, tests, and foundry.toml, raw bytes).
const rootOf = (inputPaths) => {
  const sorted = [...inputPaths].sort((left, right) => (left < right ? -1 : left > right ? 1 : 0));
  return sha256(Buffer.from(sorted.map((path) => `${sha256(readFileSync(abs(path)))}  ${path}\n`).join(""), "utf8"));
};
const sameSet = (actual, expected) => JSON.stringify([...actual].sort()) === JSON.stringify([...expected].sort());
const sourceRootSha256 = rootOf([...walk("implementation/src"), ...walk("implementation/test"), "foundry.toml"]);
const mutationReceiptCurrent = receipts.mutation !== null
  && JSON.stringify(receipts.mutation.data.results.map((result) => result.id)) === JSON.stringify([...declaredMutations.keys()])
  && receipts.mutation.data.campaignDefinitionSha256 === mutationCampaign.campaignDefinitionSha256
  && (() => { try { return mutationInputMatches(root, receipts.mutation.data.candidateInput?.sourceRootSha256, sourceRootSha256); } catch { return false; } })();
const deterministic = receipts.deterministic?.data ?? null;
const runtimeSha256 = deterministic?.buildA?.runtimeSha256 ?? null;
const deterministicReceiptCurrent = deterministic !== null
  && deterministic.status === "PASS"
  && deterministic.candidateInput?.sourceRootSha256 === sourceRootSha256
  && JSON.stringify(deterministic.buildA) === JSON.stringify(deterministic.buildB)
  && deterministic.buildA.runtimeSha256 === bridge.subjects.native.runtime.sha256
  && deterministic.buildA.subjects?.erc3643Adapter?.runtimeSha256 === bridge.subjects.profileAdapter.runtime.sha256
  && deterministic.buildA.subjects?.profileGovernor?.runtimeSha256 === bridge.subjects.profileGovernor.runtime.sha256;
const bridgeBindsRuntime = deterministicReceiptCurrent;
const kontrol = receipts.kontrol?.data ?? null;
const kontrolInputPaths = expectations.kontrol.expectedInputPaths;
const kontrolReceiptCurrent = kontrol !== null && deterministicReceiptCurrent
  && kontrol.status === "PASS"
  && kontrol.runtimeBinding?.runtimeSha256 === runtimeSha256
  && kontrol.inputsRootSha256 === rootOf(kontrolInputPaths)
  && kontrol.inputsRootSha256 === expectations.kontrol.expectedInputsRootSha256
  && sameSet(kontrol.sourceInputs?.map((input) => input.path) ?? [], kontrolInputPaths)
  && sameSet(kontrol.proofs?.map((proof) => proof.id) ?? [], expectations.kontrol.expectedProofIds)
  && kontrol.proofs?.length > 0 && kontrol.proofs.every((proof) => proof.status === "PASS")
  && kontrol.run?.provider === expectations.kontrol.provider && typeof kontrol.run?.runId === "string";
const foundry = receipts.foundry?.data ?? null;
const foundryReceiptCurrent = foundry !== null && deterministicReceiptCurrent
  && foundry.status === "PASS" && foundry.sourceRootSha256 === sourceRootSha256
  && foundry.runtimeTemplate?.sha256 === bridge.subjects.native.runtime.sha256
  && foundry.profileRuntimes?.erc3643Adapter?.sha256 === bridge.subjects.profileAdapter.runtime.sha256
  && foundry.profileRuntimes?.profileGovernor?.sha256 === bridge.subjects.profileGovernor.runtime.sha256
  && foundry.checks?.tests?.failed === 0 && foundry.checks?.lintErrors === 0
  && foundry.checks?.format === "PASS" && foundry.checks?.buildAndSize === "PASS";

// ---------------------------------------------------------------------------
// Succession from the anchor ledger
// ---------------------------------------------------------------------------

// The ledger of the anchor commit is read from Git. The comparison below runs on the post-anchor
// generation that the current ledger replaces (paths.previousLedger). Every row of that ledger is the anchor row
// with the same identifier, and every anchor row that this ledger does not keep is a retired row
// of the ERC-3643 profile adapter or the profile governor. A kept row equals its anchor row except
// for two kinds of difference:
//   - a citation of a target listed under `removedTargets` is dropped. The list records what was
//     removed together with the ERC-3643 references of the anchor commit: the removed paths, the
//     test contracts defined in them, the anchor mutations that targeted them, and the bridge
//     subjects of the retired endpoints. Every such citation is dropped. A citation of any other
//     target, including one removed later, changes only through a declared amendment;
//   - a field that the row lists in `amended` as { "field": <path>, "reason": <text> } may differ.
//     The path is dotted, its numeric segments index arrays, and it is read after the listed
//     citations are dropped; an array entry is amended in place, and an object field may also be
//     added or removed.
// Any other difference is reported, and so is a declared amendment that changes nothing. Adding a
// row therefore needs a new ledger generation with its own comparison.
const retiredEndpoints = new Set(["profileAdapter", "profileGovernor"]);
const citationLists = ["finalSourceConsumers", "positiveActivation", "consumerRemovalNegative", "compiledConsumer"];
const git = (args) => execFileSync("git", args, { cwd: root, encoding: "utf8", maxBuffer: 64 * 1024 * 1024 });
const trackedPaths = new Set(git(["ls-files", "-z"]).split("\0").filter(Boolean));
const anchorLedger = JSON.parse(git(["show", `${TRUST12_ANCHOR_COMMIT}:${paths.anchorLedger}`]));
const anchorMutations = new Map(JSON.parse(git(["show", `${TRUST12_ANCHOR_COMMIT}:${paths.mutations}`]))
  .definitions.map((definition) => [definition.id, definition]));
const sameValue = (left, right) => JSON.stringify(stable(left)) === JSON.stringify(stable(right));
const isObject = (value) => value !== null && typeof value === "object";

// The removed-target list must describe targets that existed at the anchor commit and are gone:
// paths of the anchor tree that this tree does not track, test contracts that a listed path
// defined at the anchor and that no test source defines now, anchor mutations that the campaign no
// longer declares and whose target is a listed path, and the bridge subjects of the two retired
// endpoints.
const removed = isObject(previousLedger.removedTargets) ? previousLedger.removedTargets : {};
const listOf = (key) => (Array.isArray(removed[key]) ? removed[key] : []);
const removedPaths = new Set(listOf("paths"));
const removedContracts = new Set(listOf("testContracts"));
const removedMutations = new Set(listOf("mutations"));
const removedBridgeSubjects = listOf("bridgeSubjects");
if (!isObject(previousLedger.removedTargets) || typeof removed.scope !== "string"
  || ["paths", "testContracts", "mutations", "bridgeSubjects"].some((key) => !Array.isArray(removed[key]))) {
  fail("removedTargets must state its scope and list the removed paths, test contracts, mutations, and bridge subjects");
}
{
  const anchorTree = new Set(git(["ls-tree", "-r", "-z", "--name-only", TRUST12_ANCHOR_COMMIT]).split("\0").filter(Boolean));
  const anchorContracts = new Set();
  for (const path of removedPaths) {
    if (!anchorTree.has(path)) { fail(`removed target ${path} is not a file of the anchor commit`); continue; }
    if (trackedPaths.has(path)) fail(`removed target ${path} is still tracked`);
    if (/^implementation\/(?:test|kontrol)\/.*\.sol$/.test(path)) {
      for (const match of git(["show", `${TRUST12_ANCHOR_COMMIT}:${path}`]).matchAll(/^(?:abstract\s+)?contract\s+([A-Za-z0-9_]+)/gm)) {
        anchorContracts.add(match[1]);
      }
    }
  }
  for (const contract of removedContracts) {
    if (!anchorContracts.has(contract)) fail(`removed test contract ${contract} is not defined in a removed test file of the anchor commit`);
    if (contractFiles.has(contract)) fail(`removed test contract ${contract} is still defined in this tree`);
  }
  for (const id of removedMutations) {
    const definition = anchorMutations.get(id);
    if (definition === undefined) fail(`removed mutation ${id} is not a definition of the campaign of the anchor commit`);
    else if (declaredMutations.has(id)) fail(`removed mutation ${id} is still declared by the current campaign`);
    else if (!removedPaths.has(definition.file)) fail(`removed mutation ${id} targets ${definition.file}, which is not a removed path`);
  }
  for (const subject of removedBridgeSubjects) {
    if (![...retiredEndpoints].some((endpoint) => subject === `subjects.${endpoint}`)) {
      fail(`removed bridge subject ${subject} is not a subject of a retired endpoint`);
    }
  }
}

function retiredCitation(list, entry) {
  if (list === "finalSourceConsumers") return typeof entry.path === "string" && removedPaths.has(entry.path);
  if (list === "positiveActivation") return removedContracts.has(entry.contract);
  if (list === "consumerRemovalNegative") {
    if (entry.mutation) return removedMutations.has(entry.mutation);
    return entry.kind === "behavioral-negative" && removedContracts.has(entry.contract);
  }
  if (entry.kind === "bridge") {
    return removedBridgeSubjects.some((subject) => entry.path === subject || entry.path.startsWith(`${subject}.`));
  }
  return entry.kind === "bounded-runtime-execution" && removedContracts.has(entry.contract);
}

const fieldSegments = (field) => field.split(".").map((segment) => (/^\d+$/.test(segment) ? Number(segment) : segment));
function fieldParent(object, segments) {
  let current = object;
  for (const segment of segments) {
    if (!isObject(current) || !Object.hasOwn(current, segment)) return undefined;
    current = current[segment];
  }
  return isObject(current) ? current : undefined;
}

// Applies one declared amendment to the expected entry (a row or an assumption); returns the
// reason it is invalid, or null.
function applyAmendment(kind, expected, actual, field) {
  const segments = fieldSegments(field);
  const key = segments.at(-1);
  const expectedParent = fieldParent(expected, segments.slice(0, -1));
  const actualParent = fieldParent(actual, segments.slice(0, -1));
  if (expectedParent === undefined || actualParent === undefined) return `is not a field of both ${kind}s`;
  const before = Object.hasOwn(expectedParent, key) ? expectedParent[key] : undefined;
  const after = Object.hasOwn(actualParent, key) ? actualParent[key] : undefined;
  if (before === undefined && after === undefined) return `names no field of either ${kind}`;
  if (sameValue(before, after)) return `is equal to the anchor ${kind}`;
  if (Array.isArray(expectedParent) && (before === undefined || after === undefined)) {
    return "adds or removes an array entry; declare the whole list instead";
  }
  if (after === undefined) delete expectedParent[key];
  else expectedParent[key] = structuredClone(after);
  return null;
}

function firstDifference(left, right, path) {
  if (sameValue(left, right)) return null;
  if (Array.isArray(left) && Array.isArray(right) && left.length === right.length) {
    for (let index = 0; index < left.length; index += 1) {
      const found = firstDifference(left[index], right[index], `${path}.${index}`);
      if (found) return found;
    }
  } else if (isObject(left) && isObject(right) && !Array.isArray(left) && !Array.isArray(right)) {
    for (const key of [...new Set([...Object.keys(left), ...Object.keys(right)])].sort()) {
      const found = firstDifference(left[key], right[key], `${path}.${key}`);
      if (found) return found;
    }
  }
  return path;
}

// Compares a kept entry with its anchor entry. `expected` is the anchor entry after the
// differences the rule allows without a declaration (for a row, the retired citations dropped);
// the entry's own `amended` list declares every other difference.
// `key` names the declaration list: `amended` for the comparison with the anchor ledger, and
// `generationAmended` for the comparison of the current generation with the ledger it replaces.
function declaredAmendmentFailures(kind, expected, entry, key = "amended") {
  const problems = [];
  const actual = structuredClone(entry);
  delete actual[key];
  const amended = entry[key] ?? [];
  if (!Array.isArray(amended) || (entry[key] !== undefined && amended.length === 0)) {
    problems.push(`${kind} ${entry.id}: ${key} must be a nonempty list of declared amendments`);
  }
  const fields = new Set();
  for (const amendment of Array.isArray(amended) ? amended : []) {
    const field = amendment?.field;
    if (!isObject(amendment) || Object.keys(amendment).sort().join(",") !== "field,reason"
      || typeof field !== "string" || !/^[A-Za-z][A-Za-z0-9]*(?:\.(?:\d+|[A-Za-z][A-Za-z0-9]*))*$/.test(field)
      || typeof amendment.reason !== "string" || amendment.reason.trim().length === 0) {
      problems.push(`${kind} ${entry.id}: a declared amendment needs exactly a dotted field path and a reason`);
      continue;
    }
    if (["id", "amended", "generationAmended"].includes(field.split(".")[0]) || fields.has(field)) {
      problems.push(`${kind} ${entry.id}: field ${field} cannot be declared as amended here`);
      continue;
    }
    fields.add(field);
    const invalid = applyAmendment(kind, expected, actual, field);
    if (invalid !== null) problems.push(`${kind} ${entry.id}: declared amendment of ${field} ${invalid}`);
  }
  if (!sameValue(expected, actual)) {
    problems.push(`${kind} ${entry.id} differs from its anchor ${kind} at ${firstDifference(expected, actual, entry.id)} without a declared amendment`);
  }
  return problems;
}

// The row the rule expects from an anchor row before any declared amendment: the anchor row
// without its citations of the listed removed targets.
function expectedKeptRow(anchorRow) {
  const expected = structuredClone(anchorRow);
  for (const list of citationLists) {
    if (Array.isArray(expected[list])) expected[list] = expected[list].filter((entry) => !retiredCitation(list, entry));
  }
  return expected;
}

function keptRowFailures(anchorRow, row) {
  return declaredAmendmentFailures("row", expectedKeptRow(anchorRow), row);
}

// The assumptions of this ledger are the assumptions of the anchor ledger, with the same
// identifiers, each equal to its anchor assumption except for the fields it declares in its own
// `amended` list. The narrative fields of the ledger (purpose, closure, state identity) are not
// compared.
function assumptionSuccessionFailures(anchorAssumptions, assumptions) {
  const problems = [];
  const anchorById = new Map(anchorAssumptions.map((assumption) => [assumption.id, assumption]));
  const keptIds = new Set(assumptions.map((assumption) => assumption.id));
  for (const assumption of assumptions) {
    const anchorAssumption = anchorById.get(assumption.id);
    if (anchorAssumption === undefined) problems.push(`assumption ${assumption.id} is not an assumption of the anchor ledger`);
    else problems.push(...declaredAmendmentFailures("assumption", structuredClone(anchorAssumption), assumption));
  }
  for (const assumption of anchorAssumptions) {
    if (!keptIds.has(assumption.id)) problems.push(`anchor assumption ${assumption.id} is missing`);
  }
  return problems;
}

function successionFailures(anchorRows, rows) {
  const problems = [];
  const anchorById = new Map(anchorRows.map((row) => [row.id, row]));
  const keptIds = new Set(rows.map((row) => row.id));
  for (const row of rows) {
    const anchorRow = anchorById.get(row.id);
    if (anchorRow === undefined) problems.push(`row ${row.id} is not a row of the anchor ledger`);
    else problems.push(...keptRowFailures(anchorRow, row));
  }
  for (const row of anchorRows) {
    if (!keptIds.has(row.id) && !retiredEndpoints.has(row.endpoint)) {
      problems.push(`anchor row ${row.id} of endpoint ${row.endpoint} is missing; only profileAdapter and profileGovernor rows are retired`);
    }
  }
  return problems;
}

const postAnchorLedger = readJson(paths.postAnchorLedger);
const postAnchorAssumptions = postAnchorLedger.assumptions ?? [];
const retiredRows = anchorLedger.rows.filter((row) => !postAnchorLedger.rows.some((kept) => kept.id === row.id));
for (const problem of successionFailures(anchorLedger.rows, postAnchorLedger.rows)) fail(`anchor ledger succession: ${problem}`);
const anchorAssumptions = anchorLedger.assumptions ?? [];
const previousAssumptions = previousLedger.assumptions ?? [];
const ledgerAssumptions = ledger.assumptions ?? [];
for (const problem of assumptionSuccessionFailures(anchorAssumptions, postAnchorAssumptions)) {
  fail(`anchor ledger succession: ${problem}`);
}
// Controls of the comparison. The membership controls run on copies of the post-anchor ledger: a dropped kept
// row, an added row, and a dropped assumption are each reported. The content controls run on one
// anchor row and one anchor assumption and on the entries the rule expects from them, so they do
// not depend on what this ledger declares: a removed positive test, a changed title, and a changed
// assumption statement are reported without a declared amendment and accepted with one, and a
// citation of an untracked path that the removed-target list does not name is not dropped without
// a declared amendment.
{
  const reports = (problems, id) => problems.some((problem) => problem.includes(`${id} `));
  const kept = previousLedger.rows.find((row) => !retiredEndpoints.has(row.endpoint));
  if (kept === undefined || !reports(successionFailures(anchorLedger.rows, previousLedger.rows.filter((row) => row !== kept)), kept.id)) {
    fail("anchor ledger succession control: a dropped row was not reported");
  }
  if (!reports(successionFailures(anchorLedger.rows, [...previousLedger.rows, { id: "NAT-CONTROL-01", endpoint: "native" }]), "NAT-CONTROL-01")) {
    fail("anchor ledger succession control: an added row was not reported");
  }
  if (previousAssumptions.length === 0
    || !reports(assumptionSuccessionFailures(anchorAssumptions, previousAssumptions.slice(1)), previousAssumptions[0].id)) {
    fail("anchor ledger succession control: a dropped assumption was not reported");
  }
  const anchorRow = anchorLedger.rows.find((row) => !retiredEndpoints.has(row.endpoint) && (row.positiveActivation ?? []).length > 0);
  const anchorAssumption = anchorAssumptions[0];
  if (anchorRow === undefined || anchorAssumption === undefined) {
    fail("anchor ledger succession control: the anchor ledger has no row or assumption to control");
  } else {
    const declare = (entry, field) => ({ ...entry, amended: [{ field, reason: "control" }] });
    const baseline = expectedKeptRow(anchorRow);
    const withoutPositive = { ...structuredClone(baseline), positiveActivation: baseline.positiveActivation.slice(1) };
    const retitled = { ...structuredClone(baseline), title: `${baseline.title} (changed)` };
    const unlistedPath = "implementation/src/ControlRemovedSourceNotListed.sol";
    const withUnlisted = {
      ...structuredClone(anchorRow),
      finalSourceConsumers: [...(anchorRow.finalSourceConsumers ?? []), { path: unlistedPath, snippet: "control" }],
    };
    const restated = { ...structuredClone(anchorAssumption), statement: `${anchorAssumption.statement} (changed)` };
    const assumptionFailures = (entry) => declaredAmendmentFailures("assumption", structuredClone(anchorAssumption), entry);
    for (const [label, holds] of [
      ["the row expected from an anchor row is accepted", keptRowFailures(anchorRow, baseline).length === 0],
      ["a positive test removed without a declared amendment is reported", reports(keptRowFailures(anchorRow, withoutPositive), anchorRow.id)],
      ["a positive test removed with a declared amendment is accepted", keptRowFailures(anchorRow, declare(withoutPositive, "positiveActivation")).length === 0],
      ["a title changed without a declared amendment is reported", reports(keptRowFailures(anchorRow, retitled), anchorRow.id)],
      ["a title changed with a declared amendment is accepted", keptRowFailures(anchorRow, declare(retitled, "title")).length === 0],
      ["a citation of an untracked path outside the removed-target list is not dropped without a declared amendment",
        !trackedPaths.has(unlistedPath) && !removedPaths.has(unlistedPath) && reports(keptRowFailures(withUnlisted, baseline), anchorRow.id)],
      ["an assumption statement changed without a declared amendment is reported", reports(assumptionFailures(restated), anchorAssumption.id)],
      ["an assumption statement changed with a declared amendment is accepted", assumptionFailures(declare(restated, "statement")).length === 0],
    ]) {
      if (!holds) fail(`anchor ledger succession control failed: ${label}`);
    }
  }
}

// ---------------------------------------------------------------------------
// Succession from the replaced generation
// ---------------------------------------------------------------------------

// The current ledger names the ledger it replaces, with its sha256, and keeps every row and
// assumption of it under the same identifier, each equal to the replaced entry except for the fields
// it lists in its own `generationAmended` list (the declaration rule of `amended` above). Every row
// and assumption that the replaced ledger lacks is listed under generation.addedRows or
// generation.addedAssumptions with its reason, and every listed identifier is such an entry. The
// removed-target record is the replaced ledger's. A further generation replaces this one the same way.
const generation = isObject(ledger.generation) ? ledger.generation : {};
if (generation.replaces?.path !== paths.previousLedger || generation.replaces?.sha256 !== previousLedgerSha256) {
  fail("generation does not name the replaced ledger and its sha256");
}
if (!sameValue(ledger.removedTargets, previousLedger.removedTargets)) fail("the removed-target record differs from the replaced ledger's");

function addedListFailures(kind, list, previousEntries, entries) {
  if (!Array.isArray(list)) return [`generation must list the added ${kind}s`];
  const problems = [];
  const previousIds = new Set(previousEntries.map((entry) => entry.id));
  const currentIds = new Set(entries.map((entry) => entry.id));
  const listed = new Set();
  for (const item of list) {
    if (!isObject(item) || Object.keys(item).sort().join(",") !== "id,reason" || typeof item.id !== "string"
      || typeof item.reason !== "string" || item.reason.trim().length === 0) {
      problems.push(`an added ${kind} needs exactly an id and a reason`);
      continue;
    }
    if (listed.has(item.id)) problems.push(`added ${kind} ${item.id} is listed twice`);
    listed.add(item.id);
    if (previousIds.has(item.id)) problems.push(`added ${kind} ${item.id} is already a ${kind} of the replaced ledger`);
    if (!currentIds.has(item.id)) problems.push(`added ${kind} ${item.id} is not a ${kind} of this ledger`);
  }
  for (const entry of entries) {
    if (!previousIds.has(entry.id) && !listed.has(entry.id)) {
      problems.push(`${kind} ${entry.id} is not a ${kind} of the replaced ledger and is not listed as added`);
    }
  }
  return problems;
}

function generationSuccessionFailures(kind, previousEntries, entries, addedList) {
  const problems = addedListFailures(kind, addedList, previousEntries, entries);
  const previousById = new Map(previousEntries.map((entry) => [entry.id, entry]));
  const currentIds = new Set(entries.map((entry) => entry.id));
  for (const entry of entries) {
    const previousEntry = previousById.get(entry.id);
    if (previousEntry !== undefined) {
      const comparable = structuredClone(previousEntry);
      delete comparable.generationAmended;
      problems.push(...declaredAmendmentFailures(kind, comparable, entry, "generationAmended"));
    } else if (entry.generationAmended !== undefined) {
      problems.push(`${kind} ${entry.id}: an added ${kind} declares no amendment`);
    }
  }
  for (const previousEntry of previousEntries) {
    if (!currentIds.has(previousEntry.id)) problems.push(`${kind} ${previousEntry.id} of the replaced ledger is missing`);
  }
  return problems;
}

const v3Generation = previousLedger.generation;
if (v3Generation.replaces?.path !== paths.postAnchorLedger
    || v3Generation.replaces?.sha256 !== sha256(canonical(paths.postAnchorLedger))) {
  fail("kernel version 3 does not bind the post-anchor ledger");
}
for (const problem of [
  ...generationSuccessionFailures("row", postAnchorLedger.rows, previousLedger.rows, v3Generation.addedRows),
  ...generationSuccessionFailures("assumption", postAnchorAssumptions, previousAssumptions, v3Generation.addedAssumptions),
]) fail(`kernel version 3 generation succession: ${problem}`);
for (const problem of generationSuccessionFailures("row", previousLedger.rows, ledger.rows, generation.addedRows)) {
  fail(`generation succession: ${problem}`);
}
for (const problem of generationSuccessionFailures("assumption", previousAssumptions, ledgerAssumptions, generation.addedAssumptions)) {
  fail(`generation succession: ${problem}`);
}
// Controls of the generation comparison, on copies of this ledger and on one replaced row: a dropped
// row, an added row that is not listed, and a changed title are each reported, and the title change
// is accepted when it is declared.
{
  const reports = (problems, id) => problems.some((problem) => problem.includes(`${id} `));
  const keptRow = ledger.rows.find((row) => previousLedger.rows.some((entry) => entry.id === row.id));
  const replacedRow = previousLedger.rows[0];
  const retitled = { ...structuredClone(replacedRow), title: `${replacedRow.title} (changed)` };
  for (const [label, holds] of [
    ["a dropped row is reported", keptRow !== undefined
      && reports(generationSuccessionFailures("row", previousLedger.rows, ledger.rows.filter((row) => row !== keptRow), generation.addedRows), keptRow.id)],
    ["an added row that is not listed is reported",
      reports(generationSuccessionFailures("row", previousLedger.rows, [...ledger.rows, { id: "NAT-CONTROL-02", endpoint: "native" }], generation.addedRows), "NAT-CONTROL-02")],
    ["a changed title without a declaration is reported",
      reports(declaredAmendmentFailures("row", structuredClone(replacedRow), retitled, "generationAmended"), replacedRow.id)],
    ["a changed title with a declaration is accepted",
      declaredAmendmentFailures("row", structuredClone(replacedRow), { ...retitled, generationAmended: [{ field: "title", reason: "control" }] }, "generationAmended").length === 0],
  ]) {
    if (!holds) fail(`generation succession control failed: ${label}`);
  }
}

// ---------------------------------------------------------------------------
// Pointer resolution
// ---------------------------------------------------------------------------

function resolvePointer(object, pointer) {
  let current = object;
  for (const segment of pointer.match(/[^.[\]]+|\[[^\]]+\]/g) ?? []) {
    if (segment.startsWith("[")) {
      const key = segment.slice(1, -1);
      if (!Array.isArray(current)) return undefined;
      current = current.find((entry) => entry?.id === key || entry?.name === key);
    } else if (Array.isArray(current) && /^\d+$/.test(segment)) {
      current = current[Number(segment)];
    } else {
      current = current?.[segment];
    }
    if (current === undefined) return undefined;
  }
  return current;
}

function factExists(theory, fact) {
  const facts = theoryFacts.get(theory);
  if (!facts) return false;
  if (fact.includes(".")) {
    const [locale, name] = fact.split(".");
    if (facts.has(`locale:${locale}`)) return facts.has(name);
    return facts.has(fact);
  }
  return facts.has(fact);
}

// ---------------------------------------------------------------------------
// Row verification
// ---------------------------------------------------------------------------

const rowReports = [];
const seenIds = new Set();
const citedMutations = new Set();
for (const row of ledger.rows) {
  const report = { id: row.id, endpoint: row.endpoint, declaredStatus: row.status, awaiting: [], issues: [] };
  const issue = (message) => { report.issues.push(message); fail(`${row.id}: ${message}`); };
  if (!/^[A-Z]+-[A-Z0-9]+-\d{2}$/.test(row.id)) issue(`row id shape ${row.id}`);
  if (seenIds.has(row.id)) issue("duplicate row id");
  seenIds.add(row.id);
  if (!endpoints.has(row.endpoint)) issue(`unknown endpoint ${row.endpoint}`);
  if (!statuses.has(row.status)) issue(`unknown status ${row.status}`);
  if (row.status !== "CLOSED" && !row.statusReason) issue("non-closed row without a status reason");

  // abstract condition
  const abstract = row.abstractCondition;
  if (!abstract || abstract === "none") {
    if (row.status === "CLOSED") issue("closed row without an abstract condition");
  } else {
    if (!theories.has(abstract.theory)) issue(`unknown theory ${abstract.theory}`);
    if (!Array.isArray(abstract.facts) || abstract.facts.length === 0) issue("abstract condition without facts");
    for (const fact of abstract.facts ?? []) {
      if (!factExists(abstract.theory, fact)) issue(`fact not found in ${abstract.theory}: ${fact}`);
    }
  }
  if (row.supportingFacts !== undefined && !Array.isArray(row.supportingFacts)) issue("supporting facts must be a list");
  for (const support of Array.isArray(row.supportingFacts) ? row.supportingFacts : []) {
    const facts = supportingTheoryFacts.get(support?.session)?.get(support?.theory);
    if (facts === undefined) { issue(`unknown supporting theory ${support?.session}/${support?.theory}`); continue; }
    if (!Array.isArray(support.facts) || support.facts.length === 0) issue("supporting theory without facts");
    for (const fact of support.facts ?? []) {
      if (!facts.has(fact)) issue(`supporting fact not found in ${support.theory}: ${fact}`);
    }
  }
  if (row.note !== undefined && (typeof row.note !== "string" || row.note.trim().length === 0)) issue("a note must be nonempty text");

  // normative receiver
  if (!Array.isArray(row.normativeReceiver) || row.normativeReceiver.length === 0) issue("no normative receiver");
  for (const pointer of row.normativeReceiver ?? []) {
    if (pointer.startsWith("spec/")) {
      if (!exists(pointer.split("#")[0])) issue(`normative document missing: ${pointer}`);
    } else if (resolvePointer(kernel, pointer) === undefined) {
      issue(`normative pointer does not resolve in the kernel schema: ${pointer}`);
    }
  }

  // final source consumers
  if (!Array.isArray(row.finalSourceConsumers) || row.finalSourceConsumers.length === 0) issue("no source consumer");
  for (const consumer of row.finalSourceConsumers ?? []) {
    if (consumer.kind === "compiler-generated") {
      if (!consumer.note) issue("compiler-generated consumer without a note");
      continue;
    }
    if (!exists(consumer.path)) { issue(`consumer file missing: ${consumer.path}`); continue; }
    const source = readText(consumer.path);
    const snippet = consumer.snippet.replace(/\r\n?/g, "\n");
    const occurrences = source.split(snippet).length - 1;
    const expected = consumer.occurrences ?? 1;
    if (occurrences !== expected) issue(`consumer snippet occurs ${occurrences} times (expected ${expected}) in ${consumer.path}: ${snippet.slice(0, 60)}`);
  }

  // positive activation
  if (!Array.isArray(row.positiveActivation) || row.positiveActivation.length === 0) issue("no positive activation");
  for (const positive of row.positiveActivation ?? []) {
    if (!testExists(positive.contract, positive.test)) issue(`positive test not found: ${positive.contract}.${positive.test}`);
  }

  // consumer-removal negative
  if (!Array.isArray(row.consumerRemovalNegative) || row.consumerRemovalNegative.length === 0) issue("no negative");
  let hasRealNegative = false;
  for (const negative of row.consumerRemovalNegative ?? []) {
    if (negative.mutation) {
      hasRealNegative = true;
      citedMutations.add(negative.mutation);
      const declared = declaredMutations.get(negative.mutation);
      if (!declared) { issue(`mutation not declared: ${negative.mutation}`); continue; }
      if (!testExists(declared.contract, declared.test)) issue(`mutation detector missing: ${negative.mutation}`);
      if (!(row.finalSourceConsumers ?? []).some((consumer) => consumer.path === declared.file)) {
        issue(`mutation ${negative.mutation} mutates ${declared.file}, which is not a consumer file of this row`);
      }
      if (mutationReceiptCurrent) {
        const result = receipts.mutation.data.results.find((entry) => entry.id === negative.mutation);
        if (!result || result.result !== "KILLED") issue(`mutation not killed in the current receipt: ${negative.mutation}`);
      } else {
        report.awaiting.push(`mutation receipt for ${negative.mutation}`);
      }
    } else if (negative.kind === "behavioral-negative") {
      hasRealNegative = true;
      if (!testExists(negative.contract, negative.test)) issue(`behavioral negative test not found: ${negative.contract}.${negative.test}`);
      if (!negative.note) issue("behavioral negative without a note");
    } else if (negative.kind === "redundant-guard") {
      if (!Array.isArray(negative.coveredBy) || negative.coveredBy.length === 0 || !negative.note) issue("redundant guard without coverage or note");
      for (const covering of negative.coveredBy) if (!ledger.rows.some((other) => other.id === covering)) issue(`redundant guard covered by unknown row ${covering}`);
    } else if (negative.kind === "not-applicable") {
      if (!negative.note) issue("not-applicable negative without a note");
    } else {
      issue(`unknown negative shape ${JSON.stringify(negative)}`);
    }
  }
  if (row.status === "CLOSED" && !hasRealNegative) issue("closed row without a mutation or behavioral negative");

  // compiled or downstream consumer
  if (!Array.isArray(row.compiledConsumer) || row.compiledConsumer.length === 0) issue("no compiled consumer");
  for (const compiled of row.compiledConsumer ?? []) {
    if (compiled.kind === "kontrol-proof") {
      if (!testExists("TrustTokenKontrolTest", compiled.proof)) issue(`Kontrol proof input missing: ${compiled.proof}`);
      if (kontrolReceiptCurrent) {
        const proof = receipts.kontrol.data.proofs.find((entry) => entry.id.includes(`${compiled.proof}(`));
        if (!proof || proof.status !== "PASS") issue(`Kontrol proof not passed in the current receipt: ${compiled.proof}`);
      } else {
        report.awaiting.push(`Kontrol receipt for ${compiled.proof}`);
      }
    } else if (compiled.kind === "bridge") {
      const value = resolvePointer(bridge, compiled.path);
      if (value === undefined || (Array.isArray(value) && value.length === 0)) issue(`bridge field missing: ${compiled.path}`);
    } else if (compiled.kind === "bounded-runtime-execution") {
      if (!testExists(compiled.contract, compiled.test)) issue(`runtime execution test not found: ${compiled.contract}.${compiled.test}`);
      if (!(foundryReceiptCurrent && bridgeBindsRuntime)) report.awaiting.push(`Foundry receipt bound to the bridge runtime for ${compiled.test}`);
    } else if (compiled.kind === "vectors") {
      const ids = new Set([
        ...vectors.actions, ...vectors.reversals, ...(vectors.holdings ?? []), ...(vectors.negative ?? []),
        ...(vectors.holdingIdentifierSeparation ? [vectors.holdingIdentifierSeparation] : []),
      ].map((entry) => entry.id));
      for (const id of compiled.ids ?? []) if (!ids.has(id)) issue(`vector missing: ${id}`);
      if (!Array.isArray(compiled.ids) || compiled.ids.length === 0) issue("vectors consumer without ids");
    } else {
      issue(`unknown compiled consumer shape ${JSON.stringify(compiled)}`);
    }
  }
  if (!Array.isArray(row.assumptions)) issue("assumptions must be a list");

  report.effectiveStatus = row.status === "CLOSED"
    ? (report.awaiting.length === 0 ? "CLOSED" : "CLOSED-PENDING-RECEIPT")
    : row.status;
  rowReports.push(report);
}

// every declared fault of the campaign is the negative of at least one row, or is listed as
// campaign-only with the reason it has no row (a fault in a test fixture rather than endpoint code)
for (const entry of ledger.campaignOnlyMutations ?? []) {
  if (!declaredMutations.has(entry.id)) fail(`campaign-only mutation not declared: ${entry.id}`);
  if (!entry.reason) fail(`campaign-only mutation without a reason: ${entry.id}`);
  if (citedMutations.has(entry.id)) fail(`campaign-only mutation is also cited by a row: ${entry.id}`);
  citedMutations.add(entry.id);
}
for (const id of declaredMutations.keys()) {
  if (!citedMutations.has(id)) fail(`declared mutation is not cited by any ledger row: ${id}`);
}

// state and receipt identity tables
for (const entry of ledger.stateIdentity ?? []) {
  for (const subject of ["native", "profileAdapter", "profileGovernor"]) {
    const label = entry[subject];
    if (label === null || label === undefined) continue;
    const storage = bridge.subjects[subject]?.storage ?? [];
    if (!storage.some((slot) => slot.projectionId === label)) fail(`state identity: unknown ${subject} storage projection ${label}`);
  }
}
const receiptFields = kernel.structs.Receipt.fields.map((field) => field.name);
for (const entry of ledger.receiptIdentity ?? []) {
  if (!receiptFields.includes(entry.abiField)) fail(`receipt identity: unknown ABI field ${entry.abiField}`);
  if (!factExists("TRUST_Compositional_State", `${entry.abstract}`) && !theories.get("TRUST_Compositional_State").includes(`  ${entry.abstract} ::`)) {
    fail(`receipt identity: unknown abstract receipt field ${entry.abstract}`);
  }
}
if ((ledger.receiptIdentity ?? []).length !== receiptFields.length) fail("receipt identity table does not cover every receipt field");

// The identity workflow runs before compilation. The package and release workflows
// also check the test slot against the compiled candidate.
if (!theoryOnly && !process.argv.includes("--source-only")) {
  const artifactPath = "out/TrustToken.sol/TrustToken.json";
  const routeTicket = exists(artifactPath)
    ? readJson(artifactPath).storageLayout?.storage.find((entry) => entry.label === "_routeTicket")
    : undefined;
  const testBase = testSources.get("implementation/test/TrustTestBase.t.sol") ?? "";
  const packedSlotMatch = testBase.match(/ROUTE_TICKET_PACKED_SLOT = (\d+);/);
  if (!routeTicket || !packedSlotMatch || Number(packedSlotMatch[1]) !== Number(routeTicket.slot) + 3) {
    fail("route ticket test slot does not match the current compiled candidate; run forge build first");
  }
}

const counts = {
  rows: rowReports.length,
  closed: rowReports.filter((report) => report.effectiveStatus === "CLOSED").length,
  closedPendingReceipt: rowReports.filter((report) => report.effectiveStatus === "CLOSED-PENDING-RECEIPT").length,
  currentMandatory: rowReports.filter((report) => report.declaredStatus === "CURRENT-MANDATORY").length,
  successorMandatory: rowReports.filter((report) => report.declaredStatus === "SUCCESSOR-MANDATORY").length,
  separateProfile: rowReports.filter((report) => report.declaredStatus === "SEPARATE-PROFILE").length,
  notApplicable: rowReports.filter((report) => report.declaredStatus === "NOT-APPLICABLE").length,
};
if (counts.currentMandatory > 0) fail(`${counts.currentMandatory} current mandatory rows remain`);
// In release mode every closed row must be backed by a receipt of the current identity; in
// successor-development mode a missing receipt is reported as pending and owned by the lane index.
const evidenceMode = readJson("evidence/evidence-mode.json");
if (evidenceMode.mode === "release" && counts.closedPendingReceipt > 0) {
  fail(`release mode: ${counts.closedPendingReceipt} closed rows await a receipt of the current identity`);
}
if (counts.successorMandatory > 0 && ledger.closure.status !== "CONDITIONAL") fail("closure cannot leave CONDITIONAL while successor mandatory rows remain");
if (counts.successorMandatory === 0 && ledger.closure.status === "CONDITIONAL") fail("closure is CONDITIONAL without a successor mandatory row naming the missing link");

// ---------------------------------------------------------------------------
// Rendered artifacts
// ---------------------------------------------------------------------------

const isabelleString = (value) => {
  if (!/^[A-Za-z0-9_./:()\-,+@= ]*$/.test(value)) fail(`unsafe Isabelle string: ${value}`);
  return `''${value}''`;
};
const identifier = (id) => id.replace(/-/g, "_");
const baseImports = ["TRUST_End_To_End_Composition", "TRUST_Reusable_Summaries", "TRUST_Decoder_Guard_Words", "TRUST_M4_Action_Reversal_Row_Corollaries"];
const importsOf = (name) => (theories.get(name)?.match(/^\s*imports([\s\S]*?)\bbegin\b/m)?.[1] ?? "")
  .split(/\s+/).map((entry) => entry.replace(/"/g, "")).filter((entry) => theories.has(entry));
const reached = new Set();
const reach = (name) => { if (reached.has(name)) return; reached.add(name); for (const next of importsOf(name)) reach(next); };
const theoryImports = [...baseImports];
for (const name of baseImports) reach(name);
for (const name of [...new Set(ledger.rows.filter((row) => row.abstractCondition && row.abstractCondition !== "none")
  .map((row) => row.abstractCondition.theory))].sort()) {
  if (!reached.has(name)) { theoryImports.push(name); reach(name); }
}
const rowLemmas = ledger.rows
  .filter((row) => row.abstractCondition && row.abstractCondition !== "none")
  .map((row) => `lemmas obligation_row_${identifier(row.id)} = ${row.abstractCondition.facts.filter((fact) => !fact.startsWith("locale:")).join(" ")}`)
  .join("\n");
const theory = `(* GENERATED by scripts/verify-obligation-ledger-v3.mjs. DO NOT EDIT. *)
theory TRUST_Obligation_Ledger_Generated
  imports
${theoryImports.map((name) => `    ${name}`).join("\n")}
begin

definition obligation_ledger_sha256 :: string where
  "obligation_ledger_sha256 = ${isabelleString(ledgerSha256)}"

definition obligation_ledger_bridge_schema_sha256 :: string where
  "obligation_ledger_bridge_schema_sha256 = ${isabelleString(bridgeSchemaSha256)}"

definition obligation_ledger_closure_status :: string where
  "obligation_ledger_closure_status = ${isabelleString(ledger.closure.status)}"

definition obligation_ledger_row_ids :: "string list" where
  "obligation_ledger_row_ids =
    [${ledger.rows.map((row) => isabelleString(row.id)).join(",\n     ")}]"

definition obligation_ledger_current_mandatory_rows :: "string list" where
  "obligation_ledger_current_mandatory_rows =
    [${ledger.rows.filter((row) => row.status === "CURRENT-MANDATORY").map((row) => isabelleString(row.id)).join(", ")}]"

text \\<open>
  Each row below names the Isabelle facts that state its abstract condition.
  The build fails when a cited fact no longer exists, so the ledger cannot
  drift from the theories it points into.
\\<close>

${rowLemmas}

theorem obligation_ledger_rows_are_distinct:
  "distinct obligation_ledger_row_ids"
  by (simp add: obligation_ledger_row_ids_def)

theorem obligation_ledger_has_no_current_mandatory_rows:
  "obligation_ledger_current_mandatory_rows = []"
  by (simp add: obligation_ledger_current_mandatory_rows_def)

theorem obligation_ledger_binds_the_generated_bridge:
  "obligation_ledger_bridge_schema_sha256 = runtime_bridge_schema_sha256"
  by (simp add: obligation_ledger_bridge_schema_sha256_def runtime_bridge_schema_sha256_def)

theorem obligation_ledger_closure_status_is_declared:
  "obligation_ledger_closure_status = ${isabelleString(ledger.closure.status)}"
  by (simp add: obligation_ledger_closure_status_def)

end
`;

const summary = {
  trust12Anchor,
  schema: "erc-trust-obligation-ledger-summary-v3",
  candidate: ledger.candidate,
  ledger: { path: paths.ledger, sha256: ledgerSha256 },
  replacedLedger: {
    path: paths.previousLedger,
    sha256: previousLedgerSha256,
    rows: previousLedger.rows.length,
    addedRows: (generation.addedRows ?? []).map((entry) => entry.id),
    addedAssumptions: (generation.addedAssumptions ?? []).map((entry) => entry.id),
    amendedFields: ledger.rows.filter((row) => row.generationAmended !== undefined)
      .map((row) => ({ id: row.id, fields: row.generationAmended.map((amendment) => amendment.field) })),
    amendedAssumptions: ledgerAssumptions.filter((assumption) => assumption.generationAmended !== undefined)
      .map((assumption) => ({ id: assumption.id, fields: assumption.generationAmended.map((amendment) => amendment.field) })),
  },
  anchorLedger: {
    path: paths.anchorLedger,
    commit: TRUST12_ANCHOR_COMMIT,
    rows: anchorLedger.rows.length,
    comparedWith: paths.postAnchorLedger,
    retiredRows: retiredRows.map((row) => row.id),
    amendedFields: postAnchorLedger.rows.filter((row) => row.amended !== undefined)
      .map((row) => ({ id: row.id, fields: row.amended.map((amendment) => amendment.field) })),
    amendedAssumptions: postAnchorAssumptions.filter((assumption) => assumption.amended !== undefined)
      .map((assumption) => ({ id: assumption.id, fields: assumption.amended.map((amendment) => amendment.field) })),
    removedTargets: {
      paths: removedPaths.size,
      testContracts: removedContracts.size,
      mutations: removedMutations.size,
      bridgeSubjects: removedBridgeSubjects.length,
    },
  },
  bridgeSchema: { path: paths.bridgeSchema, sha256: bridgeSchemaSha256 },
  runtimeTemplateSha256: runtimeSha256,
  bridgeBindsRuntime,
  receipts: Object.fromEntries(Object.entries(receipts).map(([lane, receipt]) => [lane, receipt ? { path: receipt.path, sha256: receipt.sha256 } : null])),
  receiptCurrency: { mutation: mutationReceiptCurrent, kontrol: kontrolReceiptCurrent, foundry: foundryReceiptCurrent },
  counts,
  rows: rowReports.map((report) => ({ id: report.id, endpoint: report.endpoint, declaredStatus: report.declaredStatus, effectiveStatus: report.effectiveStatus, awaiting: report.awaiting })),
  claim: ledger.claimLadder.current,
  closure: ledger.closure.status,
  generatedTheory: { path: paths.theory, sha256: sha256(Buffer.from(theory, "utf8")) },
};
const closure = {
  trust12Anchor,
  schema: "erc-trust-central-refinement-closure-v3",
  kind: "ERC_TRUST_CENTRAL_REFINEMENT_CLOSURE_V3",
  candidate: ledger.candidate,
  status: ledger.closure.status,
  claim: ledger.claimLadder,
  identity: {
    ledgerSha256,
    replacedLedgerSha256: previousLedgerSha256,
    bridgeSchemaSha256,
    runtimes: Object.fromEntries(Object.entries(bridge.subjects).map(([subject, entry]) => [subject, entry.runtime])),
    deterministicBuildRuntimeSha256: runtimeSha256,
    bridgeBindsRuntime,
  },
  preservation: ledger.closure.preservation,
  reflection: ledger.closure.reflection,
  routeExhaustiveness: {
    theorems: ["native_routes_are_exhaustive", "profile_adapter_routes_are_exhaustive", "profile_governor_routes_are_exhaustive", "generic_dispatcher_selector_is_unclassified"],
    subjects: Object.fromEntries(Object.entries(bridge.subjects).map(([subject, entry]) => [subject, {
      classifiedSelectors: entry.routes.length,
      classes: Object.fromEntries(Object.entries(entry.routes.reduce((acc, route) => ({ ...acc, [route.routeClass]: (acc[route.routeClass] ?? 0) + 1 }), {})).sort()),
    }])),
    nonconformantPath: "any selector outside the classified set falls through the compiler dispatcher and reverts with empty data (generic_dispatcher_revert_is_not_typed_failure)",
  },
  stateIdentity: ledger.stateIdentity,
  stateIdentityScope: ledger.stateIdentityScope,
  receiptIdentity: ledger.receiptIdentity,
  assumptions: ledger.assumptions,
  counts,
  rows: rowReports.map((report) => ({ id: report.id, effectiveStatus: report.effectiveStatus })),
  supersededCandidate2: ledger.supersededCandidate2,
};

summary.closureRecord = { path: paths.closure, sha256: sha256(Buffer.from(text(closure), "utf8")) };

const rendered = theoryOnly ? [
  { path: paths.theory, content: theory },
] : [
  { path: paths.theory, content: theory },
  { path: paths.summary, content: text(summary) },
  { path: paths.closure, content: text(closure) },
];
if (failures.length) { for (const failure of failures) console.error(failure); process.exit(1); }
if (writeMode) {
  for (const entry of rendered) writeFileSync(abs(entry.path), entry.content, "utf8");
} else {
  for (const entry of rendered) {
    if (!exists(entry.path) || readText(entry.path) !== entry.content) fail(`rendered artifact drift: ${entry.path} (rerun with --write)`);
  }
}

if (failures.length) {
  for (const failure of failures) console.error(failure);
  process.exit(1);
}
console.log(JSON.stringify({
  status: theoryOnly ? "PASS_THEORY_ONLY_BOOTSTRAP_NONCLAIM"
    : counts.closedPendingReceipt === 0 ? "PASS" : "PASS_PENDING_RECEIPTS",
  rows: counts,
  claim: ledger.claimLadder.current,
  closure: ledger.closure.status,
  ledgerSha256,
}, null, 2));
