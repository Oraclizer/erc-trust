// SPDX-License-Identifier: BSD-3-Clause

import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import { ZeroHash, concat, getAddress, keccak256, toBeHex, zeroPadValue } from "ethers";
import {
  ACTION_TUPLE,
  ActionKind,
  DEPENDENCY_ROOT_TAG,
  HOLDER_JUDGMENT_TAG,
  HOLDING_NONCE_TAG,
  HOLDING_OPERATION_FLAG,
  HOLDING_OPERATION_TAG,
  HOLDING_RECEIPT_PREIMAGE_TYPES,
  HOLDING_RECEIPT_TAG,
  HOLDING_SELECTORS,
  HOLDING_TUPLE,
  HoldingKind,
  KERNEL_DOMAIN,
  KERNEL_INTERFACE_ID,
  KERNEL_SELECTORS,
  PROFILE_IDS,
  PROFILE_INTERFACE_IDS,
  RECEIPT_PREIMAGE_TYPES,
  REVERSAL_TUPLE,
  ReceiptKind,
  ReversalKind,
  STATE_COMMITMENT_PREIMAGE_TYPES,
  bindingHash,
  commandHash,
  dependencyRoot,
  deriveActionId,
  deriveHoldingOperationId,
  deriveReversalId,
  encodeAction,
  encodeHoldingOperation,
  encodeReversal,
  holdingHash,
  holdingNonceKey,
  holdingReceiptHash,
  kernelSelector,
  nonceKey,
  receiptHash,
  reversalHash,
  stateCommitment,
  type ActionRequest,
  type HoldingReceiptInput,
  type HoldingRequest,
  type ReceiptInput,
  type ReversalRequest,
} from "./kernel-v3.js";

type Raw = Record<string, string>;
interface FieldMutation {
  field: string;
  originalValue: string;
  mutatedValue: string;
  derivedActionId?: string;
  derivedReversalId?: string;
  derivedOperationId?: string;
}
interface VectorFile {
  constants: {
    domain: string;
    dependencyRootTag: string;
    tags: Record<string, string>;
    kernelInterfaceId: string;
    profileIds: Record<string, string>;
    profileInterfaceIds: Record<string, string>;
    profileSelectors: Record<string, Record<string, string>>;
    selectors: Record<string, string>;
    actionCalldataLength: number;
    reversalCalldataLength: number;
    holdingCalldataLength: number;
  };
  fixture: {
    endpoint: string;
    chainId: string;
    dependencies: Record<string, { dependency: string; runtimeCodeId: string; configurationDigest: string; schema: string; judgesHolders: boolean; epoch: string }>;
    bindingHashes: Record<string, string>;
    dependencyRoot: string;
    nonceKeyExample: { authorityRef: string; authorityEpoch: string; nonce: string; nonceKey: string };
    holdingNonceKeyExample: { authorityRef: string; authorityEpoch: string; nonce: string; holdingNonceKey: string };
  };
  actions: Array<{ id: string; request: Raw; actionId: string; commandHash: string; calldata: string; receiptInput: Raw; receiptHash: string }>;
  reversals: Array<{ id: string; request: Raw; reversalId: string; reversalHash: string; calldata: string; receiptInput: Raw; receiptHash: string }>;
  holdings: Array<{ id: string; request: Raw; operationId: string; holdingHash: string; calldata: string; receipt: Raw; stateCommitment: string; receiptHash: string }>;
  holdingIdentifierSeparation: {
    holdingRequest: Raw;
    operationId: string;
    reversalRequest: Raw;
    reversalId: string;
    holdingPreimageSecondWord: string;
    reversalPreimageSecondWord: string;
    untaggedOperationDerivation: string;
  };
  negative: Array<{
    id: string;
    base?: string;
    reversalBase?: string;
    holdingBase?: string;
    mutatedDerivedActionIds?: FieldMutation[];
    mutatedDerivedReversalIds?: FieldMutation[];
    mutatedDerivedOperationIds?: FieldMutation[];
    example?: { reversalReceiptHash: string; sameFieldsWithActionKind: string };
  }>;
}

