#!/usr/bin/env node

// ERC-TRUST v4 wire and fixture reproduction from the normative schema.
// Ethers supplies Keccak-256 and ABI encoding. No ERC-TRUST code is loaded.
import { createHash } from "node:crypto";
import { readFileSync, writeFileSync } from "node:fs";
import { createRequire } from "node:module";
import { resolve } from "node:path";
import { isDeepStrictEqual, parseArgs } from "node:util";

const { values: paths } = parseArgs({
  options: {
    vectors: { type: "string" },
    ethers: { type: "string" },
    schema: { type: "string" },
    abi: { type: "string" },
    out: { type: "string" },
  },
});
for (const name of ["vectors", "ethers", "schema", "abi", "out"]) {
  if (!paths[name]) throw new Error(`Missing --${name}`);
}

const require = createRequire(import.meta.url);
const { AbiCoder, keccak256, toUtf8Bytes } = require(resolve(paths.ethers));
// The installed package states its version in package.json. The string its CommonJS build exports can lag behind.
const { version: ethersVersion } = require(resolve(paths.ethers, "package.json"));
const coder = AbiCoder.defaultAbiCoder();
const zeroBytes32 = "0x" + "00".repeat(32);
const zeroAddress = "0x" + "00".repeat(20);
const maxUint256 = (1n << 256n) - 1n;

function readJson(path) {
  const bytes = readFileSync(path);
  return { data: JSON.parse(bytes), sha256: "0x" + createHash("sha256").update(bytes).digest("hex") };
}
const vectorInput = readJson(paths.vectors);
const schemaInput = readJson(paths.schema);
const abiInput = readJson(paths.abi);
const vectors = vectorInput.data;
const spec = schemaInput.data;
const publishedAbi = abiInput.data;
const fixture = vectors.fixture;
const failures = [];
const counts = {};

function check(group, name, actual, expected, ok = isDeepStrictEqual(actual, expected)) {
  const count = counts[group] ??= { assertions: 0, failed: 0 };
  count.assertions++;
  if (!ok) {
    count.failed++;
    failures.push({ group, name, expected, actual });
  }
}

function checkFields(group, name, actual, expected) {
  for (const [field, value] of Object.entries(actual)) {
    check(group, `${name}.${field}`, value, expected[field]);
  }
}

function hash(types, values) {
  return keccak256(coder.encode(types, values));
}
function hashString(text) {
  return keccak256(toUtf8Bytes(text));
}
function types(fields) {
  return fields.map(field => field.type);
}
function values(fields, record) {
  return fields.map(field => record[field.name]);
}
function selector(signature) {
  return hashString(signature).slice(0, 10);
}
function interfaceId(selectors) {
  const bits = Object.values(selectors).reduce((id, item) => id ^ BigInt(item), 0n);
  return "0x" + bits.toString(16).padStart(8, "0");
}
function bytes(hex) {
  return (hex.length - 2) / 2;
}

const domain = hashString(spec.domain.string);
const tags = Object.fromEntries(Object.entries(spec.tags).map(([name, tag]) => [name, hashString(tag.string)]));
const profileIds = Object.fromEntries(Object.entries(spec.profiles).map(
  ([name, profile]) => [name, hashString(profile.profileId.string)],
));
const actionKind = spec.enums.ActionKind.values;
const reversalKind = spec.enums.ReversalKind.values;
const holdingKind = spec.enums.HoldingKind.values;
const receiptKind = spec.enums.ReceiptKind.values;
const bindingKind = spec.enums.BindingKind.values;
const reasonCodes = Object.fromEntries(Object.entries(spec.reasonClasses.classes["1"].codes).map(
  ([code, name]) => [name, Number(code)],
));

check("constants", "schema version", spec.kernelVersion, 4);
check("constants", "vectors version", vectors.kernelVersion, spec.kernelVersion);
check("constants", "ABI version", publishedAbi.kernelVersion, spec.kernelVersion);
check("constants", "schema domain hash", domain, spec.domain.keccak256);
check("constants", "vectors domain hash", domain, vectors.constants.domain);
check("constants", "ABI domain hash", domain, publishedAbi.domain.keccak256);
check("constants", "vectors root tag", tags.DEPENDENCY_ROOT, vectors.constants.dependencyRootTag);
for (const [name, result] of Object.entries(tags)) {
  check("constants", `schema tag ${name}`, result, spec.tags[name].keccak256);
  check("constants", `vectors tag ${name}`, result, vectors.constants.tags[name]);
}
for (const [name, result] of Object.entries(profileIds)) {
  check("constants", `schema profile ${name}`, result, spec.profiles[name].profileId.keccak256);
  check("constants", `vectors profile ${name}`, result, vectors.constants.profileIds[name]);
}

