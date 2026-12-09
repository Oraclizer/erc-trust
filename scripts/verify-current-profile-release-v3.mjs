// SPDX-License-Identifier: BSD-3-Clause
//
// Successor evidence index: one lane per evidence class, each either PASS
// (a receipt binds the exact current source, formal, or runtime identity) or
// PENDING (no receipt binds the current identity yet).
//
// Receipts come from two places. A successor receipt under evidence/successor/
// is written for the current tree; if it exists it must bind the current
// identity, or the lane fails, because expected identities are never
// overwritten to match new output. Without one, the lane reads the TRUST 1.2
// receipt at its original path. Those receipts are pinned to the TRUST 1.2
// anchor commit byte for byte (scripts/verify-trust12-anchor.mjs). An anchor
// receipt passes the lane only while the lane's inputs are byte-identical to the
// anchor inputs; once they differ, the lane is PENDING until the Last Call
// freeze records evidence for the frozen source. The TRUST 1.2 gate itself runs
// on the anchor commit (scripts/replay-trust12-anchor.sh), never on this tree.
//
// Whether PENDING lanes are acceptable is decided by evidence/evidence-mode.json.
// In release mode every lane must be PASS. `--require-release` additionally
// refuses any mode other than release, for the tag validation workflow.
//
// Usage:
//   node scripts/verify-current-profile-release-v3.mjs            check the committed index
//   node scripts/verify-current-profile-release-v3.mjs --write    rewrite the index from the receipts
//   node scripts/verify-current-profile-release-v3.mjs --require-release