const vectors = JSON.parse(
  readFileSync(new URL("../../vectors/conformance-v3.json", import.meta.url), "utf8"),
) as VectorFile;
const endpoint = vectors.fixture.endpoint;
const chainId = BigInt(vectors.fixture.chainId);

function actionRequestOf(raw: Raw): ActionRequest {
  return {
    domain: raw.domain!,
    actionId: raw.actionId!,
    action: Number(raw.action) as ActionKind,
    subject: raw.subject!,
    source: raw.source!,
    destination: raw.destination!,
    custodian: raw.custodian!,
    amount: BigInt(raw.amount!),
    caseId: raw.caseId!,
    dependencyRoot: raw.dependencyRoot!,
    dependencyEpoch: BigInt(raw.dependencyEpoch!),
    provenanceCommitment: raw.provenanceCommitment!,
    settlementCommitment: raw.settlementCommitment!,
    proceedsCommitment: raw.proceedsCommitment!,
    entitlementCommitment: raw.entitlementCommitment!,
    authorityRef: raw.authorityRef!,
    authorityEpoch: BigInt(raw.authorityEpoch!),
    nonce: BigInt(raw.nonce!),
    validAfter: BigInt(raw.validAfter!),
    validBefore: BigInt(raw.validBefore!),
  };
}

function reversalRequestOf(raw: Raw): ReversalRequest {
  return {
    domain: raw.domain!,
    reversalId: raw.reversalId!,
    actionId: raw.actionId!,
    reversal: Number(raw.reversal) as ReversalKind,
    destination: raw.destination!,
    dependencyRoot: raw.dependencyRoot!,
    dependencyEpoch: BigInt(raw.dependencyEpoch!),
    provenanceCommitment: raw.provenanceCommitment!,
    authorityRef: raw.authorityRef!,
    authorityEpoch: BigInt(raw.authorityEpoch!),
    nonce: BigInt(raw.nonce!),
    validAfter: BigInt(raw.validAfter!),
    validBefore: BigInt(raw.validBefore!),
  };
}

function holdingRequestOf(raw: Raw): HoldingRequest {
  return {
    domain: raw.domain!,
    operationId: raw.operationId!,
    operation: Number(raw.operation) as HoldingKind,
    account: raw.account!,
    counterparty: raw.counterparty!,
    amount: BigInt(raw.amount!),
    dependencyRoot: raw.dependencyRoot!,
    dependencyEpoch: BigInt(raw.dependencyEpoch!),
    referenceCommitment: raw.referenceCommitment!,
    authorityRef: raw.authorityRef!,
    authorityEpoch: BigInt(raw.authorityEpoch!),
    nonce: BigInt(raw.nonce!),
    validAfter: BigInt(raw.validAfter!),
    validBefore: BigInt(raw.validBefore!),
  };
}

function receiptInputOf(raw: Raw): ReceiptInput {
  return {
    receiptKind: Number(raw.receiptKind) as ReceiptKind,
    commandId: raw.commandId!,
    commandKind: BigInt(raw.commandKind!),
    parentCommandId: raw.parentCommandId!,
    subject: raw.subject!,
    source: raw.source!,
    destination: raw.destination!,
    amount: BigInt(raw.amount!),
    caseId: raw.caseId!,
    authorityRef: raw.authorityRef!,
    dependencyRoot: raw.dependencyRoot!,
    provenanceCommitment: raw.provenanceCommitment!,
    assessmentEvidence: raw.assessmentEvidence!,
    preState: raw.preState!,
    postState: raw.postState!,
    externalCommitment: raw.externalCommitment!,
  };
}