function specParam(param) {
  if (param.struct) {
    return { name: param.name, type: "tuple", components: spec.structs[param.struct].fields.map(specParam) };
  }
  const wire = { name: param.name, type: param.type };
  if ("indexed" in param) wire.indexed = param.indexed;
  return wire;
}

function abiParam(param) {
  const wire = { name: param.name, type: param.type };
  if (param.components) wire.components = param.components.map(abiParam);
  if ("indexed" in param) wire.indexed = param.indexed;
  return wire;
}

function signatureType(param) {
  return param.type === "tuple" ? `(${param.components.map(signatureType).join(",")})` : param.type;
}
function signature(entry) {
  return `${entry.name}(${entry.inputs.map(signatureType).join(",")})`;
}

function wireEntries(iface) {
  return [
    ...iface.functions.map(fn => ({
      type: "function", name: fn.name, inputs: fn.inputs.map(specParam),
      outputs: fn.outputs.map(specParam), stateMutability: fn.mutability,
    })),
    ...(iface.events ?? []).map(event => ({
      type: "event", name: event.name, inputs: event.inputs.map(specParam), anonymous: false,
    })),
    ...(iface.errors ?? []).map(error => ({
      type: "error", name: error.name, inputs: error.inputs.map(specParam),
    })),
  ];
}

function compareAbi(name, iface, generated, vectorSelectors, vectorId) {
  const entries = wireEntries(iface);
  const actualEntries = generated.abi.map(entry => {
    const wire = { type: entry.type, name: entry.name, inputs: entry.inputs.map(abiParam) };
    if (entry.type === "function") {
      wire.outputs = entry.outputs.map(abiParam);
      wire.stateMutability = entry.stateMutability;
    }
    if (entry.type === "event") wire.anonymous = entry.anonymous;
    return wire;
  });
  const byKey = list => Object.fromEntries(list.map(entry => [`${entry.type} ${entry.name}`, entry]));
  check("abi", `${name} ABI entries`, byKey(actualEntries), byKey(entries));
  check("abi", `${name} ABI entry count`, actualEntries.length, entries.length);
  const functions = entries.filter(entry => entry.type === "function");
  const selectors = Object.fromEntries(functions.map(entry => [signature(entry), selector(signature(entry))]));
  const id = interfaceId(selectors);
  check("abi", `${name} ABI selectors`, selectors, generated.selectors);
  check("abi", `${name} vectors selectors`, selectors, vectorSelectors);
  check("abi", `${name} schema interface ID`, id, iface.erc165?.interfaceId ?? iface.interfaceId);
  check("abi", `${name} ABI interface ID`, id, generated.interfaceId);
  check("abi", `${name} vectors interface ID`, id, vectorId);
  if (generated.topics) {
    const events = entries.filter(entry => entry.type === "event");
    const topics = Object.fromEntries(events.map(entry => [signature(entry), hashString(signature(entry))]));
    check("abi", `${name} event topics`, topics, generated.topics);
  }
  return Object.fromEntries(functions.map(entry => [entry.name, selectors[signature(entry)]]));
}

const kernelSelectors = compareAbi(
  spec.interface.name, spec.interface, publishedAbi,
  vectors.constants.selectors, vectors.constants.kernelInterfaceId,
);
const extensionSelectors = Object.fromEntries(Object.entries(spec.profileInterfaces).map(([name, iface]) => {
  const fromAbi = publishedAbi.profileInterfaces[name];
  check("abi", `${name} top-level ABI interface ID`, interfaceId(fromAbi.selectors), publishedAbi.profileInterfaceIds[name]);
  return [name, compareAbi(name, iface, fromAbi, vectors.constants.profileSelectors[name], vectors.constants.profileInterfaceIds[name])];
}));

const requestTypes = {
  action: { struct: "ActionRequest", id: "actionId", digest: "commandHash", enum: actionKind, execute: kernelSelectors.executeRegulatoryAction },
  reversal: { struct: "ReversalRequest", id: "reversalId", digest: "reversalHash", enum: reversalKind, execute: kernelSelectors.executeRegulatoryReversal },
  operation: { struct: "HoldingRequest", id: "operationId", digest: "holdingHash", enum: holdingKind, execute: extensionSelectors.IERCTrustHolding.executeHoldingOperation },
};
for (const [kind, layout] of Object.entries(requestTypes)) {
  const length = 4 + 32 * spec.structs[layout.struct].fields.length;
  const key = kind === "operation" ? "holding" : kind;
  check("abi", `${layout.struct} ABI calldata length`, length, publishedAbi.calldataLengths[layout.struct]);
  check("abi", `${layout.struct} vectors calldata length`, length, vectors.constants[`${key}CalldataLength`]);
}