import { formalIdentity } from "./lib/formal-inputs.mjs";
import { createHash } from "node:crypto";
import { mutationInputMatches } from "./verify-trust12-evidence-reuse.mjs";
import { existsSync, readFileSync, readdirSync, writeFileSync } from "node:fs";
import { dirname, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { validateMutationDefinitionBinding } from "./lib/mutation-campaign.mjs";
import { TRUST12_ANCHOR_COMMIT, verifyTrust12Anchor } from "./lib/trust12-anchor.mjs";

const root = resolve(dirname(fileURLToPath(import.meta.url)), "..");
const modePath = "evidence/evidence-mode.json";
const indexPath = "evidence/current-profile-release-index-v3.json";
const historicalIndexPath = "evidence/candidate-2/current-profile-release-index-v2.json";
const expectationsPath = "evidence/evidence-expectations-v3.json";
const successorDirectory = "evidence/successor";
const freezeOwner = "Last Call freeze: bytecode-level evidence is recorded once, for the frozen source";
// Receipt paths of the TRUST 1.2 anchor. Successor receipts use the same file name under
// evidence/successor/ and never overwrite these paths.
const receiptPaths = {
  runtime: "evidence/deterministic-build.json",
  foundry: "evidence/foundry-results-v3.json",
  mutation: "evidence/mutation-results.json",
  isabelleBuild: "evidence/isabelle-results-v3.json",
  kontrol: "evidence/kontrol-results-v3.json",
  independentReproduction: "evidence/independent-reproduction-kernel-v3.json",
  certora: "evidence/certora-results-v3.json",
  runtimeBinding: "evidence/runtime-binding-v3.json",
};
const args = new Set(process.argv.slice(2));
const writeMode = args.has("--write");
const requireRelease = args.has("--require-release");
const selfTest = args.has("--self-test");
const EIP170_LIMIT = 24_576;

const sha256 = (value) => createHash("sha256").update(value).digest("hex");
const bytes = (path) => readFileSync(resolve(root, path));
const canonicalBytes = (path) => Buffer.from(bytes(path).toString("utf8").replace(/\r\n?/g, "\n"), "utf8");
const json = (path) => JSON.parse(bytes(path).toString("utf8"));
const exists = (path) => existsSync(resolve(root, path));
const check = (condition, message) => {
  if (!condition) throw new Error(message);
};
const fileRef = (path) => ({ path, sha256: sha256(canonicalBytes(path)) });
const stable = (value) => {
  if (Array.isArray(value)) return value.map(stable);
  if (value !== null && typeof value === "object") {
    return Object.fromEntries(Object.keys(value).sort().map((key) => [key, stable(value[key])]));
  }
  return value;
};
const text = (value) => `${JSON.stringify(stable(value), null, 2)}\n`;

function walk(path) {
  if (!exists(path)) return [];
  return readdirSync(resolve(root, path), { withFileTypes: true }).flatMap((entry) => {
    const child = `${path}/${entry.name}`;
    return entry.isDirectory() ? walk(child) : [child];
  });
}

function rootOf(paths) {
  const sorted = [...paths].sort((left, right) => (left < right ? -1 : left > right ? 1 : 0));
  return sha256(Buffer.from(sorted.map((path) => `${sha256(bytes(path))}  ${path}\n`).join(""), "utf8"));
}

function sourceRoot() {
  return rootOf([...walk("implementation/src"), ...walk("implementation/test"), "foundry.toml"]);
}

function formalRoot() { return formalIdentity(root); }

function inputsRoot(path) {
  const paths = walk(path);
  return paths.length === 0 ? null : rootOf(paths);
}

// A receipt binds the byte root of the sources or theories it ran on, recomputed here from the
// working tree. The commit a receipt names is provenance, not a gate: the trunk is reached by
// GitHub merges that rewrite commit identities (rebase for own pull requests, squash for
// external ones), so the recorded commit is never an ancestor of main. The recorders check at
// record time that the named commit carries the declared root; this verifier checks that the
// declared root is the root of the tree it runs on.

function declaredMutationIds() {
  return json("scripts/mutation-campaign-v1.json").definitions.map((definition) => definition.id);
}

// The receipt a lane reads: a successor receipt when present, otherwise the anchor receipt.
function laneReceipt(lane) {
  const successor = `${successorDirectory}/${receiptPaths[lane].slice("evidence/".length)}`;
  if (exists(successor)) return { path: successor, origin: "successor", data: json(successor) };
  if (exists(receiptPaths[lane])) return { path: receiptPaths[lane], origin: "anchor", data: json(receiptPaths[lane]) };
  return null;
}

// A receipt that binds the current identity passes after full validation. A successor receipt
// that binds another identity fails. An anchor receipt that binds another identity leaves the
// lane PENDING: it remains the TRUST 1.2 receipt of the anchor, not evidence about this tree.
function bindingDecision(lane, receipt, bindsCurrent, label) {
  if (bindsCurrent) return "validate";
  check(receipt.origin === "anchor", `${label} successor receipt binds a different identity: ${receipt.path}`);
  return "pending";
}

function anchorPending(lane, receipt, owner) {
  return {
    status: "PENDING",
    receipt: receiptPaths[lane],
    owner,
    anchorReceipt: { ...fileRef(receipt.path), commit: TRUST12_ANCHOR_COMMIT, bindsCurrentInputs: false },
  };
}

function receiptSource(receipt) {
  return receipt.origin === "anchor"
    ? { inheritedFromAnchor: TRUST12_ANCHOR_COMMIT }
    : { successorReceipt: true };
}

const fullSha = (value) => typeof value === "string" && /^[0-9a-f]{40}$/.test(value);

function exactNonemptySet(actual, expected, label) {
  check(Array.isArray(expected) && expected.length > 0, `${label} expected identifier set is empty`);
  check(Array.isArray(actual) && actual.length > 0, `${label} actual identifier set is empty`);
  check(new Set(expected).size === expected.length, `${label} expected identifier set has duplicates`);
  check(new Set(actual).size === actual.length, `${label} actual identifier set has duplicates`);
  check(JSON.stringify([...actual].sort()) === JSON.stringify([...expected].sort()), `${label} identifier set mismatch`);
}

function requireRunProvenance(run, provider, label) {
  check(run && typeof run === "object", `${label} run provenance missing`);
  check(run.provider === provider, `${label} provider mismatch`);
  check(typeof run.runId === "string" && run.runId.length > 0, `${label} run id missing`);
  check(typeof run.startedAt === "string" && !Number.isNaN(Date.parse(run.startedAt)), `${label} start timestamp missing`);
  check(typeof run.finishedAt === "string" && !Number.isNaN(Date.parse(run.finishedAt)), `${label} finish timestamp missing`);
  check(typeof run.replay === "string" && run.replay.length > 0, `${label} replay command missing`);
}

function requireExactInputRoot(receiptRoot, expectedRoot, expectedPaths, inputs, label) {
  check(typeof expectedRoot === "string" && /^[0-9a-f]{64}$/.test(expectedRoot), `${label} expected input root missing`);
  exactNonemptySet(expectedPaths, expectedPaths, `${label} expected inputs`);
  check(Array.isArray(inputs) && inputs.length > 0, `${label} input set is empty`);
  exactNonemptySet(inputs.map((input) => input.path), expectedPaths, `${label} inputs`);
  for (const input of inputs) {
    check(typeof input.sha256 === "string" && input.sha256 === sha256(bytes(input.path)), `${label} input drift: ${input.path}`);
  }
  check(rootOf(expectedPaths) === expectedRoot, `${label} expected input root drift`);
  check(receiptRoot === expectedRoot, `${label} input root mismatch`);
}

function requirePositiveTotal(total, label) {
  check(Number.isInteger(total) && total > 0, `${label} total must be positive`);
}

function expectRejected(fn, label) {
  let rejected = false;
  try { fn(); } catch { rejected = true; }
  check(rejected, `self-test did not reject ${label}`);
}

function foundryChecksPass(checks) {
  return checks?.tests?.failed === 0 && checks?.lintErrors === 0
    && checks?.format === "PASS" && checks?.buildAndSize === "PASS";
}

function validateKontrolReceipt(receipt, expected, expectedRoot, expectedRuntime) {
  check(receipt.schema === "erc-trust-kontrol-results-v3", "Kontrol receipt schema");
  check(receipt.status === "PASS", "Kontrol receipt status");
  requirePositiveTotal(receipt.summary?.total, "Kontrol proofs");
  check(receipt.proofs.length === receipt.summary.total, "Kontrol proof array/count mismatch");
  const passed = receipt.proofs.filter((proof) => proof.status === "PASS").length;
  check(receipt.proofs.every((proof) => proof.status === "PASS"), "Kontrol proof result is not PASS");
  check(receipt.summary.passed === passed && receipt.summary.failed === receipt.summary.total - passed,
    "Kontrol summary does not match proof results");
  exactNonemptySet(receipt.proofs.map((proof) => proof.id), expected.expectedProofIds, "Kontrol proofs");
  requireRunProvenance(receipt.run, expected.provider, "Kontrol");
  requireExactInputRoot(receipt.inputsRootSha256, expectedRoot, expected.expectedInputPaths, receipt.sourceInputs, "Kontrol");
  check(expected.expectedInputsRootSha256 === expectedRoot, "Kontrol expected input root drift");
  check(receipt.runtimeBinding?.runtimeSha256 === expectedRuntime, "Kontrol receipt binds a different runtime");
}

function validateCertoraReceipt(receipt, expected, expectedRoot, expectedRuntime) {
  check(receipt.schema === "erc-trust-certora-results-v3", "Certora receipt schema");
  check(receipt.status === "PASS", "Certora receipt status");
  requirePositiveTotal(receipt.rules?.total, "Certora rules");
  check(receipt.rules.names.length === receipt.rules.total, "Certora rule names/count mismatch");
  check(Array.isArray(receipt.ruleResults) && receipt.ruleResults.length === receipt.rules.total,
    "Certora rule result array/count mismatch");
  check(receipt.ruleResults.every((rule) => rule.status === "PASS"), "Certora rule result is not PASS");
  exactNonemptySet(receipt.rules.names, expected.expectedRuleIds, "Certora rules");
  exactNonemptySet(receipt.ruleResults.map((rule) => rule.id), expected.expectedRuleIds, "Certora rule results");
  check(receipt.rules.success === receipt.rules.total && receipt.rules.fail === 0 && receipt.rules.sanityFail === 0
    && receipt.rules.timeout === 0 && receipt.rules.unknown === 0, "Certora summary does not describe exact success");
  requireRunProvenance(receipt.run, expected.provider, "Certora");
  check(receipt.run.runId === receipt.run.runHash, "Certora run id/hash mismatch");
  check(typeof receipt.run.outputNamespace === "string" && /^\d+$/.test(receipt.run.outputNamespace),
    "Certora output namespace missing");
  check(receipt.run.outputNamespace === expected.expectedOutputNamespace, "Certora output namespace mismatch");
  check(typeof receipt.run.runHash === "string" && /^[0-9a-f]{32}$/.test(receipt.run.runHash),
    "Certora run hash format");
  const runUrl = new URL(receipt.run.url);
  check(runUrl.protocol === "https:" && runUrl.hostname === "prover.certora.com"
    && runUrl.pathname === `/output/${receipt.run.outputNamespace}/${receipt.run.runHash}`, "Certora run URL mismatch");
  check(receipt.run.processExit === 0 && receipt.run.terminalResult === expected.expectedTerminalResult,
    "Certora terminal provenance missing");
  check(receipt.toolchain?.certoraCli === expected.expectedCertoraCli
    && receipt.toolchain?.certoraServer === expected.expectedCertoraServer
    && receipt.toolchain?.solidity === expected.expectedSolidity
    && receipt.toolchain?.ruleSanity === expected.expectedRuleSanity, "Certora toolchain provenance mismatch");
  requireExactInputRoot(receipt.inputsRootSha256, expectedRoot, expected.expectedInputPaths, receipt.inputs, "Certora");
  check(expected.expectedInputsRootSha256 === expectedRoot, "Certora expected input root drift");
  check(receipt.runtimeTemplateSha256 === expectedRuntime, "Certora receipt binds a different runtime");
}

// ---------------------------------------------------------------------------
// Mode
// ---------------------------------------------------------------------------

check(exists(modePath), `evidence mode file missing: ${modePath}`);
check(exists(expectationsPath), `evidence expectations missing: ${expectationsPath}`);
const mode = json(modePath);
const expectations = json(expectationsPath);
check(expectations.schema === "erc-trust-evidence-expectations-v3", "evidence expectations schema drift");
check(mode.schema === "erc-trust-evidence-mode-v1", "evidence mode schema drift");
check(["successor-development", "release"].includes(mode.mode), `unsupported evidence mode: ${mode.mode}`);
check(mode.pendingAllowed === (mode.mode !== "release"), "pendingAllowed must follow the mode");
check(typeof mode.candidate === "string" && /^\d+\.\d+\.\d+-candidate\.\d+$/.test(mode.candidate), "candidate label");
if (requireRelease) check(mode.mode === "release", "release mode required");
const candidate = mode.candidate;

// ---------------------------------------------------------------------------
// Identity of the tree under verification
// ---------------------------------------------------------------------------

const trust12Anchor = verifyTrust12Anchor(root);
exactNonemptySet(expectations.kontrol.expectedInputPaths, expectations.kontrol.expectedInputPaths, "frozen Kontrol inputs");
const identity = {
  sourceRootAlgorithm: "sha256-raw-files-case-sensitive-path-order-v1",
  sourceRootSha256: sourceRoot(),
  formalRoot: formalRoot(),
  kontrolInputsSha256: rootOf(expectations.kontrol.expectedInputPaths),
  // The frozen Certora inputs are the ERC-3643 Partial harness and adapter sources of the anchor
  // commit. When any of them is no longer in the tree there is no current input root, and the
  // Certora lanes are pending.
  certoraInputsSha256: expectations.certora.expectedInputPaths.length > 0
      && expectations.certora.expectedInputPaths.every((path) => exists(path))
    ? rootOf(expectations.certora.expectedInputPaths)
    : null,
};
check(["FROZEN_PENDING_APPROVAL_OR_RUN", "RECORDED_PASS"].includes(expectations.certora.status),
  "unsupported Certora expectation status");
check(expectations.certora.runtimeSubject === "profileAdapter", "frozen Certora runtime subject");
exactNonemptySet(
  expectations.certora.expectedInputPaths,
  expectations.certora.expectedInputPaths,
  "frozen Certora inputs",
);
exactNonemptySet(expectations.certora.expectedRuleIds, expectations.certora.expectedRuleIds, "frozen Certora rules");
// The frozen expectations describe the anchor inputs. When the current inputs differ, the
// Kontrol or Certora lane is pending rather than failing (see the lanes below).
const kontrolInputsFrozen = expectations.kontrol.expectedInputsRootSha256 === identity.kontrolInputsSha256;
const certoraInputsFrozen = expectations.certora.expectedInputsRootSha256 === identity.certoraInputsSha256;

if (selfTest) {
  // The mutations run on the anchor Kontrol receipt while its inputs are unchanged, and on a
  // fixture bound to the current bytes of one source otherwise, so the controls do not depend on
  // whether the current tree still equals the anchor.
  const expectedRuntime = json(receiptPaths.runtime).buildA.runtimeSha256;
  const anchorKontrol = json(receiptPaths.kontrol);
  const fixtureInput = "implementation/src/TrustToken.sol";
  const kontrolFixtureExpected = {
    ...expectations.kontrol,
    expectedInputPaths: [fixtureInput],
    expectedInputsRootSha256: rootOf([fixtureInput]),
    expectedProofIds: anchorKontrol.proofs.map((proof) => proof.id),
  };
  const kontrolBase = kontrolInputsFrozen && anchorKontrol.inputsRootSha256 === identity.kontrolInputsSha256
    ? { receipt: anchorKontrol, expected: expectations.kontrol, root: identity.kontrolInputsSha256 }
    : {
      receipt: {
        ...structuredClone(anchorKontrol),
        sourceInputs: [{ path: fixtureInput, sha256: sha256(bytes(fixtureInput)) }],
        inputsRootSha256: kontrolFixtureExpected.expectedInputsRootSha256,
        runtimeBinding: { ...anchorKontrol.runtimeBinding, runtimeSha256: expectedRuntime },
      },
      expected: kontrolFixtureExpected,
      root: kontrolFixtureExpected.expectedInputsRootSha256,
    };
  const kontrol = kontrolBase.receipt;
  validateKontrolReceipt(kontrol, kontrolBase.expected, kontrolBase.root, expectedRuntime);
  for (const [label, mutate] of [
    ["zero proof total", (value) => { value.summary = { total: 0, passed: 0, failed: 0 }; value.proofs = []; }],
    ["failed proof hidden by summary", (value) => { value.proofs[0].status = "FAIL"; }],
    ["proof count mismatch", (value) => { value.summary.total = 1; value.summary.passed = 1; }],
    ["missing exact input", (value) => { value.sourceInputs.pop(); }],
    ["wrong input root", (value) => { value.inputsRootSha256 = "0".repeat(64); }],
    ["missing run provenance", (value) => { delete value.run.runId; }],
  ]) {
    const changed = structuredClone(kontrol);
    mutate(changed);
    expectRejected(() => validateKontrolReceipt(changed, kontrolBase.expected, kontrolBase.root, expectedRuntime), label);
  }
  const foundryChecks = json(receiptPaths.foundry).checks;
  check(foundryChecksPass(foundryChecks), "committed Foundry check aggregate is not PASS");
  for (const [label, mutate] of [
    ["Foundry format failure", (value) => { value.format = "FAIL"; }],
    ["Foundry build-and-size failure", (value) => { value.buildAndSize = "FAIL"; }],
  ]) {
    const changed = structuredClone(foundryChecks);
    mutate(changed);
    check(!foundryChecksPass(changed), `self-test did not reject ${label}`);
  }
  const zeroCertora = {
    schema: "erc-trust-certora-results-v3", status: "PASS", rules: { total: 0, success: 0, fail: 0, sanityFail: 0, timeout: 0, unknown: 0, names: [] },
    ruleResults: [], inputs: [], inputsRootSha256: null, runtimeTemplateSha256: expectedRuntime,
    run: { provider: "certora-cloud", runId: "x", runHash: "x", outputNamespace: "1", url: "https://prover.certora.com/output/1/x", processExit: 0, terminalResult: "ok", startedAt: "2026-01-01T00:00:00Z", finishedAt: "2026-01-01T00:01:00Z", replay: "fixture" },
  };
  expectRejected(() => validateCertoraReceipt(zeroCertora, expectations.certora, identity.certoraInputsSha256, expectedRuntime), "zero Certora rules and inputs");
  const certoraExpected = {
    provider: "certora-cloud",
    expectedOutputNamespace: "1",
    expectedCertoraCli: "fixture-cli",
    expectedCertoraServer: "fixture-server",
    expectedSolidity: "fixture-solidity",
    expectedRuleSanity: "advanced",
    expectedTerminalResult: "No errors found by Prover!",
    expectedInputPaths: ["implementation/src/TrustToken.sol"],
    expectedInputsRootSha256: rootOf(["implementation/src/TrustToken.sol"]),
    expectedRuleIds: ["rule-a"],
  };
  const certoraGood = {
    schema: "erc-trust-certora-results-v3", status: "PASS",
    rules: { total: 1, success: 1, fail: 0, sanityFail: 0, timeout: 0, unknown: 0, names: ["rule-a"] },
    ruleResults: [{ id: "rule-a", status: "PASS" }],
    inputs: [{ path: "implementation/src/TrustToken.sol", sha256: sha256(bytes("implementation/src/TrustToken.sol")) }],
    inputsRootSha256: certoraExpected.expectedInputsRootSha256,
    runtimeTemplateSha256: expectedRuntime,
    toolchain: { certoraCli: "fixture-cli", certoraServer: "fixture-server", solidity: "fixture-solidity", ruleSanity: "advanced" },
    run: { provider: "certora-cloud", runId: "0123456789abcdef0123456789abcdef", runHash: "0123456789abcdef0123456789abcdef", outputNamespace: "1", url: "https://prover.certora.com/output/1/0123456789abcdef0123456789abcdef", processExit: 0, terminalResult: "No errors found by Prover!", startedAt: "2026-01-01T00:00:00Z", finishedAt: "2026-01-01T00:01:00Z", replay: "fixture" },
  };
  validateCertoraReceipt(certoraGood, certoraExpected, certoraExpected.expectedInputsRootSha256, expectedRuntime);
  for (const [label, mutate] of [
    ["Certora failed rule", (value) => { value.ruleResults[0].status = "FAIL"; }],
    ["Certora missing source input", (value) => { value.inputs = []; }],
    ["Certora insecure URL", (value) => { value.run.url = value.run.url.replace("https:", "http:"); }],
    ["Certora wrong URL path", (value) => { value.run.url += "/extra"; }],
    ["Certora empty terminal result", (value) => { value.run.terminalResult = ""; }],
    ["Certora contradictory terminal result", (value) => { value.run.terminalResult = "Errors found by Prover!"; }],
    ["Certora wrong namespace", (value) => { value.run.outputNamespace = "2"; value.run.url = value.run.url.replace("/1/", "/2/"); }],
    ["Certora malformed run hash", (value) => { value.run.runId = "x"; value.run.runHash = "x"; value.run.url = "https://prover.certora.com/output/1/x"; }],
    ["Certora mismatched CLI", (value) => { value.toolchain.certoraCli = ""; }],
    ["Certora mismatched server", (value) => { value.toolchain.certoraServer = ""; }],
  ]) {
    const changed = structuredClone(certoraGood);
    mutate(changed);
    expectRejected(() => validateCertoraReceipt(changed, certoraExpected, certoraExpected.expectedInputsRootSha256, expectedRuntime), label);
  }
  expectRejected(() => bindingDecision("foundry", { origin: "successor", path: `${successorDirectory}/foundry-results-v3.json` }, false, "self-test"),
    "successor receipt that binds another identity");
  check(bindingDecision("foundry", { origin: "anchor", path: receiptPaths.foundry }, false, "self-test") === "pending",
    "self-test did not leave a stale anchor receipt pending");
  check(bindingDecision("foundry", { origin: "anchor", path: receiptPaths.foundry }, true, "self-test") === "validate",
    "self-test did not validate a current anchor receipt");
  console.log("successor evidence verifier self-test PASS: Foundry, full Kontrol, and Certora receipt mutations and stale successor receipts rejected");
  process.exit(0);
}

// ---------------------------------------------------------------------------
// Lanes
// ---------------------------------------------------------------------------

const lanes = {};
const pending = (lane, owner) => ({ status: "PENDING", receipt: receiptPaths[lane] ?? null, owner });

// runtime: deterministic double build of the native runtime
let runtimeTemplateSha256 = null;
let certoraRuntimeTemplateSha256 = null;
let deterministicReceipt = null;
const runtimeReceipt = laneReceipt("runtime");
const runtimeDecision = runtimeReceipt && bindingDecision("runtime", runtimeReceipt,
  runtimeReceipt.data.candidateInput?.sourceRootSha256 === identity.sourceRootSha256, "deterministic build");
if (!runtimeReceipt) {
  lanes.runtime = pending("runtime", freezeOwner);
} else if (runtimeDecision === "pending") {
  lanes.runtime = anchorPending("runtime", runtimeReceipt, freezeOwner);
} else {
  const deterministic = runtimeReceipt.data;
  check(deterministic.schema === "erc-trust-deterministic-build-v3", "deterministic build receipt schema");
  for (const key of ["native", "erc3643Adapter", "profileGovernor"]) {
    check(deterministic.buildA.subjects?.[key]?.runtimeSha256 && deterministic.buildA.subjects[key].runtimeBytes <= EIP170_LIMIT, `deterministic build receipt lacks subject ${key}`);
  }
  check(deterministic.status === "PASS", "deterministic build status");
  check(JSON.stringify(deterministic.buildA) === JSON.stringify(deterministic.buildB), "deterministic build pair mismatch");
  check(deterministic.buildA.runtimeBytes <= EIP170_LIMIT, "runtime exceeds the EIP-170 limit");
  check(String(deterministic.toolchain.solidity).startsWith("0.8.36"), "deterministic build compiler pin");
  check(deterministic.candidateInput.sourceRootAlgorithm === identity.sourceRootAlgorithm, "deterministic build source root algorithm");
  check(deterministic.candidateInput.sourceRootSha256 === identity.sourceRootSha256, "deterministic build receipt binds a different source root");
  check(fullSha(deterministic.candidateInput.gitHead), "deterministic build receipt names no commit");
  const manifest = json("evidence/release-manifest.json");
  check(manifest.trustToken.runtimeSha256 === deterministic.buildA.runtimeSha256
    && manifest.trustToken.runtimeBytes === deterministic.buildA.runtimeBytes
    && manifest.trustToken.creationSha256 === deterministic.buildA.creationSha256,
    "deterministic build receipt binds a different runtime than the release manifest");
  for (const key of ["erc3643Adapter", "profileGovernor"]) {
    check(manifest.profileRuntimes?.[key]?.runtimeSha256 === deterministic.buildA.subjects?.[key]?.runtimeSha256
      && manifest.profileRuntimes?.[key]?.creationSha256 === deterministic.buildA.subjects?.[key]?.creationSha256,
      `deterministic build receipt binds a different ${key} runtime than the release manifest`);
  }
  runtimeTemplateSha256 = deterministic.buildA.runtimeSha256;
  check(expectations.certora.runtimeSubject === "profileAdapter", "Certora runtime subject drift");
  certoraRuntimeTemplateSha256 = deterministic.buildA.subjects.erc3643Adapter.runtimeSha256;
  deterministicReceipt = deterministic;
  lanes.runtime = {
    status: "PASS",
    receipt: fileRef(runtimeReceipt.path),
    ...receiptSource(runtimeReceipt),
    runtimeTemplateSha256,
    runtimeBytes: deterministic.buildA.runtimeBytes,
    eip170MarginBytes: EIP170_LIMIT - deterministic.buildA.runtimeBytes,
  };
}

// foundry: pinned build, size, format, tests, and lint on the exact source root. The CI
// implementation job reruns these checks on every change; this lane records a committed receipt.
const foundryReceipt = laneReceipt("foundry");
const foundryDecision = foundryReceipt && bindingDecision("foundry", foundryReceipt,
  foundryReceipt.data.sourceRootSha256 === identity.sourceRootSha256, "Foundry");
const foundryOwner = "continuous: the CI implementation job runs format, build and size, tests, and lint on every change; a committed receipt for the frozen source is recorded at the Last Call freeze";
if (!foundryReceipt) {
  lanes.foundry = pending("foundry", foundryOwner);
} else if (foundryDecision === "pending") {
  lanes.foundry = anchorPending("foundry", foundryReceipt, foundryOwner);
} else {
  const foundry = foundryReceipt.data;
  check(foundry.schema === "erc-trust-foundry-results-v3" && foundry.candidate === candidate, "Foundry receipt identity");
  check(foundry.status === "PASS" && foundryChecksPass(foundry.checks), "Foundry receipt status");
  check(foundry.sourceRootSha256 === identity.sourceRootSha256, "Foundry receipt binds a different source root");
  check(runtimeTemplateSha256 !== null, "Foundry receipt without a deterministic build receipt");
  check(foundry.runtimeTemplate.sha256 === runtimeTemplateSha256, "Foundry receipt binds a different runtime");
  check(fullSha(foundry.sourceCommit), "Foundry receipt names no commit");
  lanes.foundry = { status: "PASS", receipt: fileRef(foundryReceipt.path), ...receiptSource(foundryReceipt), tests: foundry.checks.tests.passed };
}

// mutation: consumer-removal campaign on the exact source root. The anchor receipt is the
// historical campaign that the TRUST 1.2 evidence-reuse contract admits while every preserved
// input is unchanged; a successor receipt must bind the current source root exactly.
const mutationReceipt = laneReceipt("mutation");
const mutationBinds = (receipt) => {
  const receiptRoot = receipt.data.candidateInput?.sourceRootSha256;
  if (receiptRoot === identity.sourceRootSha256) return true;
  if (receipt.origin !== "anchor") return false;
  try { return mutationInputMatches(root, receiptRoot, identity.sourceRootSha256); } catch { return false; }
};
const mutationDecision = mutationReceipt && bindingDecision("mutation", mutationReceipt, mutationBinds(mutationReceipt), "mutation");
const mutationOwner = "CI mutation job on every change that touches mutation inputs; the receipt for the frozen source is recorded at the Last Call freeze";
if (!mutationReceipt) {
  lanes.mutation = pending("mutation", mutationOwner);
} else if (mutationDecision === "pending") {
  lanes.mutation = anchorPending("mutation", mutationReceipt, mutationOwner);
} else {
  const mutation = mutationReceipt.data;
  check(mutation.schema === "erc-trust-mutation-result-v2", "mutation receipt schema");
  check(mutation.candidateInput.sourceRootAlgorithm === identity.sourceRootAlgorithm, "mutation source root algorithm");
  check(mutation.total === mutation.results.length && mutation.killed === mutation.total && mutation.survived === 0,
    "mutation counts");
  validateMutationDefinitionBinding(
    mutation,
    root,
    resolve(root, "scripts/mutation-campaign-v1.json"),
    resolve(root, "evidence/mutation-definition-rebind-v1.json"),
    check,
  );
  const declared = declaredMutationIds();
  check(declared.length > 0 && JSON.stringify(mutation.results.map((result) => result.id)) === JSON.stringify(declared),
    "mutation receipt does not list exactly the declared campaign in scripts/run-mutations.ps1");
  check(fullSha(mutation.candidateInput.gitHead) && mutationBinds(mutationReceipt),
    "mutation commit does not produce the declared source root");
  for (const result of mutation.results) {
    check(result.result === "KILLED" && result.anchorOccurrences >= 1 && result.detectorDiscovered === 1
      && result.detectorExecuted === 1 && result.mutantCompiled === true, `invalid mutation receipt: ${result.id}`);
  }
  lanes.mutation = {
    status: "PASS",
    receipt: fileRef(mutationReceipt.path),
    ...receiptSource(mutationReceipt),
    total: mutation.total,
    killed: mutation.killed,
    ids: mutation.results.map((result) => result.id),
    campaignDefinitionSha256: mutation.campaignDefinitionSha256,
  };
}

// isabelleBuild: clean build and audit of the exact formal source tree. The Proofs workflow
// builds every session on every change; this lane records a committed clean-build receipt.
const isabelleReceipt = laneReceipt("isabelleBuild");
const isabelleDecision = isabelleReceipt && bindingDecision("isabelleBuild", isabelleReceipt,
  isabelleReceipt.data.formalSource?.theoryFiles === identity.formalRoot.theoryFiles
    && isabelleReceipt.data.formalSource?.rootSha256 === identity.formalRoot.rootSha256, "Isabelle");
const isabelleOwner = "continuous: the Proofs workflow builds and audits every session on every change; a committed clean-build receipt for the frozen formal root is recorded at the Last Call freeze";
if (!isabelleReceipt) {
  lanes.isabelleBuild = pending("isabelleBuild", isabelleOwner);
} else if (isabelleDecision === "pending") {
  lanes.isabelleBuild = anchorPending("isabelleBuild", isabelleReceipt, isabelleOwner);
} else {
  const isabelle = isabelleReceipt.data;
  check(isabelle.schema === "erc-trust-isabelle-results-v3" && isabelle.candidate === candidate, "Isabelle receipt identity");
  check(isabelle.status === "PASS" && isabelle.checks.cleanBuild === "PASS" && isabelle.checks.proofExport === "PASS" && isabelle.checks.bannedSourceForms === 0 && isabelle.checks.oracleDependencyCount === 0,
    "Isabelle receipt status");
  check(isabelle.formalSource.theoryFiles === identity.formalRoot.theoryFiles
    && isabelle.formalSource.rootSha256 === identity.formalRoot.rootSha256, "Isabelle receipt binds a different formal root");
  check(fullSha(isabelle.sourceCommit), "Isabelle receipt names no commit");
  lanes.isabelleBuild = { status: "PASS", receipt: fileRef(isabelleReceipt.path), ...receiptSource(isabelleReceipt) };
}

// isabelleRuntimeBinding: the generated bridge theories name the current runtime template.
// Between freezes the generated bridge stays as the historical description of the anchor
// runtime; it is regenerated for the frozen runtime at the Last Call freeze.
{
  const theories = walk("formal/isabelle/ERC_TRUST").filter((path) => path.endsWith(".thy"));
  const bound = runtimeTemplateSha256 === null
    ? []
    : theories.filter((path) => bytes(path).toString("utf8").includes(runtimeTemplateSha256));
  lanes.isabelleRuntimeBinding = bound.length > 0
    ? { status: "PASS", boundTheories: bound, runtimeTemplateSha256 }
    : pending("isabelleRuntimeBinding", `${freezeOwner}: regenerate the runtime bridge theories for the frozen runtime`);
}

// obligationLedger: the central obligation ledger of the successor endpoints is verified
// and its summary is bound to the current bridge schema, the rendered theory, and the
// runtime template of the deterministic build
{
  const summaryPath = "evidence/end-to-end-refinement/obligation-ledger-summary-v3.json";
  const bridgeSchemaPath = "evidence/end-to-end-refinement/runtime-bridge-v2/schema.json";
  const bridgeManifestPath = "evidence/end-to-end-refinement/runtime-bridge-v2/generated-manifest.json";
  if (!exists(summaryPath) || !exists(bridgeManifestPath)) {
    lanes.obligationLedger = pending("obligationLedger", "formal refinement change: obligation ledger summary and runtime bridge manifest");
  } else {
    const summary = json(summaryPath);
    const manifest = json(bridgeManifestPath);
    check(summary.schema === "erc-trust-obligation-ledger-summary-v3" && summary.candidate === candidate, "obligation ledger summary identity");
    check(summary.counts.currentMandatory === 0, "obligation ledger has current mandatory rows");
    check(summary.ledger.path === "evidence/end-to-end-refinement/obligation-ledger-v3-kernel-v3.json", "obligation ledger summary names a different ledger path");
    check(summary.replacedLedger?.path === "evidence/end-to-end-refinement/obligation-ledger-v3-post-anchor.json"
      && summary.replacedLedger.sha256 === sha256(canonicalBytes(summary.replacedLedger.path)), "obligation ledger summary binds a different replaced ledger");
    check(summary.generatedTheory.path === "formal/isabelle/ERC_TRUST/TRUST_Obligation_Ledger_Generated.thy", "obligation ledger summary names a different theory path");
    check(summary.closureRecord?.path === "evidence/end-to-end-refinement/central-closure-v3.json", "obligation ledger summary names a different closure record path");
    check(summary.bridgeSchema.sha256 === sha256(canonicalBytes(bridgeSchemaPath)), "obligation ledger summary binds a different bridge schema");
    check(summary.ledger.sha256 === sha256(canonicalBytes(summary.ledger.path)), "obligation ledger summary binds a different ledger");
    check(summary.generatedTheory.sha256 === sha256(canonicalBytes(summary.generatedTheory.path)), "rendered obligation ledger theory drift");
    check(summary.closureRecord.sha256 === sha256(canonicalBytes(summary.closureRecord.path)), "central closure record drift");
    check(manifest.schema.sha256 === sha256(canonicalBytes(bridgeSchemaPath)), "bridge manifest binds a different bridge schema");
    for (const generated of manifest.generated) check(sha256(canonicalBytes(generated.path)) === generated.sha256, `generated bridge drift: ${generated.path}`);
    const bound = runtimeTemplateSha256 !== null
      && manifest.runtimes.native === runtimeTemplateSha256
      && summary.runtimeTemplateSha256 === runtimeTemplateSha256;
    const detail = { closure: summary.closure, claim: summary.claim, rows: summary.counts };
    lanes.obligationLedger = bound
      ? { status: "PASS", summary: fileRef(summaryPath), ...detail }
      : { ...pending("obligationLedger", `${freezeOwner}: deterministic build receipt binding the bridge runtime`), ...detail };
  }
}

// kontrol and its inputs. The frozen expectations name the anchor inputs; a receipt binds the
// current tree only while those inputs and the deterministic runtime are current.
const kontrolReceipt = laneReceipt("kontrol");
const kontrolDecision = kontrolReceipt && bindingDecision("kontrol", kontrolReceipt,
  kontrolInputsFrozen && kontrolReceipt.data.inputsRootSha256 === identity.kontrolInputsSha256
    && runtimeTemplateSha256 !== null && kontrolReceipt.data.runtimeBinding?.runtimeSha256 === runtimeTemplateSha256, "Kontrol");
if (!kontrolReceipt || kontrolDecision === "pending") {
  lanes.kontrol = kontrolReceipt
    ? anchorPending("kontrol", kontrolReceipt, `${freezeOwner}: symbolic proofs on the frozen runtime`)
    : pending("kontrol", `${freezeOwner}: symbolic proofs on the frozen runtime`);
  lanes.kontrolInputs = { ...pending("kontrolInputs", "bound together with the Kontrol receipt"), inputsRootSha256: identity.kontrolInputsSha256 };
} else {
  const kontrol = kontrolReceipt.data;
  check(kontrol.candidate === candidate, "Kontrol receipt candidate");
  check(runtimeTemplateSha256 !== null, "Kontrol receipt without a deterministic runtime");
  validateKontrolReceipt(kontrol, expectations.kontrol, identity.kontrolInputsSha256, runtimeTemplateSha256);
  lanes.kontrol = { status: "PASS", receipt: fileRef(kontrolReceipt.path), ...receiptSource(kontrolReceipt), proofs: kontrol.summary.passed };
  lanes.kontrolInputs = { status: "PASS", inputsRootSha256: identity.kontrolInputsSha256 };
}

// certora and its inputs: the adapter runtime comes from the deterministic build receipt.
const certoraReceipt = laneReceipt("certora");
const certoraDecision = certoraReceipt && bindingDecision("certora", certoraReceipt,
  certoraInputsFrozen && certoraReceipt.data.inputsRootSha256 === identity.certoraInputsSha256
    && certoraRuntimeTemplateSha256 !== null && certoraReceipt.data.runtimeTemplateSha256 === certoraRuntimeTemplateSha256, "Certora");
if (!certoraReceipt || certoraDecision === "pending") {
  // While the pinned Certora inputs of the anchor commit (the ERC-3643 Partial harness and adapter
  // sources) are not in the tree, the lanes state that fact and name no runtime subject of this tree.
  const certoraInputsInTree = identity.certoraInputsSha256 !== null;
  const owner = certoraInputsInTree
    ? `${freezeOwner}: parametric rules on the frozen adapter runtime`
    : "the pinned Certora inputs of the TRUST 1.2 anchor commit are not in this tree";
  lanes.certora = certoraReceipt ? anchorPending("certora", certoraReceipt, owner) : pending("certora", owner);
  lanes.certoraInputs = {
    ...pending("certoraInputs", "bound together with the Certora receipt"),
    inputsRootSha256: identity.certoraInputsSha256,
    frozenInputsUnchanged: certoraInputsFrozen,
    ...(certoraInputsInTree ? { runtimeSubject: expectations.certora.runtimeSubject } : {}),
  };
} else {
  const certora = certoraReceipt.data;
  check(certora.candidate === candidate, "Certora receipt candidate");
  check(certoraRuntimeTemplateSha256 !== null, "Certora receipt without a deterministic adapter runtime");
  validateCertoraReceipt(certora, expectations.certora, identity.certoraInputsSha256, certoraRuntimeTemplateSha256);
  lanes.certora = { status: "PASS", receipt: fileRef(certoraReceipt.path), ...receiptSource(certoraReceipt), rules: certora.rules.success };
  lanes.certoraInputs = {
    status: "PASS",
    inputsRootSha256: identity.certoraInputsSha256,
    runtimeSubject: expectations.certora.runtimeSubject,
    runtimeTemplateSha256: certoraRuntimeTemplateSha256,
  };
}

// independentReproduction: a specification-only implementation reproduces the conformance vectors
{
  const receiptPath = receiptPaths.independentReproduction;
  if (!exists(receiptPath)) {
    lanes.independentReproduction = pending("independentReproduction", "runtime assurance change: specification-only reproduction of the conformance vectors");
  } else {
    const reproduction = json(receiptPath);
    check(reproduction.schema === "erc-trust-independent-reproduction-v3" && reproduction.kernelVersion === 3, "independent reproduction receipt identity");
    check(reproduction.verdict === "PASS" && reproduction.counts?.totals?.failed === 0 && (reproduction.failures ?? []).length === 0, "independent reproduction verdict");
    check(Array.isArray(reproduction.historicalFindingsResolved),
      "independent reproduction does not separate resolved historical findings");
    check(Array.isArray(reproduction.findings) && Array.isArray(reproduction.method?.ambiguities?.current),
      "independent reproduction current findings or ambiguities missing");
    const vectorsSha256 = `0x${sha256(bytes("vectors/conformance-v3.json"))}`;
    check(reproduction.inputs?.vectorsSha256 === vectorsSha256, "independent reproduction receipt binds different vectors");
    lanes.independentReproduction = {
      status: "PASS",
      receipt: fileRef(receiptPath),
      assertions: reproduction.counts.totals.assertions,
      findings: (reproduction.findings ?? []).length,
      historicalFindingsResolved: reproduction.historicalFindingsResolved.length,
      notEvaluable: (reproduction.notEvaluable ?? []).length,
      basis: "the receipt is the output of scripts/independent-reproduction-kernel-v3.mjs, written from the kernel version 3 definition alone; the sdk-and-package job reruns it, and the kernel version 2 program scripts/independent-reproduction-v3.mjs, against their committed vectors and requires each committed receipt to match byte for byte",
    };
  }
}

// runtimeBinding: pinned-compiler replay and semantic projections of the deployed subjects
const bindingReceipt = laneReceipt("runtimeBinding");
const bindingDecisionResult = bindingReceipt && bindingDecision("runtimeBinding", bindingReceipt,
  bindingReceipt.data.sourceRootSha256 === identity.sourceRootSha256 && runtimeTemplateSha256 !== null
    && bindingReceipt.data.runtimeTemplateSha256 === runtimeTemplateSha256, "runtime binding");
if (!bindingReceipt) {
  lanes.runtimeBinding = pending("runtimeBinding", `${freezeOwner}: two-layer runtime binding for the frozen subjects`);
} else if (bindingDecisionResult === "pending") {
  lanes.runtimeBinding = anchorPending("runtimeBinding", bindingReceipt, `${freezeOwner}: two-layer runtime binding for the frozen subjects`);
} else {
  const binding = bindingReceipt.data;
  check(binding.schema === "erc-trust-runtime-binding-v3" && binding.candidate === candidate, "runtime binding identity");
  check(binding.status === "PASS_RUNTIME_SEMANTIC_IDENTITY", "runtime binding status");
  check(runtimeTemplateSha256 !== null && binding.runtimeTemplateSha256 === runtimeTemplateSha256,
    "runtime binding receipt binds a different runtime");
  check(binding.sourceRootSha256 === identity.sourceRootSha256, "runtime binding receipt binds a different source root");
  const bindingSubjects = Object.fromEntries((binding.subjects ?? []).map((subject) => [subject.id, subject]));
  for (const [id, key] of [["native", "native"], ["profileAdapter", "erc3643Adapter"], ["profileGovernor", "profileGovernor"]]) {
    check(bindingSubjects[id]?.runtimeTemplate?.sha256 === deterministicReceipt?.buildA.subjects?.[key]?.runtimeSha256, `runtime binding subject ${id} differs from the deterministic build`);
    for (const name of ["abi", "storageLayout", "creationBytecode", "runtimeTemplate", "methodIdentifiers", "immutableReferences"]) {
      check(bindingSubjects[id]?.semanticChecks?.[name] === true, `runtime binding semantic check ${name} not passed for ${id}`);
    }
  }
  lanes.runtimeBinding = {
    status: "PASS",
    receipt: fileRef(bindingReceipt.path),
    ...receiptSource(bindingReceipt),
    subjects: Object.keys(bindingSubjects),
    basis: "this index checks the receipt against the deterministic build; layer 2 (pinned-compiler replay and the six semantic projections) is re-executed by scripts/generate-runtime-binding-v3.mjs --check and scripts/verify-runtime-binding-v3.mjs --replay, on the anchor commit by the anchor replay and on the frozen source by the candidate release workflow",
  };
}

// ---------------------------------------------------------------------------
// Aggregate
// ---------------------------------------------------------------------------

lanes.trust12Anchor = {
  status: "PASS",
  ...trust12Anchor,
  scope: "TRUST 1.2 completion evidence is limited to the anchor commit. This tree keeps the TRUST 1.2 records and the anchor receipts byte for byte; the TRUST 1.2 gate runs on the anchor commit with the anchor's own scripts (scripts/replay-trust12-anchor.sh), not on this tree.",
};
const requiredLanes = ["trust12Anchor", "runtime", "foundry", "mutation", "isabelleBuild", "isabelleRuntimeBinding", "obligationLedger", "kontrol", "kontrolInputs", "certora", "certoraInputs", "independentReproduction", "runtimeBinding"];
for (const name of requiredLanes) check(lanes[name] !== undefined, `lane ${name} was not evaluated`);
check(Object.keys(lanes).every((name) => requiredLanes.includes(name)), "an unlisted lane was evaluated");
const pendingLanes = Object.entries(lanes).filter(([, lane]) => lane.status === "PENDING").map(([name]) => name);
if (mode.mode === "release") check(pendingLanes.length === 0, `release mode with pending lanes: ${pendingLanes.join(", ")}`);
check(exists(historicalIndexPath), "historical candidate 2 index missing");

const index = {
  schemaVersion: 3,
  kind: "ERC_TRUST_CURRENT_PROFILE_RELEASE_INDEX_V3",
  status: mode.mode === "release" ? "PASS_CURRENT_PROFILE_RELEASE_CANDIDATE" : "CONSISTENT_SUCCESSOR_DEVELOPMENT",
  candidate,
  mode: mode.mode,
  identity,
  lanes,
  pendingLanes,
  trust12Anchor,
  historicalBaseline: fileRef(historicalIndexPath),
  replay: { release: "node scripts/verify-current-profile-release-v3.mjs", trust12Anchor: "bash scripts/replay-trust12-anchor.sh" },
  nonclaims: [
    "A PASS lane is a receipt bound to the exact current identity of its inputs; it is not an audit, a compiler-correctness result, or a deployment claim.",
    "A lane marked inheritedFromAnchor passes only because its inputs are byte-identical to the inputs of the TRUST 1.2 anchor commit; it makes no claim about source that differs from the anchor.",
    "A PENDING lane has no receipt for the current identity; bytecode-level evidence is recorded once, for the frozen source, at the Last Call freeze. Historical candidate 2 receipts under evidence/candidate-2 never satisfy a lane.",
    "Only release mode with zero pending lanes describes a release candidate; successor-development mode describes a successor tree under active evidence closure, including when that tree is on public main.",
    "No compiler correctness, audit, deployment identity, production readiness, or external legal truth is claimed.",
  ],
};

const rendered = text(index);
if (writeMode) {
  writeFileSync(resolve(root, indexPath), rendered, "utf8");
} else {
  check(exists(indexPath), `successor index missing: ${indexPath}`);
  check(readFileSync(resolve(root, indexPath), "utf8").replace(/\r\n?/g, "\n") === rendered,
    `successor index drift: ${indexPath} (rerun with --write after adding or changing a receipt)`);
}

console.log(JSON.stringify({
  status: index.status,
  candidate,
  mode: mode.mode,
  lanes: Object.fromEntries(Object.entries(lanes).map(([name, lane]) => [name, lane.status])),
  pendingLanes,
  runtimeBytes: lanes.runtime.runtimeBytes ?? null,
  eip170MarginBytes: lanes.runtime.eip170MarginBytes ?? null,
  sourceRootSha256: identity.sourceRootSha256,
  formalRootSha256: identity.formalRoot.rootSha256,
}, null, 2));