function holdingReceiptInputOf(raw: Raw): HoldingReceiptInput {
  return {
    operationId: raw.operationId!,
    operation: Number(raw.operation) as HoldingKind,
    account: raw.account!,
    counterparty: raw.counterparty!,
    amount: BigInt(raw.amount!),
    referenceCommitment: raw.referenceCommitment!,
    authorityRef: raw.authorityRef!,
    dependencyRoot: raw.dependencyRoot!,
    assessmentEvidence: raw.assessmentEvidence!,
    accountBalanceBefore: BigInt(raw.accountBalanceBefore!),
    accountBalanceAfter: BigInt(raw.accountBalanceAfter!),
    counterpartyBalanceBefore: BigInt(raw.counterpartyBalanceBefore!),
    counterpartyBalanceAfter: BigInt(raw.counterpartyBalanceAfter!),
    totalSupplyBefore: BigInt(raw.totalSupplyBefore!),
    totalSupplyAfter: BigInt(raw.totalSupplyAfter!),
  };
}

/** Raw 32-byte word, written without the ABI coder so that a coder or tuple-order change cannot hide a preimage change. */
function word(value: string | bigint | number): string {
  if (typeof value === "string") {
    return zeroPadValue(value.length === 42 ? getAddress(value) : value, 32);
  }
  return zeroPadValue(toBeHex(value), 32);
}

function rawReversalWords(request: ReversalRequest, reversalIdWord: string): string[] {
  return [
    KERNEL_DOMAIN,
    word(endpoint),
    word(chainId),
    request.domain,
    reversalIdWord,
    request.actionId,
    word(request.reversal),
    word(request.destination),
    request.dependencyRoot,
    word(request.dependencyEpoch),
    request.provenanceCommitment,
    request.authorityRef,
    word(request.authorityEpoch),
    word(request.nonce),
    word(request.validAfter),
    word(request.validBefore),
  ];
}

function rawHoldingWords(request: HoldingRequest, operationIdWord: string): string[] {
  return [
    KERNEL_DOMAIN,
    HOLDING_OPERATION_TAG,
    word(endpoint),
    word(chainId),
    request.domain,
    operationIdWord,
    word(request.operation),
    word(request.account),
    word(request.counterparty),
    word(request.amount),
    request.dependencyRoot,
    word(request.dependencyEpoch),
    request.referenceCommitment,
    request.authorityRef,
    word(request.authorityEpoch),
    word(request.nonce),
    word(request.validAfter),
    word(request.validBefore),
  ];
}

function vectorById<T extends { id: string }>(list: T[], id: string): T {
  const found = list.find((vector) => vector.id === id);
  assert.ok(found, id);
  return found;
}