function bindingHash(kind, binding) {
  return hash(
    ["bytes32", "uint8", "address", "bytes32", "bytes32", "bytes32", "bool", "uint64"],
    [
      domain, kind, binding.dependency, binding.runtimeCodeId, binding.configurationDigest,
      binding.schema, binding.judgesHolders, binding.epoch,
    ],
  );
}

const bindingOrder = Object.entries(bindingKind).sort(([, a], [, b]) => a - b);
const bindings = Object.fromEntries(bindingOrder.map(([name, kind]) => {
  const key = name.toLowerCase();
  const dependency = fixture.dependencies[key];
  if (name !== "IDENTITY") check("fixture", `${key} holder judgment`, dependency.judgesHolders, false);
  return [key, bindingHash(kind, dependency)];
}));
checkFields("fixture", "binding hashes", bindings, fixture.bindingHashes);

function dependencyRoot(bindingHashes) {
  const ordered = bindingOrder.map(([name]) => bindingHashes[name.toLowerCase()]);
  return hash(["bytes32", "bytes32", ...ordered.map(() => "bytes32")], [domain, tags.DEPENDENCY_ROOT, ...ordered]);
}
const root = dependencyRoot(bindings);
check("fixture", "dependency root", root, fixture.dependencyRoot);
check("fixture", "initial dependency epoch", BigInt(fixture.dependencyEpoch), 1n);

function nonceKey(request, holding = false) {
  const prefix = holding ? [domain, tags.HOLDING_NONCE] : [domain];
  return hash(
    [...prefix.map(() => "bytes32"), "bytes32", "uint64", "uint256"],
    [...prefix, request.authorityRef, request.authorityEpoch, request.nonce],
  );
}

function requestPreimage(kind, request, tagged = kind === "operation") {
  const fields = spec.structs[requestTypes[kind].struct].fields;
  const prefix = tagged ? [domain, tags.HOLDING_OPERATION] : [domain];
  return coder.encode(
    [...prefix.map(() => "bytes32"), "address", "uint256", ...types(fields)],
    [...prefix, fixture.endpoint, fixture.chainId, ...values(fields, request)],
  );
}
function deriveId(kind, request) {
  const idField = requestTypes[kind].id;
  return keccak256(requestPreimage(kind, { ...request, [idField]: zeroBytes32 }));
}

function reproduceRequest(group, kind, vector, fixtureFields = {}) {
  const layout = requestTypes[kind];
  const fields = spec.structs[layout.struct].fields;
  const independent = {
    domain, dependencyRoot: root, dependencyEpoch: "1", [kind]: layout.enum[vector[kind]], ...fixtureFields,
  };
  checkFields(group, `${vector.id} request`, independent, vector.request);
  const request = { ...vector.request, ...independent };
  const id = deriveId(kind, request);
  check(group, `${vector.id} embedded identifier`, id, vector.request[layout.id]);
  check(group, `${vector.id} identifier`, id, vector[layout.id]);
  request[layout.id] = id;
  check(group, `${vector.id} digest`, keccak256(requestPreimage(kind, request)), vector[layout.digest]);
  const calldata = layout.execute + coder.encode(types(fields), values(fields, request)).slice(2);
  check(group, `${vector.id} calldata`, calldata, vector.calldata);
  check(group, `${vector.id} calldata length`, bytes(calldata), 4 + 32 * fields.length);
  return request;
}

const observationFields = ["assessmentEvidence", "preState", "postState"];
const commandReceiptFields = spec.structs.Receipt.fields.filter(field => field.name !== "receiptHash");
const holdingReceiptFields = spec.structs.HoldingReceipt.fields;
const holdingHashFields = holdingReceiptFields.slice(0, 10);
const holdingStateFields = holdingReceiptFields.slice(10, -1);

function commandReceiptHash(receipt) {
  return hash(["bytes32", ...types(commandReceiptFields)], [domain, ...values(commandReceiptFields, receipt)]);
}
function recordCommandReceipt(group, vector, sourced) {
  checkFields(group, `${vector.id} receipt`, sourced, vector.receiptInput);
  // These three profile observation commitments are fixture inputs to the hash.
  // Their generating observations are outside the vector fixture.
  const receipt = { ...sourced };
  for (const field of observationFields) receipt[field] = vector.receiptInput[field];
  check(group, `${vector.id} receipt hash`, commandReceiptHash(receipt), vector.receiptHash);
  return receipt;
}