test("constants match the generated vectors", () => {
  assert.equal(KERNEL_DOMAIN, vectors.constants.domain);
  assert.equal(DEPENDENCY_ROOT_TAG, vectors.constants.dependencyRootTag);
  assert.deepEqual(
    { DEPENDENCY_ROOT: DEPENDENCY_ROOT_TAG, HOLDER_JUDGMENT: HOLDER_JUDGMENT_TAG, HOLDING_OPERATION: HOLDING_OPERATION_TAG, HOLDING_NONCE: HOLDING_NONCE_TAG, HOLDING_RECEIPT: HOLDING_RECEIPT_TAG },
    vectors.constants.tags,
  );
  assert.equal(KERNEL_INTERFACE_ID, vectors.constants.kernelInterfaceId);
  assert.deepEqual({ ...PROFILE_INTERFACE_IDS }, vectors.constants.profileInterfaceIds);
  assert.deepEqual(PROFILE_IDS, vectors.constants.profileIds);
  for (const [signature, selector] of Object.entries(vectors.constants.selectors)) {
    assert.equal(kernelSelector(signature), selector);
  }
  let xor = 0n;
  for (const selector of Object.values(vectors.constants.selectors)) xor ^= BigInt(selector);
  assert.equal(`0x${xor.toString(16).padStart(8, "0")}`, KERNEL_INTERFACE_ID);
  for (const [name, selectors] of Object.entries(vectors.constants.profileSelectors)) {
    let profileXor = 0n;
    for (const [signature, selector] of Object.entries(selectors)) {
      assert.equal(kernelSelector(signature), selector, signature);
      profileXor ^= BigInt(selector);
    }
    assert.equal(`0x${profileXor.toString(16).padStart(8, "0")}`, vectors.constants.profileInterfaceIds[name], name);
  }
  const holdingSelectors = Object.values(vectors.constants.profileSelectors.IERCTrustHolding!);
  assert.deepEqual(Object.values(HOLDING_SELECTORS), holdingSelectors);
  assert.equal(KERNEL_SELECTORS.executeRegulatoryReversal, "0xb797ff29");
  assert.equal(HOLDING_SELECTORS.executeHoldingOperation, "0x90eeda17");
  assert.equal(ACTION_TUPLE.startsWith("tuple(bytes32 domain,bytes32 actionId"), true);
  assert.equal(REVERSAL_TUPLE.includes("uint8 reversal,address destination,bytes32 dependencyRoot"), true);
  assert.equal(HOLDING_TUPLE.startsWith("tuple(bytes32 domain,bytes32 operationId,uint8 operation,address account,address counterparty"), true);
  assert.equal(RECEIPT_PREIMAGE_TYPES.length, 17);
  assert.equal(HOLDING_RECEIPT_PREIMAGE_TYPES.length, 12);
  assert.equal(STATE_COMMITMENT_PREIMAGE_TYPES.length, 7);
  assert.equal(HOLDING_OPERATION_FLAG | HoldingKind.REKEY, 0x42);
  assert.equal(vectors.constants.reversalCalldataLength, 420);
  assert.equal(vectors.constants.holdingCalldataLength, 452);
});

test("every action vector is reproduced by the helpers", () => {
  assert.equal(vectors.actions.length, 7);
  for (const vector of vectors.actions) {
    const request = actionRequestOf(vector.request);
    assert.equal(deriveActionId(endpoint, chainId, request), vector.actionId, vector.id);
    assert.equal(commandHash(endpoint, chainId, request), vector.commandHash, vector.id);
    const calldata = encodeAction(request);
    assert.equal(calldata, vector.calldata, vector.id);
    assert.equal((calldata.length - 2) / 2, vectors.constants.actionCalldataLength, vector.id);
    assert.equal(receiptHash(receiptInputOf(vector.receiptInput)), vector.receiptHash, vector.id);
  }
});

test("every reversal vector, the release to another account included, is reproduced by the helpers", () => {
  assert.equal(vectors.reversals.length, 4);
  for (const vector of vectors.reversals) {
    const request = reversalRequestOf(vector.request);
    assert.equal(deriveReversalId(endpoint, chainId, request), vector.reversalId, vector.id);
    assert.equal(reversalHash(endpoint, chainId, request), vector.reversalHash, vector.id);
    assert.equal(keccak256(concat(rawReversalWords(request, ZeroHash))), vector.reversalId, vector.id);
    const calldata = encodeReversal(request);
    assert.equal(calldata, vector.calldata, vector.id);
    assert.equal((calldata.length - 2) / 2, vectors.constants.reversalCalldataLength, vector.id);
    assert.equal(receiptHash(receiptInputOf(vector.receiptInput)), vector.receiptHash, vector.id);
  }
  const release = vectorById(vectors.reversals, "REVERSAL-RELEASE-DESTINATION");
  const receipt = receiptInputOf(release.receiptInput);
  assert.equal(getAddress(receipt.destination), getAddress(release.request.destination!), "receipt names the destination");
  assert.notEqual(getAddress(receipt.subject), getAddress(receipt.destination), "the subject stays the prior holder");
});

test("every holding vector is reproduced by the helpers, and the receipt recomputes from its fields", () => {
  assert.equal(vectors.holdings.length, 3);
  for (const vector of vectors.holdings) {
    const request = holdingRequestOf(vector.request);
    assert.equal(deriveHoldingOperationId(endpoint, chainId, request), vector.operationId, vector.id);
    assert.equal(holdingHash(endpoint, chainId, request), vector.holdingHash, vector.id);
    assert.equal(keccak256(concat(rawHoldingWords(request, ZeroHash))), vector.operationId, vector.id);
    assert.equal(keccak256(concat(rawHoldingWords(request, request.operationId))), vector.holdingHash, vector.id);
    const calldata = encodeHoldingOperation(request);
    assert.equal(calldata, vector.calldata, vector.id);
    assert.equal((calldata.length - 2) / 2, vectors.constants.holdingCalldataLength, vector.id);
    const input = holdingReceiptInputOf(vector.receipt);
    assert.equal(stateCommitment(input), vector.stateCommitment, vector.id);
    assert.equal(vector.receipt.stateCommitment, vector.stateCommitment, vector.id);
    assert.equal(holdingReceiptHash(input), vector.receiptHash, vector.id);
    assert.equal(vector.receipt.receiptHash, vector.receiptHash, vector.id);
    // Raw word-by-word recomputation of both hashes.
    const rawState = keccak256(concat([
      KERNEL_DOMAIN,
      word(input.accountBalanceBefore),
      word(input.accountBalanceAfter),
      word(input.counterpartyBalanceBefore),
      word(input.counterpartyBalanceAfter),
      word(input.totalSupplyBefore),
      word(input.totalSupplyAfter),
    ]));
    assert.equal(rawState, vector.stateCommitment, vector.id);
    const rawReceipt = keccak256(concat([
      KERNEL_DOMAIN,
      HOLDING_RECEIPT_TAG,
      input.operationId,
      word(input.operation),
      word(input.account),
      word(input.counterparty),
      word(input.amount),
      input.referenceCommitment,
      input.authorityRef,
      input.dependencyRoot,
      input.assessmentEvidence,
      rawState,
    ]));
    assert.equal(rawReceipt, vector.receiptHash, vector.id);
  }
  const rekey = holdingReceiptInputOf(vectorById(vectors.holdings, "HOLDING-REKEY").receipt);
  assert.ok(rekey.amount > BigInt(vectorById(vectors.holdings, "HOLDING-REKEY").request.amount!), "the whole balance moved");
  assert.equal(rekey.totalSupplyBefore, rekey.totalSupplyAfter, "a replacement keeps the supply");
  const redeem = holdingReceiptInputOf(vectorById(vectors.holdings, "HOLDING-REDEEM").receipt);
  assert.equal(redeem.assessmentEvidence, ZeroHash, "a redemption consults no binding");
});

test("the holding identifier is separated from command identifiers by its tag", () => {
  const separation = vectors.holdingIdentifierSeparation;
  const holding = holdingRequestOf(separation.holdingRequest);
  const reversal = reversalRequestOf(separation.reversalRequest);
  assert.equal(deriveHoldingOperationId(endpoint, chainId, holding), separation.operationId);
  assert.equal(deriveReversalId(endpoint, chainId, reversal), separation.reversalId);
  assert.notEqual(separation.operationId, separation.reversalId);
  assert.equal(separation.holdingPreimageSecondWord, HOLDING_OPERATION_TAG);
  assert.equal(separation.reversalPreimageSecondWord, word(endpoint));
  assert.ok(BigInt(HOLDING_OPERATION_TAG) >= 2n ** 160n, "the tag is not an address word");
  assert.notEqual(separation.untaggedOperationDerivation, separation.operationId);
});