const actionRequests = new Map();
for (const vector of vectors.actions) {
  const request = reproduceRequest("actions", "action", vector);
  actionRequests.set(vector.id, request);
}
for (const vector of vectors.actions) {
  const request = actionRequests.get(vector.id);
  if (vector.path === "custody disposition") {
    const seize = [...actionRequests.values()].find(
      candidate => candidate.action === actionKind.SEIZE && candidate.caseId === request.caseId,
    );
    check("actions", `${vector.id} custody input`, [request.subject, request.source, request.amount],
      seize && [seize.subject, seize.custodian, seize.amount]);
  } else {
    check("actions", `${vector.id} direct source`, request.source, request.subject);
  }
  let externalCommitment = zeroBytes32;
  if (request.action === actionKind.LIQUIDATE) {
    externalCommitment = hash(["bytes32", "bytes32"], [request.settlementCommitment, request.proceedsCommitment]);
  }
  if (request.action === actionKind.RECOVER) externalCommitment = request.entitlementCommitment;
  recordCommandReceipt("actions", vector, {
    receiptKind: receiptKind.ACTION,
    commandId: request.actionId,
    commandKind: request.action,
    parentCommandId: zeroBytes32,
    subject: request.subject,
    source: request.source,
    destination: request.action === actionKind.SEIZE ? request.custodian : request.destination,
    amount: request.amount,
    caseId: request.caseId,
    authorityRef: request.authorityRef,
    dependencyRoot: root,
    provenanceCommitment: request.provenanceCommitment,
    externalCommitment,
  });
}

const reversalRequests = new Map();
const reversalReceipts = new Map();
const reversalParentKind = { UNFREEZE: actionKind.FREEZE, RELEASE: actionKind.SEIZE, UNRESTRICT: actionKind.RESTRICT };
for (const vector of vectors.reversals) {
  const parent = actionRequests.get(vector.reverses);
  check("reversals", `${vector.id} parent kind`, parent.action, reversalParentKind[vector.reversal]);
  const request = reproduceRequest("reversals", "reversal", vector, { actionId: parent.actionId });
  reversalRequests.set(vector.id, request);
  const release = request.reversal === reversalKind.RELEASE;
  let destination = parent.subject;
  if (release && request.destination !== zeroAddress) destination = request.destination;
  const source = release ? parent.custodian : parent.subject;
  reversalReceipts.set(vector.id, recordCommandReceipt("reversals", vector, {
    receiptKind: receiptKind.REVERSAL,
    commandId: request.reversalId,
    commandKind: request.reversal,
    parentCommandId: parent.actionId,
    subject: parent.subject,
    source,
    destination,
    amount: parent.amount,
    caseId: parent.caseId,
    authorityRef: request.authorityRef,
    dependencyRoot: root,
    provenanceCommitment: request.provenanceCommitment,
    externalCommitment: zeroBytes32,
  }));
}