test("dependency bindings with the holder judgment, the root, and the nonce keys are reproduced", () => {
  const kinds = { policy: 0, identity: 1, settlement: 2, entitlement: 3 } as const;
  for (const [name, kind] of Object.entries(kinds)) {
    const entry = vectors.fixture.dependencies[name]!;
    assert.equal(entry.judgesHolders, kind === 1, `${name}: only the identity binding judges holders in the fixture`);
    assert.equal(
      bindingHash(kind, entry.dependency, entry.runtimeCodeId, entry.configurationDigest, entry.schema, entry.judgesHolders, BigInt(entry.epoch)),
      vectors.fixture.bindingHashes[name],
      name,
    );
    const rawBinding = keccak256(concat([
      KERNEL_DOMAIN,
      word(kind),
      word(entry.dependency),
      entry.runtimeCodeId,
      entry.configurationDigest,
      entry.schema,
      word(entry.judgesHolders ? 1 : 0),
      word(BigInt(entry.epoch)),
    ]));
    assert.equal(rawBinding, vectors.fixture.bindingHashes[name], `${name} raw words`);
  }
  const identity = vectors.fixture.dependencies.identity!;
  assert.notEqual(
    bindingHash(1, identity.dependency, identity.runtimeCodeId, identity.configurationDigest, identity.schema, false, BigInt(identity.epoch)),
    vectors.fixture.bindingHashes.identity,
    "the judgment is bound",
  );
  const hashes = vectors.fixture.bindingHashes;
  assert.equal(dependencyRoot(hashes.policy!, hashes.identity!, hashes.settlement!, hashes.entitlement!), vectors.fixture.dependencyRoot);
  const example = vectors.fixture.nonceKeyExample;
  assert.equal(nonceKey(example.authorityRef, BigInt(example.authorityEpoch), BigInt(example.nonce)), example.nonceKey);
  const holdingExample = vectors.fixture.holdingNonceKeyExample;
  assert.equal(
    holdingNonceKey(holdingExample.authorityRef, BigInt(holdingExample.authorityEpoch), BigInt(holdingExample.nonce)),
    holdingExample.holdingNonceKey,
  );
  assert.notEqual(
    nonceKey(holdingExample.authorityRef, BigInt(holdingExample.authorityEpoch), BigInt(holdingExample.nonce)),
    holdingExample.holdingNonceKey,
    "holding nonces are apart from command nonces",
  );
});

test("negative vectors are consumed: field mutations of the three requests and receipt kind separation", () => {
  const binding = vectors.negative.find((entry) => entry.id === "NEG-FIELD-BINDING");
  assert.ok(binding && binding.mutatedDerivedActionIds && binding.mutatedDerivedReversalIds && binding.mutatedDerivedOperationIds);

  const action = actionRequestOf(vectorById(vectors.actions, binding.base!).request);
  const actionIds = new Set<string>([deriveActionId(endpoint, chainId, action)]);
  assert.equal(binding.mutatedDerivedActionIds.length, 19);
  for (const entry of binding.mutatedDerivedActionIds) {
    const field = entry.field as keyof ActionRequest;
    assert.equal(String(action[field]), entry.originalValue, entry.field);
    const value = typeof action[field] === "bigint" ? BigInt(entry.mutatedValue) : entry.field === "action" ? Number(entry.mutatedValue) : entry.mutatedValue;
    const derived = deriveActionId(endpoint, chainId, { ...action, [field]: value } as ActionRequest);
    assert.equal(derived, entry.derivedActionId, entry.field);
    assert.equal(actionIds.has(derived), false, entry.field);
    actionIds.add(derived);
  }

  const reversal = reversalRequestOf(vectorById(vectors.reversals, binding.reversalBase!).request);
  const reversalIds = new Set<string>([deriveReversalId(endpoint, chainId, reversal)]);
  assert.equal(binding.mutatedDerivedReversalIds.length, 12);
  for (const entry of binding.mutatedDerivedReversalIds) {
    const field = entry.field as keyof ReversalRequest;
    const value = typeof reversal[field] === "bigint" ? BigInt(entry.mutatedValue) : entry.field === "reversal" ? Number(entry.mutatedValue) : entry.mutatedValue;
    const derived = deriveReversalId(endpoint, chainId, { ...reversal, [field]: value } as ReversalRequest);
    assert.equal(derived, entry.derivedReversalId, entry.field);
    assert.equal(reversalIds.has(derived), false, entry.field);
    reversalIds.add(derived);
  }

  const holding = holdingRequestOf(vectorById(vectors.holdings, binding.holdingBase!).request);
  const operationIds = new Set<string>([deriveHoldingOperationId(endpoint, chainId, holding)]);
  assert.equal(binding.mutatedDerivedOperationIds.length, 13);
  for (const entry of binding.mutatedDerivedOperationIds) {
    const field = entry.field as keyof HoldingRequest;
    const value = typeof holding[field] === "bigint" ? BigInt(entry.mutatedValue) : entry.field === "operation" ? Number(entry.mutatedValue) : entry.mutatedValue;
    const derived = deriveHoldingOperationId(endpoint, chainId, { ...holding, [field]: value } as HoldingRequest);
    assert.equal(derived, entry.derivedOperationId, entry.field);
    assert.equal(operationIds.has(derived), false, entry.field);
    operationIds.add(derived);
  }

  const kind = vectors.negative.find((entry) => entry.id === "NEG-RECEIPT-KIND");
  assert.ok(kind && kind.example);
  const unfreeze = receiptInputOf(vectors.reversals[0]!.receiptInput);
  assert.equal(receiptHash(unfreeze), kind.example.reversalReceiptHash);
  assert.equal(receiptHash({ ...unfreeze, receiptKind: ReceiptKind.ACTION }), kind.example.sameFieldsWithActionKind);
  for (const id of ["NEG-DESTINATION-SHAPE", "NEG-HOLDER-JUDGMENT", "NEG-HOLDING-ROLE", "NEG-HOLDING-REPLAY", "NEG-ISSUER-AUTHORITY", "NEG-HOLDING-TARGET", "NEG-HOLDING-AMOUNT"]) {
    assert.ok(vectors.negative.some((entry) => entry.id === id), id);
  }
});