function reproduceHoldingState(request) {
  const balances = fixture.holdingState.balances;
  const before = BigInt(balances[request.account]);
  const counterpartyBefore = request.counterparty === zeroAddress ? 0n : BigInt(balances[request.counterparty]);
  const supply = BigInt(fixture.holdingState.totalSupply);
  const requested = BigInt(request.amount);
  let amount, after, counterpartyAfter, supplyAfter;
  switch (request.operation) {
    case holdingKind.ISSUE:
      [amount, after, counterpartyAfter, supplyAfter] = [requested, before + requested, 0n, supply + requested];
      break;
    case holdingKind.REDEEM:
      [amount, after, counterpartyAfter, supplyAfter] = [requested, before - requested, 0n, supply - requested];
      break;
    case holdingKind.REKEY:
      [amount, after, counterpartyAfter, supplyAfter] = [before, 0n, counterpartyBefore + before, supply];
      break;
    default:
      throw new Error(`Unrecognized holding operation ${request.operation}`);
  }
  return {
    amount: amount.toString(),
    accountBalanceBefore: before.toString(),
    accountBalanceAfter: after.toString(),
    counterpartyBalanceBefore: counterpartyBefore.toString(),
    counterpartyBalanceAfter: counterpartyAfter.toString(),
    totalSupplyBefore: supply.toString(),
    totalSupplyAfter: supplyAfter.toString(),
  };
}
const holdingRequests = new Map();
for (const vector of vectors.holdings) {
  const request = reproduceRequest("holdings", "operation", vector, {
    authorityRef: fixture.issuerAuthority.authorityRef, authorityEpoch: fixture.issuerAuthority.epoch,
  });
  holdingRequests.set(vector.id, request);
  const state = reproduceHoldingState(request);
  const stateCommitment = hash(["bytes32", ...types(holdingStateFields)], [domain, ...values(holdingStateFields, state)]);
  check("holdings", `${vector.id} state commitment`, stateCommitment, vector.stateCommitment);
  const receipt = {
    operationId: request.operationId, operation: request.operation, account: request.account,
    counterparty: request.counterparty, amount: state.amount, referenceCommitment: request.referenceCommitment,
    authorityRef: request.authorityRef, dependencyRoot: root,
    assessmentEvidence: request.operation === holdingKind.REDEEM ? zeroBytes32 : vector.receipt.assessmentEvidence,
    stateCommitment,
  };
  const receiptHash = hash(
    ["bytes32", "bytes32", ...types(holdingHashFields)], [domain, tags.HOLDING_RECEIPT, ...values(holdingHashFields, receipt)],
  );
  if (request.operation !== holdingKind.REDEEM) {
    // Evidence for ISSUE/REKEY was consumed above as an opaque fixture input.
    const { assessmentEvidence, ...independentlySourced } = receipt;
    checkFields("holdings", `${vector.id} receipt`, independentlySourced, vector.receipt);
  } else {
    checkFields("holdings", `${vector.id} receipt`, receipt, vector.receipt);
  }
  const { amount, ...balanceFields } = state;
  checkFields("holdings", `${vector.id} receipt`, balanceFields, vector.receipt);
  check("holdings", `${vector.id} in-receipt hash`, receiptHash, vector.receipt.receiptHash);
  check("holdings", `${vector.id} receipt hash`, receiptHash, vector.receiptHash);
}

function checkNonceExample(label, request, example, holding = false) {
  const inputs = { authorityRef: request.authorityRef, authorityEpoch: request.authorityEpoch, nonce: request.nonce };
  checkFields("fixture", label, inputs, example);
  const key = nonceKey(inputs, holding);
  check("fixture", `${label} key`, key, example[holding ? "holdingNonceKey" : "nonceKey"]);
}
checkNonceExample("command nonce example", actionRequests.get("ACTION-FREEZE"), fixture.nonceKeyExample);
checkNonceExample("holding nonce example", holdingRequests.get("HOLDING-REKEY"), fixture.holdingNonceKeyExample, true);


const negatives = Object.fromEntries(vectors.negative.map(vector => [vector.id, vector]));
const fieldBinding = negatives["NEG-FIELD-BINDING"];
function checkFieldMutations(kind, base, mutations, derivedField) {
  const layout = requestTypes[kind];
  const fields = spec.structs[layout.struct].fields;
  const listed = mutations.map(mutation => mutation.field).sort();
  const bound = fields.map(field => field.name).filter(name => name !== layout.id).sort();
  check("mutations", `${kind} mutation coverage`, listed, bound);
  for (const { field, originalValue, mutatedValue, [derivedField]: expected } of mutations) {
    const name = `${kind}.${field}`;
    const fieldLayout = fields.find(member => member.name === field);
    const originalWord = coder.encode([fieldLayout.type], [originalValue]);
    const mutatedWord = coder.encode([fieldLayout.type], [mutatedValue]);
    check("mutations", `${name} original word`, coder.encode([fieldLayout.type], [base[field]]), originalWord);
    check("mutations", `${name} changed word`, mutatedWord, originalWord, mutatedWord !== originalWord);
    if (fieldLayout.enum) {
      const validValues = Object.values(spec.enums[fieldLayout.enum].values);
      check("mutations", `${name} canonical enum`, Number(mutatedValue), validValues, validValues.includes(Number(mutatedValue)));
    }
    const mutated = { ...base, [field]: mutatedValue };
    const id = deriveId(kind, mutated);
    check("mutations", `${name} derived ID`, id, expected);
    check("mutations", `${name} changed ID`, id, base[layout.id], id !== base[layout.id]);
  }
}
checkFieldMutations("action", actionRequests.get(fieldBinding.base), fieldBinding.mutatedDerivedActionIds, "derivedActionId");
checkFieldMutations("reversal", reversalRequests.get(fieldBinding.reversalBase), fieldBinding.mutatedDerivedReversalIds, "derivedReversalId");
checkFieldMutations("operation", holdingRequests.get(fieldBinding.holdingBase), fieldBinding.mutatedDerivedOperationIds, "derivedOperationId");

const receiptKindExample = negatives["NEG-RECEIPT-KIND"].example;
const reversalReceipt = reversalReceipts.get("REVERSAL-UNFREEZE");
const reversed = commandReceiptHash(reversalReceipt);
const flipped = commandReceiptHash({ ...reversalReceipt, receiptKind: receiptKind.ACTION });
check("mutations", "reversal receipt example", reversed, receiptKindExample.reversalReceiptHash);
check("mutations", "receipt example with ACTION discriminator", flipped, receiptKindExample.sameFieldsWithActionKind);
check("mutations", "changed discriminator changes receipt hash", flipped, reversed, flipped !== reversed);

const replayExample = negatives["NEG-HOLDING-REPLAY"].example;
checkNonceExample("holding replay example", holdingRequests.get("HOLDING-REKEY"), replayExample, true);
const holdingReplayKey = nonceKey(replayExample, true);
const ordinaryReplayKey = nonceKey(replayExample);
check("mutations", "same issuer tuple uses distinct nonce namespace", holdingReplayKey, ordinaryReplayKey, holdingReplayKey !== ordinaryReplayKey);

const bumpedPolicy = { ...fixture.dependencies.policy, epoch: BigInt(fixture.dependencies.policy.epoch) + 1n };
const reboundRoot = dependencyRoot({ ...bindings, policy: bindingHash(bindingKind.POLICY, bumpedPolicy) });
check("mutations", "synthetic policy rebind changes root", reboundRoot, root, reboundRoot !== root);

function abiWords(encoding) {
  return encoding.slice(2).match(/.{64}/g).map(word => "0x" + word);
}
const separation = vectors.holdingIdentifierSeparation;
const zeroedHolding = { ...holdingRequests.get(separation.base), operationId: zeroBytes32 };
const { reversal, destination, provenanceCommitment } = separation.reversalRequest;
const zeroedReversal = {
  domain, reversalId: zeroBytes32,
  actionId: coder.encode(["uint8"], [zeroedHolding.operation]),
  reversal, destination,
  dependencyRoot: root, dependencyEpoch: zeroedHolding.dependencyEpoch,
  provenanceCommitment, authorityRef: zeroedHolding.authorityRef, authorityEpoch: zeroedHolding.authorityEpoch,
  nonce: zeroedHolding.nonce, validAfter: zeroedHolding.validAfter, validBefore: zeroedHolding.validBefore,
};
const holdingPreimage = abiWords(requestPreimage("operation", zeroedHolding));
const reversalPreimage = abiWords(requestPreimage("reversal", zeroedReversal));
const holdingRequestWords = abiWords(coder.encode(types(spec.structs.HoldingRequest.fields), values(spec.structs.HoldingRequest.fields, zeroedHolding)));
const reversalRequestWords = abiWords(coder.encode(types(spec.structs.ReversalRequest.fields), values(spec.structs.ReversalRequest.fields, zeroedReversal)));
let sharedLeadingWords = 0;
while (sharedLeadingWords < Math.min(holdingRequestWords.length, reversalRequestWords.length)
  && holdingRequestWords[sharedLeadingWords] === reversalRequestWords[sharedLeadingWords]) {
  sharedLeadingWords++;
}
const separatedOperationId = deriveId("operation", zeroedHolding);
const separatedReversalId = deriveId("reversal", zeroedReversal);
const untaggedOperationId = keccak256(requestPreimage("operation", zeroedHolding, false));
check("mutations", "ID separation holding request", zeroedHolding, separation.holdingRequest);
check("mutations", "ID separation reversal request", zeroedReversal, separation.reversalRequest);
checkFields("mutations", "ID separation", {
  operationId: separatedOperationId,
  reversalId: separatedReversalId,
  sharedLeadingWords,
  holdingPreimageSecondWord: holdingPreimage[1],
  reversalPreimageSecondWord: reversalPreimage[1],
  untaggedOperationDerivation: untaggedOperationId,
}, separation);
check("mutations", "ID separation holding preimage words", holdingPreimage.length, 18);
check("mutations", "ID separation reversal preimage words", reversalPreimage.length, 16);
check("mutations", "ID separation distinct second words", holdingPreimage[1], reversalPreimage[1], holdingPreimage[1] !== reversalPreimage[1]);
check("mutations", "ID separation distinct IDs", separatedOperationId, separatedReversalId, separatedOperationId !== separatedReversalId);
check("mutations", "ID separation tag changes operation ID", separatedOperationId, untaggedOperationId, separatedOperationId !== untaggedOperationId);