test("helpers normalize address case and agree with raw words on synthetic requests whose words are all distinct", () => {
  const holding: HoldingRequest = {
    domain: KERNEL_DOMAIN,
    operationId: ZeroHash,
    operation: HoldingKind.REKEY,
    account: "0x0000000000000000000000000000000000000c11",
    counterparty: "0x0000000000000000000000000000000000000c12",
    amount: 81n,
    dependencyRoot: `0x${"82".repeat(32)}`,
    dependencyEpoch: 83n,
    referenceCommitment: `0x${"84".repeat(32)}`,
    authorityRef: `0x${"85".repeat(32)}`,
    authorityEpoch: 86n,
    nonce: 87n,
    validAfter: 88n,
    validBefore: 89n,
  };
  const operationId = keccak256(concat(rawHoldingWords(holding, ZeroHash)));
  assert.equal(deriveHoldingOperationId(endpoint, chainId, holding), operationId);
  const upper = { ...holding, account: holding.account.toUpperCase().replace("0X", "0x") };
  assert.equal(deriveHoldingOperationId(endpoint, chainId, upper), operationId, "address case is normalized");

  const reversal: ReversalRequest = {
    domain: KERNEL_DOMAIN,
    reversalId: ZeroHash,
    actionId: `0x${"91".repeat(32)}`,
    reversal: ReversalKind.RELEASE,
    destination: "0x0000000000000000000000000000000000000d13",
    dependencyRoot: `0x${"92".repeat(32)}`,
    dependencyEpoch: 93n,
    provenanceCommitment: `0x${"94".repeat(32)}`,
    authorityRef: `0x${"95".repeat(32)}`,
    authorityEpoch: 96n,
    nonce: 97n,
    validAfter: 98n,
    validBefore: 99n,
  };
  const reversalId = keccak256(concat(rawReversalWords(reversal, ZeroHash)));
  assert.equal(deriveReversalId(endpoint, chainId, reversal), reversalId);
  assert.equal(
    deriveReversalId(endpoint, chainId, { ...reversal, destination: reversal.destination.toUpperCase().replace("0X", "0x") }),
    reversalId,
    "the destination is normalized",
  );
});