function min(a, b) {
  return a <= b ? a : b;
}
function nativeReported(target, backing) {
  return min(target + backing, maxUint256);
}
function transferable(balance, target, backing) {
  const available = balance - target - backing;
  return available > 0n ? available : 0n;
}

const overlayCalculations = {
  "FREEZE-INDEPENDENT-RELEASE": sample => {
    const start = BigInt(sample.startBalance);
    const first = BigInt(sample.firstTarget);
    const second = BigInt(sample.secondTarget);
    const seized = BigInt(sample.seized);
    const aggregateBeforeRelease = first + second;
    const aggregateAfterFirstUnfreeze = aggregateBeforeRelease - first;
    const remaining = start - seized;
    return {
      aggregateBeforeRelease, aggregateAfterFirstUnfreeze, nativeRemainingBalance: remaining,
      erc3643MirroredAfterUnfreeze: min(aggregateAfterFirstUnfreeze, remaining),
      erc3643MirroredAfterCustodyRelease: min(aggregateAfterFirstUnfreeze, remaining + seized),
    };
  },
  "FREEZE-AMENDMENT-LOCAL": sample => {
    const first = BigInt(sample.firstTarget);
    const second = BigInt(sample.secondTarget);
    const amendment = BigInt(sample.firstTargetAfterAmendment);
    const increase = amendment - first;
    const totalAfterAmendment = first + second + increase;
    return { totalAfterAmendment, totalAfterUndoAmendment: totalAfterAmendment - increase };
  },
  "RESTRICT-INDEPENDENT-RELEASE": () => {
    const open = new Set(["first", "second"]);
    const openAfterTwo = BigInt(open.size);
    open.delete("first");
    const openAfterFirstUnrestrict = BigInt(open.size);
    const restrictedAfterFirstUnrestrict = open.size > 0;
    open.delete("second");
    return { openAfterTwo, openAfterFirstUnrestrict, restrictedAfterFirstUnrestrict,
      openAfterBoth: BigInt(open.size), restrictedAfterBoth: open.size > 0 };
  },
  "CUSTODY-FROZEN-PROJECTION": sample => {
    const owned = BigInt(sample.custodianOwnBalance);
    const target = BigInt(sample.custodianFrozenTarget);
    const backing = BigInt(sample.backingAdded);
    return {
      reportedAfterSeize: nativeReported(target, backing),
      reportedAfterRelease: nativeReported(target, 0n),
      transferableAfterSeize: transferable(owned + backing, target, backing),
    };
  },
  "CUSTODY-FROZEN-PROJECTION-MAX": sample => {
    const target = BigInt(sample.frozenTarget);
    const backing = BigInt(sample.backingAdded);
    return {
      nativeReported: nativeReported(target, backing),
      // Any valid balance is at most maxUint256. That bound suffices here.
      transferable: transferable(maxUint256, target, backing),
      newCaseOverflowReason: target + 1n > maxUint256 ? reasonCodes.FREEZE_TOTAL_OUT_OF_RANGE : null,
    };
  },
  "OVERLAY-CASE-AUTHORITY": () => {
    // CT-2, CT-4 and CT-8 compare authority references. Each caller is
    // assumed registered as the current account for the submitted reference.
    const owningReference = "A";
    function authorityGuard(submittedReference) {
      return submittedReference === owningReference ? null : reasonCodes.CASE_AUTHORITY;
    }
    return {
      otherRegisteredAuthorityReason: authorityGuard("B"),
      changeAccountAtSameReferenceAllowed: authorityGuard("A") === null,
    };
  },
};

const overlayResults = {};
const schemaOverlays = Object.fromEntries(spec.vectors.overlayCases.map(sample => [sample.id, sample]));
const overlayIds = Object.keys(overlayCalculations).sort();
check("overlays", "schema scenarios covered", Object.keys(schemaOverlays).sort(), overlayIds);
check("overlays", "vector scenarios covered", vectors.overlayCases.map(sample => sample.id).sort(), overlayIds);
for (const sample of vectors.overlayCases) {
  const calculated = overlayCalculations[sample.id](sample);
  const results = Object.fromEntries(Object.entries(calculated).map(
    ([name, value]) => [name, typeof value === "bigint" ? value.toString() : value],
  ));
  const inputFields = Object.fromEntries(Object.entries(sample).filter(
    ([name]) => name !== "id" && !Object.hasOwn(results, name),
  ));
  checkFields("overlays", `${sample.id} inputs in schema`, inputFields, schemaOverlays[sample.id]);
  checkFields("overlays", `${sample.id} outcome in schema`, results, schemaOverlays[sample.id]);
  checkFields("overlays", `${sample.id} outcome in vectors`, results, sample);
  overlayResults[sample.id] = results;
}

const specificationNotes = [];
if (spec.shapeRules.RESTRICT.state.includes("head owned by another case is rejected")) {
  specificationNotes.push({
    location: "spec/erc-trust-kernel-v4.json#shapeRules.RESTRICT.state",
    conflictsWith: ["caseTransitions.rules CT-5, CT-7, CT-8", "vectors.overlayCases RESTRICT-INDEPENDENT-RELEASE"],
    observation: "The state rule rejects another case's live head. CT-5 opens a fresh case, CT-7 compares the subject to the subject of the requested existing case, and CT-8 permits another restriction to remain open.",
  });
}
if (negatives["NEG-CASE-CONFLICT"].mutation.includes("subject's live head belongs to a different open case")) {
  specificationNotes.push({
    location: "vectors/conformance-v4.json#negative.NEG-CASE-CONFLICT.mutation",
    conflictsWith: ["caseTransitions.rules CT-1, CT-5", "FREEZE-INDEPENDENT-RELEASE", "RESTRICT-INDEPENDENT-RELEASE"],
    observation: "A live head under another case for the same subject does not by itself cause reason 10 under these case transitions. The disposition example in this negative has its own case-conflict rule, CT-14.",
  });
}

const totals = Object.values(counts).reduce(
  (total, count) => ({ assertions: total.assertions + count.assertions, failed: total.failed + count.failed }),
  { assertions: 0, failed: 0 },
);
const result = {
  schema: "erc-trust-independent-reproduction-v4",
  kernelVersion: 4,
  inputs: {
    vectorsSha256: vectorInput.sha256, schemaSha256: schemaInput.sha256, abiSha256: abiInput.sha256, ethersVersion,
  },
  verdict: totals.failed === 0 ? "PASS" : "FAIL",
  verdictScope: "Computed byte, hash, ABI and fixture-arithmetic assertions.",
  counts: { ...counts, totals },
  failures,
  coverage: {
    positiveVectors: { actions: actionRequests.size, reversals: reversalRequests.size, holdings: holdingRequests.size },
    mutations: {
      actionBoundFields: fieldBinding.mutatedDerivedActionIds.length,
      reversalBoundFields: fieldBinding.mutatedDerivedReversalIds.length,
      holdingBoundFields: fieldBinding.mutatedDerivedOperationIds.length,
    },
    executed: [
      "Domain, tags, profile identifiers, selectors, interface IDs, ABI layouts and event topics where provided.",
      "Native dependency binding hashes, root, a synthetic root change, and command and holding nonce keys.",
      "Every request identifier, completed digest, calldata and receipt hash; every holding state commitment from independent starting balances and supply.",
      "Listed identifier mutations, receipt-kind change, holding identifier separation and holding nonce namespace separation.",
      "The six overlay scenarios as arithmetic models of CT-1, CT-2, CT-4, CT-5, CT-8, CT-9, CT-11, the reason registry and the native and adapter freeze projections.",
    ],
    inferred: [
      "Given canonical calldata, a matching original identifier and no reentrancy rejection, the domain mutation is checked at reason 1 and the other listed mutations retaining the original identifier are checked at reason 2.",
      "Overlay arithmetic assumes valid commands and live cases as stated; the authority result checks the reference guard under the assumed current registration.",
    ],
    unassessed: [
      {
        subject: "Profile observation preimages",
        boundary: "Command preState, postState and assessmentEvidence, plus ISSUE and REKEY assessmentEvidence, are opaque fixture inputs to receipt hashing. REDEEM assessmentEvidence is normatively zero and was checked.",
      },
      {
        subject: "Endpoint execution",
        boundary: "No endpoint, EVM, dependency, live caller registry or external profile was executed. Transaction success, validation ordering, reverts, state stutter, consultation behavior, events and runtime conformance require implementation tests or runtime evidence.",
        negativeScenarios: vectors.negative
          .filter(sample => sample.id !== "NEG-RECEIPT-KIND")
          .map(sample => sample.id),
      },
    ],
  },
  overlayResults,
  specificationNotes,
};
const report = JSON.stringify(result, (_, value) => typeof value === "bigint" ? value.toString() : value, 2);
writeFileSync(paths.out, report + "\n");
process.stdout.write(`${result.verdict} ${totals.assertions} assertions, ${totals.failed} failures, ${specificationNotes.length} specification notes\n`);
if (totals.failed > 0) process.exitCode = 1;
