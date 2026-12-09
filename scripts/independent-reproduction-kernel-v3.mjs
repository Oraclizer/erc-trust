#!/usr/bin/env node
// SPDX-License-Identifier: BSD-3-Clause
//
// Independent reproduction of the ERC-TRUST kernel version 3 conformance vectors.
//
// The normative definition (spec/erc-trust-kernel-v3.json, its rendered prose
// spec/generated/kernel-v3.md, and its rendered ABI spec/generated/kernel-v3-abi.json)
// was transcribed by hand into this file: the constant strings, the enum values, the
// struct field orders, the hash preimage lists, the interface function lists, the
// validation orders with their reason codes, the per-action, reversal, and holding
// rules, and the case transition table. The author was instructed to read only those
// three files, the vector file, and the ethers package, and reports having read only
// those. This is a statement about how the program was written, not a property the
// program can check.
//
// At run time the program parses only the vector file. It does not parse the
// definition or the ABI file; it records the sha256 of their bytes, so a changed
// definition changes the receipt. The external module ethers supplies keccak-256 and
// an independent ABI encoder that cross-checks every hand-written encoding; no value
// is taken from it otherwise.
//
// Usage:
//   node scripts/independent-reproduction-kernel-v3.mjs \
//     --vectors vectors/conformance-v3.json --ethers sdk/node_modules/ethers \
//     --schema spec/erc-trust-kernel-v3.json --abi spec/generated/kernel-v3-abi.json \
//     --out evidence/independent-reproduction-kernel-v3.json
//
// Exit status: 0 when every assertion passes, 1 when an assertion fails, 2 on a usage
// or input error. The receipt holds no time, absolute path, random value, or
// platform-dependent value, so a rerun on any platform writes the same bytes.

import fs from 'node:fs';
import path from 'node:path';
import process from 'node:process';
import { createHash } from 'node:crypto';
import { createRequire } from 'node:module';

const PROGRAM = 'scripts/independent-reproduction-kernel-v3.mjs';

class UsageError extends Error {}
class InputError extends Error {}

function usage(message) {
  throw new UsageError(
    `${message}\nusage: node ${PROGRAM} --vectors <file> --ethers <dir> --schema <file> --abi <file> --out <file>`,
  );
}

function parseArgs(argv) {
  const names = ['vectors', 'ethers', 'schema', 'abi', 'out'];
  const args = {};
  for (let i = 0; i < argv.length; i += 2) {
    const flag = argv[i];
    if (!flag.startsWith('--') || !names.includes(flag.slice(2))) usage(`unknown argument ${flag}`);
    if (i + 1 >= argv.length) usage(`missing value for ${flag}`);
    args[flag.slice(2)] = argv[i + 1];
  }
  for (const n of names) if (args[n] === undefined) usage(`missing --${n}`);
  return args;
}

// Path relative to the working directory, with forward slashes on every platform.
function repoPath(p) {
  return path.relative(process.cwd(), path.resolve(p)).split(path.sep).join('/');
}

let ETHERS = null;

function loadEthers(dir) {
  const abs = path.resolve(dir);
  const requireFrom = createRequire(import.meta.url);
  const mod = requireFrom(abs);
  const pkg = JSON.parse(fs.readFileSync(path.join(abs, 'package.json'), 'utf8'));
  if (typeof mod.keccak256 !== 'function' || typeof mod.AbiCoder !== 'function') {
    usage(`${dir} does not provide the ethers keccak256 function and AbiCoder class`);
  }
  return { mod, name: pkg.name, version: pkg.version };
}

// ---------------------------------------------------------------------------
// Bytes, words, and hashing
// ---------------------------------------------------------------------------

const ZERO32 = `0x${'00'.repeat(32)}`;
const ZERO20 = `0x${'00'.repeat(20)}`;
const LIMIT = { uint8: 1n << 8n, uint16: 1n << 16n, uint48: 1n << 48n, uint64: 1n << 64n, uint256: 1n << 256n };
const MAX_UINT256 = (1n << 256n) - 1n;

function toBig(v, where) {
  if (typeof v === 'bigint' && v >= 0n) return v;
  if (typeof v === 'number' && Number.isSafeInteger(v) && v >= 0) return BigInt(v);
  if (typeof v === 'string' && /^(0|[1-9][0-9]*)$/.test(v)) return BigInt(v);
  throw new InputError(`${where}: not an unsigned decimal integer: ${JSON.stringify(v)}`);
}

function hexOf(v, bytes, where) {
  if (typeof v !== 'string' || !new RegExp(`^0x[0-9a-fA-F]{${bytes * 2}}$`).test(v)) {
    throw new InputError(`${where}: not ${bytes} bytes of hex: ${JSON.stringify(v)}`);
  }
  return v.toLowerCase();
}

// Comparison form of a value: lowercase hex, decimal integers, plain strings.
function canon(v) {
  if (typeof v === 'bigint') return v.toString(10);
  if (typeof v === 'number' || typeof v === 'boolean') return String(v);
  if (typeof v === 'string' && /^0x[0-9a-fA-F]*$/.test(v)) return v.toLowerCase();
  if (typeof v === 'string') return v;
  if (v === undefined || v === null) return String(v);
  return JSON.stringify(v, (k, x) => (typeof x === 'bigint' ? x.toString(10) : x));
}

function keccakHex(hex) {
  return ETHERS.mod.keccak256(hex).toLowerCase();
}

function keccakUtf8(text) {
  return keccakHex(`0x${Buffer.from(text, 'utf8').toString('hex')}`);
}

function sha256Hex(bytes) {
  return `0x${createHash('sha256').update(bytes).digest('hex')}`;
}

function byteLength(hex) {
  return typeof hex === 'string' && /^0x([0-9a-fA-F]{2})*$/.test(hex) ? (hex.length - 2) / 2 : -1;
}

// hashes.encoding.rule: one 32-byte word per item; addresses and narrow integers are
// left-padded with zero bytes; enums are their uint8 value; a struct is the static tuple
// of its fields in fields order.
function word(type, value, enumName, where) {
  switch (type) {
    case 'bytes32':
      return hexOf(value, 32, where).slice(2);
    case 'address':
      return '0'.repeat(24) + hexOf(value, 20, where).slice(2);
    case 'bool':
      if (typeof value !== 'boolean') throw new InputError(`${where}: not a bool: ${JSON.stringify(value)}`);
      return (value ? 1n : 0n).toString(16).padStart(64, '0');
    default: {
      const limit = LIMIT[type];
      if (limit === undefined) throw new InputError(`${where}: unsupported type ${type}`);
      const n = toBig(value, where);
      if (n >= limit) throw new InputError(`${where}: value does not fit ${type}`);
      if (enumName && n >= BigInt(ENUM[enumName].length)) throw new InputError(`${where}: outside ${enumName}`);
      return n.toString(16).padStart(64, '0');
    }
  }
}

// Preimage items.
const B32 = (name, v) => ({ name, type: 'bytes32', v });
const ADDR = (name, v) => ({ name, type: 'address', v });
const UINT = (type, name, v, enumName) => ({ name, type, v, enumName });
const BOOL = (name, v) => ({ name, type: 'bool', v });
const STRUCT_ITEM = (struct, v) => ({ name: struct, struct, v });

function handWords(items) {
  const words = [];
  for (const it of items) {
    if (it.struct) {
      for (const [field, type, enumName] of STRUCT[it.struct]) {
        words.push(word(type, it.v[field], enumName, `${it.struct}.${field}`));
      }
    } else {
      words.push(word(it.type, it.v, it.enumName, it.name));
    }
  }
  return words;
}

// The same items through the ethers ABI coder, used only to cross-check handWords.
function ethersEncoding(items) {
  const types = [];
  const values = [];
  const val = (type, v) => (type === 'bytes32' || type === 'address' || type === 'bool' ? v : toBig(v, 'value'));
  for (const it of items) {
    if (it.struct) {
      types.push(`tuple(${STRUCT[it.struct].map((f) => f[1]).join(',')})`);
      values.push(STRUCT[it.struct].map(([field, type]) => val(type, it.v[field])));
    } else {
      types.push(it.type);
      values.push(val(it.type, it.v));
    }
  }
  return ETHERS.mod.AbiCoder.defaultAbiCoder().encode(types, values).toLowerCase();
}

const CROSS = { encodings: 0, disagreements: [] };
let SINK = null;

function encode(items, label) {
  const words = handWords(items);
  const hex = `0x${words.join('')}`;
  let other = null;
  try {
    other = ethersEncoding(items);
  } catch {
    other = null;
  }
  const agree = other === hex;
  CROSS.encodings += 1;
  if (!agree) CROSS.disagreements.push(label);
  if (SINK) SINK.recordEncoding(label, agree);
  return { hex, words };
}

function hashItems(items, label) {
  return keccakHex(encode(items, label).hex);
}

// ---------------------------------------------------------------------------
// Transcribed definition. The author reports copying every value in this section by hand
// from the normative definition (a statement about how the program was written). The
// program does not parse the definition file at run time.
// ---------------------------------------------------------------------------

const DEF = {
  domainString: 'ERC-TRUST/v3', // domain.string
  standardVersion: 3, // domain.standardVersion
  assurance: 'unaudited-not-for-production', // status.assurance
  // vectors.negativeFieldBinding: the three requests that NEG-FIELD-BINDING mutates.
  fieldBindingBases: { base: 'ACTION-FREEZE', reversalBase: 'REVERSAL-RELEASE-DESTINATION', holdingBase: 'HOLDING-REKEY' },
  // vectors.scenarios: authority epochs 1, and 3 for the custody disposition.
  commandAuthorityEpoch: '1',
  custodyDispositionAuthorityEpoch: '3',
  tagStrings: {
    // tags.*.string
    DEPENDENCY_ROOT: 'ERC-TRUST/v3/dependency-root',
    HOLDER_JUDGMENT: 'ERC-TRUST/v3/judges-holders',
    HOLDING_OPERATION: 'ERC-TRUST/v3/holding-operation',
    HOLDING_NONCE: 'ERC-TRUST/v3/holding-nonce',
    HOLDING_RECEIPT: 'ERC-TRUST/v3/holding-receipt',
  },
  profileStrings: {
    // profiles.*.profileId.string
    'native-full': 'ERC-TRUST/v3/native-full',
    'erc3643-partial': 'ERC-TRUST/v3/erc3643-partial',
    'erc3643-verified-full': 'ERC-TRUST/v3/erc3643-verified-full',
  },
  // Sizes stated in prose by structs.*.description and hashes.*.rule.
  statedWords: { ActionRequest: 20, ReversalRequest: 13, HoldingRequest: 14, receiptHash: 17, holdingReceiptHash: 12 },
  statedCalldata: { ActionRequest: 644, ReversalRequest: 420, HoldingRequest: 452 },
};

// enums.*.values; the array index is the value.
const ENUM = {
  ActionKind: ['FREEZE', 'SEIZE', 'CONFISCATE', 'LIQUIDATE', 'RESTRICT', 'RECOVER'],
  ReversalKind: ['UNFREEZE', 'RELEASE', 'UNRESTRICT'],
  HoldingKind: ['ISSUE', 'REDEEM', 'REKEY'],
  ReceiptKind: ['NONE', 'ACTION', 'REVERSAL'],
  BindingKind: ['POLICY', 'IDENTITY', 'SETTLEMENT', 'ENTITLEMENT'],
  AssessmentOutcome: ['APPLICABLE', 'REJECTED', 'OPERATIONAL_FAILURE'],
  Lifecycle: ['NONE', 'PREPARED', 'APPLIED', 'REVERSED'],
  ProfileKind: ['UNSUPPORTED', 'NATIVE_FULL', 'VERIFIED_FULL', 'PARTIAL'],
  CasePhase: ['NONE', 'OPEN', 'TERMINAL'],
  CaseFamily: ['NONE', 'FREEZE', 'RESTRICT', 'CUSTODY', 'DISPOSITION'],
};

function enumValue(name, member) {
  const i = ENUM[name].indexOf(member);
  if (i < 0) throw new InputError(`${member} is not a member of ${name}`);
  return i;
}

// structs.<request>.fields as [name, type, enum]; fields encode, hash, and appear in
// calldata in this order.
const STRUCT = {
  ActionRequest: [
    ['domain', 'bytes32'],
    ['actionId', 'bytes32'],
    ['action', 'uint8', 'ActionKind'],
    ['subject', 'address'],
    ['source', 'address'],
    ['destination', 'address'],
    ['custodian', 'address'],
    ['amount', 'uint256'],
    ['caseId', 'bytes32'],
    ['dependencyRoot', 'bytes32'],
    ['dependencyEpoch', 'uint64'],
    ['provenanceCommitment', 'bytes32'],
    ['settlementCommitment', 'bytes32'],
    ['proceedsCommitment', 'bytes32'],
    ['entitlementCommitment', 'bytes32'],
    ['authorityRef', 'bytes32'],
    ['authorityEpoch', 'uint64'],
    ['nonce', 'uint256'],
    ['validAfter', 'uint48'],
    ['validBefore', 'uint48'],
  ],
  ReversalRequest: [
    ['domain', 'bytes32'],
    ['reversalId', 'bytes32'],
    ['actionId', 'bytes32'],
    ['reversal', 'uint8', 'ReversalKind'],
    ['destination', 'address'],
    ['dependencyRoot', 'bytes32'],
    ['dependencyEpoch', 'uint64'],
    ['provenanceCommitment', 'bytes32'],
    ['authorityRef', 'bytes32'],
    ['authorityEpoch', 'uint64'],
    ['nonce', 'uint256'],
    ['validAfter', 'uint48'],
    ['validBefore', 'uint48'],
  ],
  HoldingRequest: [
    ['domain', 'bytes32'],
    ['operationId', 'bytes32'],
    ['operation', 'uint8', 'HoldingKind'],
    ['account', 'address'],
    ['counterparty', 'address'],
    ['amount', 'uint256'],
    ['dependencyRoot', 'bytes32'],
    ['dependencyEpoch', 'uint64'],
    ['referenceCommitment', 'bytes32'],
    ['authorityRef', 'bytes32'],
    ['authorityEpoch', 'uint64'],
    ['nonce', 'uint256'],
    ['validAfter', 'uint48'],
    ['validBefore', 'uint48'],
  ],
};

const ID_FIELD = { ActionRequest: 'actionId', ReversalRequest: 'reversalId', HoldingRequest: 'operationId' };

// hashes.receiptHash.preimage after the domain, typed by structs.Receipt.fields.
const RECEIPT_FIELDS = [
  ['receiptKind', 'uint8', 'ReceiptKind'],
  ['commandId', 'bytes32'],
  ['commandKind', 'uint8'],
  ['parentCommandId', 'bytes32'],
  ['subject', 'address'],
  ['source', 'address'],
  ['destination', 'address'],
  ['amount', 'uint256'],
  ['caseId', 'bytes32'],
  ['authorityRef', 'bytes32'],
  ['dependencyRoot', 'bytes32'],
  ['provenanceCommitment', 'bytes32'],
  ['assessmentEvidence', 'bytes32'],
  ['preState', 'bytes32'],
  ['postState', 'bytes32'],
  ['externalCommitment', 'bytes32'],
];
// Receipt fields whose preimages are profile-defined (structs.Receipt.fields meanings).
const PROFILE_DEFINED_RECEIPT_FIELDS = ['assessmentEvidence', 'preState', 'postState'];

// hashes.holdingReceiptHash.preimage after the domain and tags.HOLDING_RECEIPT.
const HOLDING_RECEIPT_FIELDS = [
  ['operationId', 'bytes32'],
  ['operation', 'uint8', 'HoldingKind'],
  ['account', 'address'],
  ['counterparty', 'address'],
  ['amount', 'uint256'],
  ['referenceCommitment', 'bytes32'],
  ['authorityRef', 'bytes32'],
  ['dependencyRoot', 'bytes32'],
  ['assessmentEvidence', 'bytes32'],
  ['stateCommitment', 'bytes32'],
];
// hashes.stateCommitment.preimage after the domain (all uint256).
const STATE_FIELDS = [
  'accountBalanceBefore',
  'accountBalanceAfter',
  'counterpartyBalanceBefore',
  'counterpartyBalanceAfter',
  'totalSupplyBefore',
  'totalSupplyAfter',
];
// structs.HoldingReceipt.fields, in order.
const HOLDING_RECEIPT_ALL = [...HOLDING_RECEIPT_FIELDS.map((f) => f[0]), ...STATE_FIELDS, 'receiptHash'];

// interface.functions and profileInterfaces.*.functions: [name, parameters]; a
// parameter is a struct name or a canonical type.
const KERNEL_FUNCTIONS = [
  ['executeRegulatoryAction', ['ActionRequest']],
  ['executeRegulatoryReversal', ['ReversalRequest']],
  ['deriveActionId', ['ActionRequest']],
  ['deriveReversalId', ['ReversalRequest']],
  ['actionRecord', ['bytes32']],
  ['receipt', ['bytes32']],
  ['caseRecord', ['bytes32']],
  ['dependencyState', []],
  ['trustProfile', []],
];
const PROFILE_INTERFACES = {
  IERCTrustNativeRoute: [
    ['executeERC7943Action', ['ActionRequest']],
    ['executeERC7943Reversal', ['ReversalRequest']],
  ],
  ITrustBoundDependency: [
    ['configurationDigest', []],
    ['assess', ['bytes32', 'uint8', 'address', 'address', 'uint256', 'bytes32', 'uint64']],
  ],
  ITrustHolderJudgment: [['judgesHolders', []]],
  IERCTrustHolding: [
    ['executeHoldingOperation', ['HoldingRequest']],
    ['deriveHoldingOperationId', ['HoldingRequest']],
    ['holdingReceiptHash', ['bytes32']],
  ],
};
// Typed function whose selector prefixes each vector's calldata (hashes.encoding.canonicality
// names the typed command functions; see method.ambiguities.current).
const TYPED_FUNCTION = {
  ActionRequest: 'executeRegulatoryAction',
  ReversalRequest: 'executeRegulatoryReversal',
  HoldingRequest: 'executeHoldingOperation',
};

// shapeRules.order and shapeRules.holding.order, transcribed; the model below follows them.
const ORDER_TEXT = {
  command: [
    '1 domain (reason 1)',
    '2 identifier (reason 2)',
    '3 command identifier not already applied (TrustReplay)',
    '4 validity window (reason 3)',
    '5 authority epoch (reason 4), then the registered account (TrustUnauthorized)',
    '6 dependency root and epoch (reason 5)',
    '7 nonce tuple not already consumed (TrustReplay)',
    '8 provenanceCommitment, subject, and caseId nonzero, and destination zero for UNFREEZE and UNRESTRICT (reason 6)',
    '9 TERMINAL case, for a reversal the case of the referenced action (TrustTerminal)',
    '10 action: per-action field and state rules (reasons 6, 8, 9, 10, 12, 13) in implementation-defined order; reversal: lifecycle (11), pairing (7), current effect (11 or 8), nonzero RELEASE destination (6)',
  ],
  holding: [
    '1 domain (reason 1)',
    '2 operationId equals its derivation (reason 2)',
    '3 operationId not already applied (TrustReplay)',
    '4 validity window (reason 3)',
    '5 issuer authority epoch (reason 4), then registered issuer account (TrustUnauthorized)',
    '6 dependency root and epoch (reason 5)',
    '7 holding nonce tuple not already consumed (TrustReplay)',
    '8 field and role rules (reason 6)',
    '9 state rules (reason 14 or 15) in implementation-defined order',
  ],
};

// caseTransitions.families and shapeRules.reversal.pairing.
const FAMILY_OF = {
  FREEZE: 'FREEZE',
  RESTRICT: 'RESTRICT',
  SEIZE: 'CUSTODY',
  CONFISCATE: 'DISPOSITION',
  LIQUIDATE: 'DISPOSITION',
  RECOVER: 'DISPOSITION',
};
const DISPOSITIONS = ['CONFISCATE', 'LIQUIDATE', 'RECOVER'];
const PAIRS_WITH = { UNFREEZE: 'FREEZE', RELEASE: 'SEIZE', UNRESTRICT: 'RESTRICT' };

// ---------------------------------------------------------------------------
// Values computed from the transcription
// ---------------------------------------------------------------------------

const K = {};

function computeConstants() {
  K.DOMAIN = keccakUtf8(DEF.domainString);
  K.TAG = Object.fromEntries(Object.entries(DEF.tagStrings).map(([t, s]) => [t, keccakUtf8(s)]));
  K.PROFILE = Object.fromEntries(Object.entries(DEF.profileStrings).map(([p, s]) => [p, keccakUtf8(s)]));
}

const DOMAIN_ITEM = () => B32('domain', K.DOMAIN);
const ENDPOINT_ITEMS = (fx) => [ADDR('endpoint', fx.endpoint), UINT('uint256', 'chainId', fx.chainId)];

// hashes.*.preimage, transcribed in order.
const PREIMAGE = {
  actionId: (fx, req) => [DOMAIN_ITEM(), ...ENDPOINT_ITEMS(fx), STRUCT_ITEM('ActionRequest', { ...req, actionId: ZERO32 })],
  commandHash: (fx, req) => [DOMAIN_ITEM(), ...ENDPOINT_ITEMS(fx), STRUCT_ITEM('ActionRequest', req)],
  reversalId: (fx, req) => [
    DOMAIN_ITEM(),
    ...ENDPOINT_ITEMS(fx),
    STRUCT_ITEM('ReversalRequest', { ...req, reversalId: ZERO32 }),
  ],
  reversalHash: (fx, req) => [DOMAIN_ITEM(), ...ENDPOINT_ITEMS(fx), STRUCT_ITEM('ReversalRequest', req)],
  operationId: (fx, req) => [
    DOMAIN_ITEM(),
    B32('tags.HOLDING_OPERATION', K.TAG.HOLDING_OPERATION),
    ...ENDPOINT_ITEMS(fx),
    STRUCT_ITEM('HoldingRequest', { ...req, operationId: ZERO32 }),
  ],
  holdingHash: (fx, req) => [
    DOMAIN_ITEM(),
    B32('tags.HOLDING_OPERATION', K.TAG.HOLDING_OPERATION),
    ...ENDPOINT_ITEMS(fx),
    STRUCT_ITEM('HoldingRequest', req),
  ],
  bindingHash: (b) => [
    DOMAIN_ITEM(),
    UINT('uint8', 'kind', b.kind, 'BindingKind'),
    ADDR('dependency', b.dependency),
    B32('runtimeCodeId', b.runtimeCodeId),
    B32('configurationDigest', b.configurationDigest),
    B32('schema', b.schema),
    BOOL('judgesHolders', b.judgesHolders),
    UINT('uint64', 'epoch', b.epoch),
  ],
  dependencyRoot: (r) => [
    DOMAIN_ITEM(),
    B32('tags.DEPENDENCY_ROOT', K.TAG.DEPENDENCY_ROOT),
    B32('policyBinding', r.POLICY),
    B32('identityBinding', r.IDENTITY),
    B32('settlementBinding', r.SETTLEMENT),
    B32('entitlementBinding', r.ENTITLEMENT),
  ],
  receiptHash: (r) => [DOMAIN_ITEM(), ...RECEIPT_FIELDS.map(([f, t, e]) => ({ name: f, type: t, v: r[f], enumName: e }))],
  nonceKey: (k) => [
    DOMAIN_ITEM(),
    B32('authorityRef', k.authorityRef),
    UINT('uint64', 'authorityEpoch', k.authorityEpoch),
    UINT('uint256', 'nonce', k.nonce),
  ],
  holdingNonceKey: (k) => [
    DOMAIN_ITEM(),
    B32('tags.HOLDING_NONCE', K.TAG.HOLDING_NONCE),
    B32('authorityRef', k.authorityRef),
    UINT('uint64', 'authorityEpoch', k.authorityEpoch),
    UINT('uint256', 'nonce', k.nonce),
  ],
  stateCommitment: (s) => [DOMAIN_ITEM(), ...STATE_FIELDS.map((f) => UINT('uint256', f, s[f]))],
  holdingReceiptHash: (r) => [
    DOMAIN_ITEM(),
    B32('tags.HOLDING_RECEIPT', K.TAG.HOLDING_RECEIPT),
    ...HOLDING_RECEIPT_FIELDS.map(([f, t, e]) => ({ name: f, type: t, v: r[f], enumName: e })),
  ],
  // structs.Receipt.fields externalCommitment for LIQUIDATE: keccak256(abi.encode(settlement, proceeds)).
  liquidateExternal: (req) => [
    B32('settlementCommitment', req.settlementCommitment),
    B32('proceedsCommitment', req.proceedsCommitment),
  ],
};

const H = Object.fromEntries(
  Object.keys(PREIMAGE).map((name) => [name, (...a) => hashItems(PREIMAGE[name](...a), `${name} preimage`)]),
);

const DERIVE_ID = {
  ActionRequest: (fx, req) => H.actionId(fx, req),
  ReversalRequest: (fx, req) => H.reversalId(fx, req),
  HoldingRequest: (fx, req) => H.operationId(fx, req),
};

// hashes.encoding.signatures: name followed by the parenthesized comma-separated canonical
// parameter types with no spaces; a struct is the parenthesized list of its field types.
function signatureOf(name, params) {
  const t = (p) => (STRUCT[p] ? `(${STRUCT[p].map((f) => f[1]).join(',')})` : p);
  return `${name}(${params.map(t).join(',')})`;
}

function selectorOf(signature) {
  return keccakUtf8(signature).slice(0, 10);
}

// interface.erc165.rule: XOR of the selectors of every listed function.
function interfaceIdOf(functions) {
  let acc = 0;
  for (const [name, params] of functions) {
    acc = (acc ^ Number.parseInt(selectorOf(signatureOf(name, params)).slice(2), 16)) >>> 0;
  }
  return `0x${acc.toString(16).padStart(8, '0')}`;
}

function typedSelector(structName) {
  return selectorOf(signatureOf(TYPED_FUNCTION[structName], [structName]));
}

function calldataOf(structName, req) {
  return typedSelector(structName) + encode([STRUCT_ITEM(structName, req)], `${structName} calldata`).hex.slice(2);
}

// hashes.encoding.canonicality: exact length, the selector, no dirty high bits in narrow
// integer or address words, enum values inside the declared range.
function decodeCanonical(structName, data) {
  const fields = STRUCT[structName];
  if (typeof data !== 'string' || !/^0x([0-9a-f]{2})*$/.test(data)) return { ok: false, why: 'not lowercase hex bytes' };
  const len = (data.length - 2) / 2;
  if (len !== 4 + 32 * fields.length) return { ok: false, why: `length ${len}` };
  if (data.slice(0, 10) !== typedSelector(structName)) return { ok: false, why: 'selector' };
  const value = {};
  for (let i = 0; i < fields.length; i += 1) {
    const [name, type, enumName] = fields[i];
    const w = data.slice(10 + 64 * i, 10 + 64 * (i + 1));
    if (type === 'bytes32') {
      value[name] = `0x${w}`;
    } else if (type === 'address') {
      if (!/^0{24}/.test(w)) return { ok: false, why: `dirty high bits in ${name}` };
      value[name] = `0x${w.slice(24)}`;
    } else {
      const n = BigInt(`0x${w}`);
      if (n >= LIMIT[type]) return { ok: false, why: `dirty high bits in ${name}` };
      if (enumName && n >= BigInt(ENUM[enumName].length)) return { ok: false, why: `${name} outside ${enumName}` };
      value[name] = n;
    }
  }
  return { ok: true, value };
}

// Normal form of a request: lowercase hex, enum fields as numbers, integers as decimal strings.
function normField(structName, field, v, where) {
  const spec = STRUCT[structName].find((f) => f[0] === field);
  if (!spec) throw new InputError(`${where}: ${field} is not a field of ${structName}`);
  const [, type, enumName] = spec;
  if (type === 'bytes32') return hexOf(v, 32, where);
  if (type === 'address') return hexOf(v, 20, where);
  const n = toBig(v, where);
  if (n >= LIMIT[type]) throw new InputError(`${where}: value does not fit ${type}`);
  if (enumName) {
    if (n >= BigInt(ENUM[enumName].length)) throw new InputError(`${where}: outside ${enumName}`);
    return Number(n);
  }
  return n.toString(10);
}

function normRequest(structName, req, where) {
  const out = {};
  for (const [field] of STRUCT[structName]) {
    if (req[field] === undefined) throw new InputError(`${where}.${field} is missing`);
    out[field] = normField(structName, field, req[field], `${where}.${field}`);
  }
  return out;
}

function requestText(structName, req) {
  return STRUCT[structName].map(([f]) => `${f}=${canon(req[f])}`).join(';');
}

// Build a request from a base request, change named fields, and re-derive its identifier.
function derive(structName, fx, base, changes) {
  const req = normRequest(structName, { ...base, ...changes }, `constructed ${structName}`);
  req[ID_FIELD[structName]] = ZERO32;
  req[ID_FIELD[structName]] = DERIVE_ID[structName](fx, req);
  return req;
}

function normReceipt(r, where) {
  const out = {};
  for (const [f, t] of RECEIPT_FIELDS) {
    if (r[f] === undefined) throw new InputError(`${where}.${f} is missing`);
    out[f] = t === 'bytes32' ? hexOf(r[f], 32, `${where}.${f}`) : t === 'address' ? hexOf(r[f], 20, `${where}.${f}`) : Number(toBig(r[f], `${where}.${f}`));
  }
  out.amount = toBig(r.amount, `${where}.amount`).toString(10);
  return out;
}

function normHoldingReceipt(r, where) {
  const out = {};
  for (const [f, t] of HOLDING_RECEIPT_FIELDS) {
    if (r[f] === undefined) throw new InputError(`${where}.${f} is missing`);
    out[f] = t === 'bytes32' ? hexOf(r[f], 32, `${where}.${f}`) : t === 'address' ? hexOf(r[f], 20, `${where}.${f}`) : toBig(r[f], `${where}.${f}`).toString(10);
  }
  out.operation = Number(out.operation);
  for (const f of STATE_FIELDS) out[f] = toBig(r[f], `${where}.${f}`).toString(10);
  out.receiptHash = hexOf(r.receiptHash, 32, `${where}.receiptHash`);
  return out;
}

function normFixture(f) {
  const deps = {};
  for (const kind of ENUM.BindingKind) {
    const key = kind.toLowerCase();
    const d = f.dependencies?.[key];
    if (!d) throw new InputError(`fixture.dependencies.${key} is missing`);
    const w = `fixture.dependencies.${key}`;
    if (typeof d.judgesHolders !== 'boolean') throw new InputError(`${w}.judgesHolders is not a bool`);
    deps[kind] = {
      dependency: hexOf(d.dependency, 20, `${w}.dependency`),
      runtimeCodeId: hexOf(d.runtimeCodeId, 32, `${w}.runtimeCodeId`),
      configurationDigest: hexOf(d.configurationDigest, 32, `${w}.configurationDigest`),
      schema: hexOf(d.schema, 32, `${w}.schema`),
      judgesHolders: d.judgesHolders,
      epoch: toBig(d.epoch, `${w}.epoch`).toString(10),
    };
  }
  return {
    endpoint: hexOf(f.endpoint, 20, 'fixture.endpoint'),
    chainId: toBig(f.chainId, 'fixture.chainId').toString(10),
    dependencies: deps,
    dependencyEpoch: toBig(f.dependencyEpoch, 'fixture.dependencyEpoch').toString(10),
    issuer: {
      authorityRef: hexOf(f.issuerAuthority?.authorityRef, 32, 'fixture.issuerAuthority.authorityRef'),
      account: hexOf(f.issuerAuthority?.account, 20, 'fixture.issuerAuthority.account'),
      epoch: toBig(f.issuerAuthority?.epoch, 'fixture.issuerAuthority.epoch').toString(10),
    },
    holderOtherAccount: hexOf(f.holderOtherAccount, 20, 'fixture.holderOtherAccount'),
    totalSupply: toBig(f.holdingState?.totalSupply, 'fixture.holdingState.totalSupply').toString(10),
    balances: Object.fromEntries(
      Object.entries(f.holdingState?.balances ?? {}).map(([a, v]) => [
        hexOf(a, 20, 'fixture.holdingState.balances key'),
        toBig(v, `fixture.holdingState.balances.${a}`).toString(10),
      ]),
    ),
  };
}

// ---------------------------------------------------------------------------
// Abstract endpoint. It follows shapeRules.order, shapeRules.<ACTION>, shapeRules.reversal,
// shapeRules.holding, and caseTransitions as transcribed. It holds only the state those
// rules read. It is a reading aid for the vectors, not an implementation of a token.
// ---------------------------------------------------------------------------

// The fixture states no block timestamp; every vector window is [0, 2^48 - 1].
const MODEL_TIMESTAMP = 1n << 32n;
const NO_OPAQUE = { assessmentEvidence: ZERO32, preState: ZERO32, postState: ZERO32 };

const accepted = (extra) => ({ ok: true, ...extra });
const invalid = (step, reasons) => ({
  ok: false,
  step,
  error: 'TrustInvalidCommand',
  reasons: [...new Set(reasons)].sort((a, b) => a - b),
});
const replay = (step, key) => ({ ok: false, step, error: 'TrustReplay', key });
const terminal = (caseId) => ({ ok: false, step: 9, error: 'TrustTerminal', caseId });
const unauthorized = (caller, authorityRef) => ({ ok: false, step: 5, error: 'TrustUnauthorized', caller, authorityRef });
const unspecified = (step, gaps) => ({ ok: false, step, error: 'unspecified', gaps });

// profileInterfaces.ITrustHolderJudgment and hashes.bindingHash.rule: judgesHolders is true
// only when judgesHolders() returned tags.HOLDER_JUDGMENT as an exact 32-byte return.
function judgesHoldersAtBind(response) {
  return !response.reverted && response.returnData === K.TAG.HOLDER_JUDGMENT;
}

class Endpoint {
  constructor(fx, options = {}) {
    this.fx = fx;
    this.timestamp = MODEL_TIMESTAMP;
    this.bindings = {};
    for (const kind of ENUM.BindingKind) {
      this.bindings[kind] = { ...fx.dependencies[kind], epoch: BigInt(fx.dependencies[kind].epoch) };
    }
    if (options.identityJudgesHolders !== undefined) this.bindings.IDENTITY.judgesHolders = options.identityJudgesHolders;
    this.dependencyEpoch = BigInt(fx.dependencyEpoch);
    this.refreshRoot();
    this.issuers = new Map([[fx.issuer.authorityRef, { account: fx.issuer.account, epoch: BigInt(fx.issuer.epoch) }]]);
    this.balances = new Map(Object.entries(fx.balances).map(([a, v]) => [a, BigInt(v)]));
    this.totalSupply = BigInt(fx.totalSupply);
    this.appliedCommands = new Set();
    this.nonceKeys = new Set();
    this.appliedOperations = new Set();
    this.holdingNonceKeys = new Set();
    this.cases = new Map();
    this.records = new Map();
    this.heads = new Map();
    this.frozen = new Map();
    this.restricted = new Map();
    this.consumedEntitlements = new Set();
  }

  bindingHashOf(kind) {
    const b = this.bindings[kind];
    return H.bindingHash({ ...b, kind: enumValue('BindingKind', kind) });
  }

  refreshRoot() {
    this.bindingHashes = Object.fromEntries(ENUM.BindingKind.map((k) => [k, this.bindingHashOf(k)]));
    this.root = H.dependencyRoot(this.bindingHashes);
  }

  // hashes.bindingHash.rule: a rebind of a kind advances that kind's epoch by one and the
  // endpoint dependencyEpoch by exactly one; the root changes.
  rebind(kind) {
    this.bindings[kind].epoch += 1n;
    this.dependencyEpoch += 1n;
    this.refreshRoot();
  }

  bal(a) {
    return this.balances.get(a) ?? 0n;
  }

  move(from, to, amount) {
    this.balances.set(from, this.bal(from) - amount);
    this.balances.set(to, this.bal(to) + amount);
  }

  frozenOf(a) {
    return this.frozen.get(a) ?? 0n;
  }

  restrictedOf(a) {
    return this.restricted.get(a) ?? false;
  }

  caseOf(caseId) {
    return this.cases.get(caseId) ?? { phase: 'NONE', family: 'NONE', head: ZERO32, generation: 0n, custody: null };
  }

  liveHead(family, subject) {
    return this.heads.get(`${family}:${subject}`) ?? null;
  }

  activeCustody() {
    return [...this.cases.values()].filter((c) => c.custody && c.custody.active).map((c) => c.custody);
  }

  // caseTransitions.crossCase: tokens held under a custody record are custody backing of
  // the custodian's balance.
  backingOf(a) {
    return this.activeCustody()
      .filter((c) => c.custodian === a)
      .reduce((t, c) => t + c.amount, 0n);
  }

  unencumbered(a) {
    return this.bal(a) - this.backingOf(a);
  }

  // shapeRules.holding.ordinaryCapacity.
  ordinaryCapacity(a) {
    const c = this.bal(a) - this.backingOf(a) - this.frozenOf(a);
    return c < 0n ? 0n : c;
  }

  windowOk(req) {
    const after = BigInt(req.validAfter);
    const before = BigInt(req.validBefore);
    return before !== 0n && after <= this.timestamp && this.timestamp <= before;
  }

  rootOk(req) {
    return req.dependencyRoot === this.root && BigInt(req.dependencyEpoch) === this.dependencyEpoch;
  }

  // ----- actions -----

  checkAction(req) {
    if (req.domain !== K.DOMAIN) return invalid(1, [1]);
    if (req.actionId !== H.actionId(this.fx, req)) return invalid(2, [2]);
    if (this.appliedCommands.has(req.actionId)) return replay(3, req.actionId);
    if (!this.windowOk(req)) return invalid(4, [3]);
    // Step 5 is not evaluated: the fixture does not model the command authority register.
    if (!this.rootOk(req)) return invalid(6, [5]);
    const nonceKey = H.nonceKey(req);
    if (this.nonceKeys.has(nonceKey)) return replay(7, nonceKey);
    if (req.provenanceCommitment === ZERO32 || req.subject === ZERO20 || req.caseId === ZERO32) return invalid(8, [6]);
    const kase = this.caseOf(req.caseId);
    if (kase.phase === 'TERMINAL') return terminal(req.caseId);
    const { reasons, path: route } = this.actionRules(req, kase);
    if (reasons.length) return invalid(10, reasons);
    return accepted({ path: route, nonceKey });
  }

  // Step 10 for an action: every failing field rule and state rule, because their order
  // is implementation-defined.
  actionRules(req, kase) {
    const kind = ENUM.ActionKind[req.action];
    const reasons = [];
    const amount = BigInt(req.amount);
    const shape = (holds) => {
      if (!holds) reasons.push(6);
    };
    let route = 'direct';
    // [settlement, proceeds, entitlement]: true when the field MUST be zero.
    const mustBeZero = {
      FREEZE: [true, true, true],
      RESTRICT: [true, true, true],
      SEIZE: [true, true, true],
      CONFISCATE: [true, true, true],
      LIQUIDATE: [false, false, true],
      RECOVER: [true, true, false],
    }[kind];
    shape((req.settlementCommitment === ZERO32) === mustBeZero[0]);
    shape((req.proceedsCommitment === ZERO32) === mustBeZero[1]);
    shape((req.entitlementCommitment === ZERO32) === mustBeZero[2]);
    if (kind === 'FREEZE') {
      shape(req.source === req.subject);
      shape(req.destination === ZERO20);
      shape(req.custodian === ZERO20);
      if (!(amount > this.frozenOf(req.subject))) reasons.push(12);
      if (kase.phase === 'OPEN' && kase.family !== 'FREEZE') {
        reasons.push(10); // CT-14 (RESTRICT case) or CT-16 (CUSTODY case)
      } else {
        // CT-1 (NONE, no live head), CT-2 (live head in this case), otherwise CT-3: the
        // subject's live FREEZE head belongs to another case, or the case is OPEN(FREEZE)
        // and the subject has no live FREEZE head in it.
        const head = this.liveHead('FREEZE', req.subject);
        const headHere = head !== null && this.records.get(head).caseId === req.caseId;
        if (!headHere && (head !== null || kase.phase === 'OPEN')) reasons.push(10);
      }
    } else if (kind === 'RESTRICT') {
      shape(req.source === req.subject);
      shape(req.destination === ZERO20);
      shape(req.custodian === ZERO20);
      shape(amount === 0n);
      if (kase.phase === 'OPEN' && kase.family !== 'RESTRICT') {
        reasons.push(10); // CT-14 (FREEZE case) or CT-16 (CUSTODY case)
      } else {
        // CT-6: the subject's live RESTRICT head belongs to this case (reason 13). CT-7: it
        // belongs to another case, or the case is OPEN(RESTRICT) and the subject has no live
        // RESTRICT head in it (reason 10). Otherwise CT-5.
        const head = this.liveHead('RESTRICT', req.subject);
        const headHere = head !== null && this.records.get(head).caseId === req.caseId;
        if (headHere) reasons.push(13);
        else if (head !== null || kase.phase === 'OPEN') reasons.push(10);
      }
    } else if (kind === 'SEIZE') {
      shape(req.source === req.subject);
      shape(req.custodian !== ZERO20);
      shape(req.destination === req.custodian);
      shape(amount > 0n);
      if (kase.phase === 'OPEN' && kase.family === 'CUSTODY') reasons.push(8); // CT-10
      else if (kase.phase === 'OPEN') reasons.push(10); // CT-14
      if (amount > 0n && this.unencumbered(req.subject) < amount) reasons.push(8);
    } else {
      // CONFISCATE, and LIQUIDATE and RECOVER by 'same: CONFISCATE'.
      shape(req.source !== ZERO20);
      shape(req.destination !== ZERO20 && req.destination !== req.source);
      shape(req.custodian === ZERO20);
      shape(amount > 0n);
      if (kase.phase === 'OPEN' && kase.family !== 'CUSTODY') {
        reasons.push(10); // CT-14
      } else if (kase.phase === 'OPEN') {
        route = 'custody disposition'; // CT-12
        const c = kase.custody;
        if (req.source !== c.custodian || req.subject !== c.priorHolder || amount !== c.amount) reasons.push(8);
      } else {
        // CT-13, direct path: source == subject (no code of its own, reason 6 by reasonBinding 6).
        shape(req.source === req.subject);
        if (amount > 0n && this.unencumbered(req.source) < amount) reasons.push(8);
      }
      if (kind === 'RECOVER' && req.entitlementCommitment !== ZERO32 && this.consumedEntitlements.has(req.entitlementCommitment)) {
        reasons.push(9);
      }
    }
    return { reasons, path: route };
  }

  applyAction(req, opaque, verdict) {
    const kind = ENUM.ActionKind[req.action];
    const id = req.actionId;
    const amount = BigInt(req.amount);
    const kase = this.caseOf(req.caseId);
    const generation = kase.generation + 1n;
    const record = {
      action: kind,
      lifecycle: 'APPLIED',
      subject: req.subject,
      source: req.source,
      destination: req.destination,
      custodian: req.custodian,
      amount,
      caseId: req.caseId,
      parent: null,
      priorAmount: 0n,
      priorFlag: false,
    };
    if (kind === 'FREEZE') {
      record.priorAmount = this.frozenOf(req.subject);
      record.parent = this.liveHead('FREEZE', req.subject);
      this.frozen.set(req.subject, amount);
      this.heads.set(`FREEZE:${req.subject}`, id);
      this.cases.set(req.caseId, { phase: 'OPEN', family: 'FREEZE', head: id, generation, custody: null });
    } else if (kind === 'RESTRICT') {
      record.priorFlag = this.restrictedOf(req.subject);
      this.restricted.set(req.subject, true);
      this.heads.set(`RESTRICT:${req.subject}`, id);
      this.cases.set(req.caseId, { phase: 'OPEN', family: 'RESTRICT', head: id, generation, custody: null });
    } else if (kind === 'SEIZE') {
      // CT-9: move amount from the subject to the custodian and open a custody record naming
      // the custodian, the subject as declared prior holder, and the encumbered amount.
      this.move(req.subject, req.custodian, amount);
      const custody = { actionId: id, custodian: req.custodian, priorHolder: req.subject, amount, active: true };
      this.cases.set(req.caseId, { phase: 'OPEN', family: 'CUSTODY', head: id, generation, custody });
    } else if (verdict.path === 'custody disposition') {
      this.move(req.source, req.destination, amount);
      this.cases.set(req.caseId, {
        ...kase,
        phase: 'TERMINAL',
        head: ZERO32,
        generation,
        custody: { ...kase.custody, active: false },
      });
    } else {
      this.move(req.source, req.destination, amount);
      this.cases.set(req.caseId, { phase: 'TERMINAL', family: 'DISPOSITION', head: ZERO32, generation, custody: null });
    }
    if (kind === 'RECOVER') this.consumedEntitlements.add(req.entitlementCommitment);
    this.records.set(id, record);
    this.appliedCommands.add(id);
    this.nonceKeys.add(verdict.nonceKey);
    // hashes.receiptHash.rule, field sourcing for an action receipt.
    let externalCommitment = ZERO32;
    if (kind === 'LIQUIDATE') externalCommitment = H.liquidateExternal(req);
    if (kind === 'RECOVER') externalCommitment = req.entitlementCommitment;
    const receipt = {
      receiptKind: enumValue('ReceiptKind', 'ACTION'),
      commandId: id,
      commandKind: req.action,
      parentCommandId: ZERO32,
      subject: req.subject,
      source: req.source,
      destination: req.destination,
      amount: req.amount,
      caseId: req.caseId,
      authorityRef: req.authorityRef,
      dependencyRoot: req.dependencyRoot,
      provenanceCommitment: req.provenanceCommitment,
      assessmentEvidence: opaque.assessmentEvidence,
      preState: opaque.preState,
      postState: opaque.postState,
      externalCommitment,
    };
    return { receipt, record };
  }

  submitAction(req, opaque = NO_OPAQUE) {
    const verdict = this.checkAction(req);
    return verdict.ok ? { ...verdict, ...this.applyAction(req, opaque, verdict) } : verdict;
  }

  // ----- reversals -----

  checkReversal(req) {
    const kind = ENUM.ReversalKind[req.reversal];
    if (req.domain !== K.DOMAIN) return invalid(1, [1]);
    if (req.reversalId !== H.reversalId(this.fx, req)) return invalid(2, [2]);
    if (this.appliedCommands.has(req.reversalId)) return replay(3, req.reversalId);
    if (!this.windowOk(req)) return invalid(4, [3]);
    // Step 5 is not evaluated: the fixture does not model the command authority register.
    if (!this.rootOk(req)) return invalid(6, [5]);
    const nonceKey = H.nonceKey(req);
    if (this.nonceKeys.has(nonceKey)) return replay(7, nonceKey);
    const overlayReversal = kind === 'UNFREEZE' || kind === 'UNRESTRICT';
    if (req.provenanceCommitment === ZERO32 || (overlayReversal && req.destination !== ZERO20)) return invalid(8, [6]);
    const record = this.records.get(req.actionId) ?? null;
    if (record && this.caseOf(record.caseId).phase === 'TERMINAL') return terminal(record.caseId);
    // Step 10 for a reversal, in its stated order.
    if (!record || record.lifecycle !== 'APPLIED') return invalid(10, [11]);
    if (PAIRS_WITH[kind] !== record.action) return invalid(10, [7]);
    if (kind === 'RELEASE') {
      const c = this.caseOf(record.caseId).custody;
      if (!c || !c.active || c.actionId !== req.actionId) return invalid(10, [11]);
      if (c.custodian !== record.custodian || c.priorHolder !== record.subject || c.amount !== record.amount) return invalid(10, [8]);
      if (
        req.destination !== ZERO20 &&
        (req.destination === c.custodian || req.destination === c.priorHolder || !this.bindings.IDENTITY.judgesHolders)
      ) {
        return invalid(10, [6]);
      }
    } else if (this.liveHead(kind === 'UNFREEZE' ? 'FREEZE' : 'RESTRICT', record.subject) !== req.actionId) {
      return invalid(10, [11]);
    }
    return accepted({ nonceKey, record });
  }

  applyReversal(req, opaque, verdict) {
    const kind = ENUM.ReversalKind[req.reversal];
    const record = verdict.record;
    const kase = this.caseOf(record.caseId);
    const generation = kase.generation + 1n;
    let source = record.subject;
    let destination = record.subject;
    if (kind === 'UNFREEZE') {
      // CT-4: restore the prior target, pop the head; OPEN when the parent belongs to this case.
      this.frozen.set(record.subject, record.priorAmount);
      if (record.parent !== null) this.heads.set(`FREEZE:${record.subject}`, record.parent);
      else this.heads.delete(`FREEZE:${record.subject}`);
      const staysOpen = record.parent !== null && this.records.get(record.parent).caseId === record.caseId;
      this.cases.set(record.caseId, {
        ...kase,
        phase: staysOpen ? 'OPEN' : 'TERMINAL',
        head: staysOpen ? record.parent : ZERO32,
        generation,
      });
    } else if (kind === 'UNRESTRICT') {
      // CT-8: restore the prior flag, pop the head, TERMINAL.
      this.restricted.set(record.subject, record.priorFlag);
      this.heads.delete(`RESTRICT:${record.subject}`);
      this.cases.set(record.caseId, { ...kase, phase: 'TERMINAL', head: ZERO32, generation });
    } else {
      // CT-11: return the encumbered amount to the effective destination, close custody.
      const c = kase.custody;
      source = c.custodian;
      destination = req.destination !== ZERO20 ? req.destination : c.priorHolder;
      this.move(c.custodian, destination, c.amount);
      this.cases.set(record.caseId, { ...kase, phase: 'TERMINAL', head: ZERO32, generation, custody: { ...c, active: false } });
    }
    record.lifecycle = 'REVERSED';
    this.appliedCommands.add(req.reversalId);
    this.nonceKeys.add(verdict.nonceKey);
    // hashes.receiptHash.rule, field sourcing for a reversal receipt.
    const receipt = {
      receiptKind: enumValue('ReceiptKind', 'REVERSAL'),
      commandId: req.reversalId,
      commandKind: req.reversal,
      parentCommandId: req.actionId,
      subject: record.subject,
      source,
      destination,
      amount: record.amount.toString(10),
      caseId: record.caseId,
      authorityRef: req.authorityRef,
      dependencyRoot: this.root,
      provenanceCommitment: req.provenanceCommitment,
      assessmentEvidence: opaque.assessmentEvidence,
      preState: opaque.preState,
      postState: opaque.postState,
      externalCommitment: ZERO32,
    };
    return { receipt };
  }

  submitReversal(req, opaque = NO_OPAQUE) {
    const verdict = this.checkReversal(req);
    return verdict.ok ? { ...verdict, ...this.applyReversal(req, opaque, verdict) } : verdict;
  }

  // ----- holding operations -----

  checkHolding(req, caller) {
    const kind = ENUM.HoldingKind[req.operation];
    if (req.domain !== K.DOMAIN) return invalid(1, [1]);
    if (req.operationId !== H.operationId(this.fx, req)) return invalid(2, [2]);
    if (this.appliedOperations.has(req.operationId)) return replay(3, req.operationId);
    if (!this.windowOk(req)) return invalid(4, [3]);
    const issuer = this.issuers.get(req.authorityRef);
    if (!issuer) return unspecified(5, ['the fixture issuer register has no entry for this authorityRef']);
    if (BigInt(req.authorityEpoch) !== issuer.epoch) return invalid(5, [4]);
    if (caller !== issuer.account) return unauthorized(caller, req.authorityRef);
    if (!this.rootOk(req)) return invalid(6, [5]);
    const holdingNonceKey = H.holdingNonceKey(req);
    if (this.holdingNonceKeys.has(holdingNonceKey)) return replay(7, holdingNonceKey);
    // Step 8: field and role rules (reason 6).
    const amount = BigInt(req.amount);
    let fieldsOk = req.referenceCommitment !== ZERO32 && req.account !== ZERO20 && amount > 0n;
    if (kind === 'ISSUE' || kind === 'REDEEM') {
      fieldsOk = fieldsOk && req.counterparty === ZERO20;
    } else {
      const barred = new Set([this.fx.endpoint, ...this.activeCustody().map((c) => c.custodian)]);
      fieldsOk =
        fieldsOk &&
        req.counterparty !== ZERO20 &&
        req.counterparty !== req.account &&
        !barred.has(req.account) &&
        !barred.has(req.counterparty) &&
        this.bindings.IDENTITY.judgesHolders;
    }
    if (!fieldsOk) return invalid(8, [6]);
    // Step 9: every failing state rule, because their order is implementation-defined.
    const reasons = [];
    const encumbered = (a) =>
      this.restrictedOf(a) || this.liveHead('FREEZE', a) !== null || this.liveHead('RESTRICT', a) !== null || this.frozenOf(a) !== 0n;
    if (kind === 'ISSUE') {
      if (this.restrictedOf(req.account)) reasons.push(14);
      if (this.totalSupply + amount > MAX_UINT256) reasons.push(15);
    } else if (kind === 'REDEEM') {
      if (this.restrictedOf(req.account)) reasons.push(14);
      if (amount > this.ordinaryCapacity(req.account)) reasons.push(15);
    } else {
      if (encumbered(req.account) || this.backingOf(req.account) !== 0n) reasons.push(14);
      if (encumbered(req.counterparty)) reasons.push(14);
      if (this.bal(req.account) < amount) reasons.push(15);
    }
    if (reasons.length) return invalid(9, reasons);
    return accepted({ holdingNonceKey });
  }

  applyHolding(req, opaque, verdict) {
    const kind = ENUM.HoldingKind[req.operation];
    const amount = BigInt(req.amount);
    const a = req.account;
    const c = req.counterparty;
    const before = { account: this.bal(a), counterparty: c === ZERO20 ? 0n : this.bal(c), supply: this.totalSupply };
    let moved = amount;
    if (kind === 'ISSUE') {
      this.balances.set(a, this.bal(a) + amount);
      this.totalSupply += amount;
    } else if (kind === 'REDEEM') {
      this.balances.set(a, this.bal(a) - amount);
      this.totalSupply -= amount;
    } else {
      moved = this.bal(a); // shapeRules.holding.REKEY.effect: the whole balance moves
      this.move(a, c, moved);
    }
    const state = {
      accountBalanceBefore: before.account.toString(10),
      accountBalanceAfter: this.bal(a).toString(10),
      counterpartyBalanceBefore: before.counterparty.toString(10),
      counterpartyBalanceAfter: (c === ZERO20 ? 0n : this.bal(c)).toString(10),
      totalSupplyBefore: before.supply.toString(10),
      totalSupplyAfter: this.totalSupply.toString(10),
    };
    this.appliedOperations.add(req.operationId);
    this.holdingNonceKeys.add(verdict.holdingNonceKey);
    const receipt = {
      operationId: req.operationId,
      operation: req.operation,
      account: a,
      counterparty: c,
      amount: moved.toString(10),
      referenceCommitment: req.referenceCommitment,
      authorityRef: req.authorityRef,
      dependencyRoot: this.root,
      assessmentEvidence: kind === 'REDEEM' ? ZERO32 : opaque.assessmentEvidence,
      stateCommitment: H.stateCommitment(state),
      ...state,
    };
    receipt.receiptHash = H.holdingReceiptHash(receipt);
    return { receipt };
  }

  submitHolding(req, caller, opaque = NO_OPAQUE) {
    const verdict = this.checkHolding(req, caller);
    return verdict.ok ? { ...verdict, ...this.applyHolding(req, opaque, verdict) } : verdict;
  }
}

function describe(o) {
  if (o.ok) return 'accepted';
  switch (o.error) {
    case 'TrustInvalidCommand':
      return `TrustInvalidCommand reason ${o.reasons.join(' or ')}`;
    case 'TrustReplay':
      return `TrustReplay key ${o.key}`;
    case 'TrustTerminal':
      return `TrustTerminal caseId ${o.caseId}`;
    case 'TrustUnauthorized':
      return `TrustUnauthorized caller ${o.caller} authorityRef ${o.authorityRef}`;
    default:
      return `${o.error}: ${(o.gaps ?? []).join('; ')}`;
  }
}

// ---------------------------------------------------------------------------
// Assertions
// ---------------------------------------------------------------------------

function show(v) {
  const c = canon(v);
  if (/^0x[0-9a-f]+$/.test(c) && c.length > 2 + 2 * 64) return { bytes: (c.length - 2) / 2, keccak256: keccakHex(c) };
  return c;
}

class Unit {
  constructor(kind, id) {
    this.kind = kind;
    this.id = id;
    this.assertions = [];
    this.encodings = 0;
    this.encodingDisagreements = [];
    this.constructed = [];
    this.notes = [];
  }

  recordEncoding(label, agree) {
    this.encodings += 1;
    if (!agree) this.encodingDisagreements.push(label);
  }

  eq(check, expected, computed, info) {
    const pass = canon(expected) === canon(computed);
    const entry = pass ? { check, value: show(computed) } : { check, expected: show(expected), computed: show(computed) };
    if (info !== undefined) entry.info = info;
    entry.pass = pass;
    this.assertions.push(entry);
    return pass;
  }

  ok(check, holds, info) {
    const entry = { check };
    if (info !== undefined) entry.info = info;
    entry.pass = Boolean(holds);
    this.assertions.push(entry);
    return entry.pass;
  }

  // Compare a model outcome with an expected outcome text; record the first failing step.
  outcome(check, expectedText, o) {
    return this.eq(check, expectedText, describe(o), o.ok ? undefined : { firstFailingStep: o.step });
  }

  construct(label, structName, base, req, changes) {
    this.constructed.push({
      label,
      base,
      changes: Object.fromEntries(Object.entries(changes).map(([k, v]) => [k, canon(v)])),
      [ID_FIELD[structName]]: req[ID_FIELD[structName]],
    });
    return req;
  }

  finish() {
    if (this.encodings > 0) {
      this.ok(
        `the hand-written encoder and the ethers ABI coder give the same bytes for all ${this.encodings} encodings made for this vector`,
        this.encodingDisagreements.length === 0,
        this.encodingDisagreements.length ? { disagreements: this.encodingDisagreements } : undefined,
      );
    }
  }

  result() {
    const failed = this.assertions.filter((a) => !a.pass).length;
    const out = { id: this.id, verdict: failed === 0 ? 'PASS' : 'FAIL', assertions: this.assertions };
    if (this.constructed.length) out.constructedInputs = this.constructed;
    if (this.notes.length) out.notes = this.notes;
    return out;
  }
}

const UNITS = [];

function runUnit(kind, id, fn) {
  const u = new Unit(kind, id);
  SINK = u;
  try {
    fn(u);
  } catch (e) {
    if (e instanceof UsageError) throw e;
    u.ok(`evaluation completed without error (${e instanceof InputError ? e.message : String(e && e.message)})`, false);
  }
  SINK = null;
  u.finish();
  UNITS.push(u);
  return u;
}

function opaqueOf(receiptLike) {
  return {
    assessmentEvidence: hexOf(receiptLike.assessmentEvidence, 32, 'assessmentEvidence'),
    preState: receiptLike.preState === undefined ? ZERO32 : hexOf(receiptLike.preState, 32, 'preState'),
    postState: receiptLike.postState === undefined ? ZERO32 : hexOf(receiptLike.postState, 32, 'postState'),
  };
}

function sortedKeys(o) {
  return Object.keys(o ?? {}).sort().join(',');
}

function fieldNames(structName) {
  return STRUCT[structName].map((f) => f[0]);
}

// ---------------------------------------------------------------------------
// Positive vectors
// ---------------------------------------------------------------------------

function evalConstants(u, V) {
  const C = V.constants ?? {};
  u.eq('kernelVersion of the vector file equals domain.standardVersion', DEF.standardVersion, V.kernelVersion);
  u.eq('candidateStatus equals status.assurance of the definition', DEF.assurance, V.candidateStatus);
  u.eq(`domain = keccak256("${DEF.domainString}")`, C.domain, K.DOMAIN);
  u.eq('dependencyRootTag = keccak256 of the tags.DEPENDENCY_ROOT string', C.dependencyRootTag, K.TAG.DEPENDENCY_ROOT);
  u.eq('tags lists exactly the five tags of the definition', Object.keys(DEF.tagStrings).sort().join(','), sortedKeys(C.tags));
  for (const [tag, text] of Object.entries(DEF.tagStrings)) {
    u.eq(`tags.${tag} = keccak256("${text}")`, C.tags?.[tag], K.TAG[tag]);
  }
  const kernelSigs = KERNEL_FUNCTIONS.map(([n, p]) => signatureOf(n, p));
  u.eq('selectors lists exactly the nine kernel functions', [...kernelSigs].sort().join(' '), Object.keys(C.selectors ?? {}).sort().join(' '));
  for (const sig of kernelSigs) u.eq(`selector of ${sig}`, C.selectors?.[sig], selectorOf(sig));
  const kernelId = interfaceIdOf(KERNEL_FUNCTIONS);
  u.eq('kernelInterfaceId = XOR of the nine kernel selectors', C.kernelInterfaceId, kernelId);
  u.ok('the kernel interface identifier is not 0xffffffff', kernelId !== '0xffffffff');
  u.eq('profileInterfaceIds lists exactly the four profile interfaces', Object.keys(PROFILE_INTERFACES).sort().join(','), sortedKeys(C.profileInterfaceIds));
  u.eq('profileSelectors lists exactly the four profile interfaces', Object.keys(PROFILE_INTERFACES).sort().join(','), sortedKeys(C.profileSelectors));
  for (const [iface, fns] of Object.entries(PROFILE_INTERFACES)) {
    const sigs = fns.map(([n, p]) => signatureOf(n, p));
    u.eq(`profileSelectors.${iface} lists exactly its functions`, [...sigs].sort().join(' '), Object.keys(C.profileSelectors?.[iface] ?? {}).sort().join(' '));
    for (const sig of sigs) u.eq(`selector of ${iface} ${sig}`, C.profileSelectors?.[iface]?.[sig], selectorOf(sig));
    u.eq(`profileInterfaceIds.${iface} = XOR of its selectors`, C.profileInterfaceIds?.[iface], interfaceIdOf(fns));
  }
  u.eq('profileIds lists exactly the three profiles', Object.keys(DEF.profileStrings).sort().join(','), sortedKeys(C.profileIds));
  for (const [p, text] of Object.entries(DEF.profileStrings)) u.eq(`profileIds.${p} = keccak256("${text}")`, C.profileIds?.[p], K.PROFILE[p]);
  const lengths = [
    ['ActionRequest', 'actionCalldataLength'],
    ['ReversalRequest', 'reversalCalldataLength'],
    ['HoldingRequest', 'holdingCalldataLength'],
  ];
  for (const [s, key] of lengths) {
    const n = STRUCT[s].length;
    u.eq(`${key} = 4 + 32 x ${n} words of ${s}`, C[key], 4 + 32 * n);
    u.eq(`${s} transcription has the ${DEF.statedWords[s]} words the definition states`, DEF.statedWords[s], n);
    u.eq(`${s} calldata length is the ${DEF.statedCalldata[s]} bytes the definition states`, DEF.statedCalldata[s], 4 + 32 * n);
  }
  u.eq('receiptHash preimage has the 17 words the definition states', DEF.statedWords.receiptHash, 1 + RECEIPT_FIELDS.length);
  u.eq('holdingReceiptHash preimage has the 12 words the definition states', DEF.statedWords.holdingReceiptHash, 2 + HOLDING_RECEIPT_FIELDS.length);
}

function evalFixture(u, V, fx) {
  const f = V.fixture;
  const ep = new Endpoint(fx);
  for (const kind of ENUM.BindingKind) {
    const key = kind.toLowerCase();
    u.eq(
      `bindingHashes.${key} = keccak256(domain, kind ${enumValue('BindingKind', kind)}, dependency, runtimeCodeId, configurationDigest, schema, judgesHolders, epoch)`,
      f.bindingHashes?.[key],
      ep.bindingHashes[kind],
    );
    u.eq(`dependencies.${key}.epoch is 1, the first bind of its kind`, '1', fx.dependencies[kind].epoch);
    if (kind !== 'IDENTITY') {
      u.eq(`dependencies.${key}.judgesHolders is false (true only for an IDENTITY binding)`, false, fx.dependencies[kind].judgesHolders);
    }
  }
  u.eq('dependencies.identity.judgesHolders is true (the fixture names an IDENTITY binding that judges holders)', true, fx.dependencies.IDENTITY.judgesHolders);
  u.eq('bindingHashes names exactly the four binding kinds', ENUM.BindingKind.map((k) => k.toLowerCase()).sort().join(','), sortedKeys(f.bindingHashes));
  u.eq('dependencyRoot = keccak256(domain, tags.DEPENDENCY_ROOT, the four bindings in BindingKind order)', f.dependencyRoot, ep.root);
  u.eq('dependencyEpoch is 1 (the endpoint epoch starts at 1)', '1', fx.dependencyEpoch);
  const nk = f.nonceKeyExample ?? {};
  u.eq(
    'nonceKeyExample.nonceKey = keccak256(domain, authorityRef, authorityEpoch, nonce)',
    nk.nonceKey,
    H.nonceKey({ authorityRef: hexOf(nk.authorityRef, 32, 'nonceKeyExample.authorityRef'), authorityEpoch: nk.authorityEpoch, nonce: nk.nonce }),
  );
  const hk = f.holdingNonceKeyExample ?? {};
  u.eq(
    'holdingNonceKeyExample.holdingNonceKey = keccak256(domain, tags.HOLDING_NONCE, authorityRef, authorityEpoch, nonce)',
    hk.holdingNonceKey,
    H.holdingNonceKey({ authorityRef: hexOf(hk.authorityRef, 32, 'holdingNonceKeyExample.authorityRef'), authorityEpoch: hk.authorityEpoch, nonce: hk.nonce }),
  );
  u.eq('holdingNonceKeyExample names the issuer authority of the fixture', fx.issuer.authorityRef, hk.authorityRef);
  u.ok('holderOtherAccount is nonzero and differs from the endpoint', fx.holderOtherAccount !== ZERO20 && fx.holderOtherAccount !== fx.endpoint);
  const epochs = [...(V.actions ?? []), ...(V.reversals ?? [])].map((x) => {
    const want = x.path === 'custody disposition' ? DEF.custodyDispositionAuthorityEpoch : DEF.commandAuthorityEpoch;
    return `${x.id}:${canon(x.request?.authorityEpoch) === want ? 'as stated' : `epoch ${canon(x.request?.authorityEpoch)}`}`;
  });
  u.eq(
    'command authority epochs are 1, and 3 for the custody disposition, as the definition vectors.scenarios states',
    epochs.map((e) => `${e.split(':')[0]}:as stated`).join(' '),
    epochs.join(' '),
  );
}

function checkFieldSet(u, structName, req) {
  u.eq(`request fields are exactly the ${structName} fields`, [...fieldNames(structName)].sort().join(','), sortedKeys(req));
}

function checkCalldata(u, structName, vec, req, expectedLength) {
  u.eq(`calldata = selector of ${TYPED_FUNCTION[structName]} followed by the hand encoding of the request`, vec.calldata, calldataOf(structName, req));
  u.eq('calldata length equals the length in constants', expectedLength, byteLength(vec.calldata));
  const dec = decodeCanonical(structName, vec.calldata);
  u.ok(
    'calldata is in canonical form and decodes to the request',
    dec.ok && requestText(structName, dec.value) === requestText(structName, req),
    dec.ok ? undefined : { reason: dec.why },
  );
}

function checkPublishedReceipt(u, receiptInput, receiptHash) {
  u.eq('receiptInput fields are the 16 Receipt preimage fields', RECEIPT_FIELDS.map((f) => f[0]).sort().join(','), sortedKeys(receiptInput));
  const r = normReceipt(receiptInput, 'receiptInput');
  const kind = ENUM.ReceiptKind[r.receiptKind];
  const valid =
    (kind === 'ACTION' && r.commandKind < ENUM.ActionKind.length) || (kind === 'REVERSAL' && r.commandKind < ENUM.ReversalKind.length);
  u.ok('receiptKind is not NONE and the receiptKind and commandKind combination is valid', valid);
  u.eq('receiptHash = keccak256 of the 17-word preimage of the published receiptInput', receiptHash, H.receiptHash(r));
  return r;
}

function compareDerivedReceipt(u, published, derived) {
  for (const [f] of RECEIPT_FIELDS) {
    if (PROFILE_DEFINED_RECEIPT_FIELDS.includes(f)) continue;
    u.eq(`receipt field ${f} derived from the request under hashes.receiptHash field sourcing`, published[f], derived[f]);
  }
}

function evalAction(u, vec, V, fx, ctx) {
  checkFieldSet(u, 'ActionRequest', vec.request);
  const req = normRequest('ActionRequest', vec.request, `${vec.id}.request`);
  u.eq('action names the request enum value', vec.action, ENUM.ActionKind[req.action]);
  const actionId = H.actionId(fx, req);
  u.eq('actionId = keccak256(domain, endpoint, chainId, request with actionId zeroed)', vec.actionId, actionId);
  u.eq('request.actionId equals the derived actionId', req.actionId, actionId);
  u.eq('commandHash = keccak256(domain, endpoint, chainId, completed request)', vec.commandHash, H.commandHash(fx, req));
  checkCalldata(u, 'ActionRequest', vec, req, V.constants.actionCalldataLength);
  const published = checkPublishedReceipt(u, vec.receiptInput, vec.receiptHash);
  const ep = new Endpoint(fx);
  if (vec.path === 'custody disposition') {
    const seize = ctx.actionList.find((a) => a.action === 'SEIZE' && a.req.caseId === req.caseId);
    if (!u.ok('a SEIZE vector with the same caseId opens the custody case', Boolean(seize))) return;
    u.outcome(`setup: ${seize.id} accepted first`, 'accepted', ep.submitAction(seize.req, seize.opaque));
  }
  const out = ep.submitAction(req, opaqueOf(published));
  u.outcome('accepted in its scenario under shapeRules.order, the field rules, and the case transitions', 'accepted', out);
  if (!out.ok) return;
  if (DISPOSITIONS.includes(vec.action)) u.eq('path of the disposition', vec.path, out.path);
  compareDerivedReceipt(u, published, out.receipt);
  u.eq('receiptHash derived from the request (profile-defined fields from the vector)', vec.receiptHash, H.receiptHash(out.receipt));
}

function evalReversal(u, vec, V, fx, ctx) {
  checkFieldSet(u, 'ReversalRequest', vec.request);
  const req = normRequest('ReversalRequest', vec.request, `${vec.id}.request`);
  u.eq('reversal names the request enum value', vec.reversal, ENUM.ReversalKind[req.reversal]);
  const reversalId = H.reversalId(fx, req);
  u.eq('reversalId = keccak256(domain, endpoint, chainId, request with reversalId zeroed)', vec.reversalId, reversalId);
  u.eq('request.reversalId equals the derived reversalId', req.reversalId, reversalId);
  u.eq('reversalHash = keccak256(domain, endpoint, chainId, completed request)', vec.reversalHash, H.reversalHash(fx, req));
  checkCalldata(u, 'ReversalRequest', vec, req, V.constants.reversalCalldataLength);
  const published = checkPublishedReceipt(u, vec.receiptInput, vec.receiptHash);
  const target = ctx.actions.get(vec.reverses);
  if (!u.ok('reverses names an action vector', Boolean(target))) return;
  u.eq('request.actionId is the actionId of the reversed action vector', target.req.actionId, req.actionId);
  const ep = new Endpoint(fx);
  u.outcome(`setup: ${target.id} accepted first`, 'accepted', ep.submitAction(target.req, target.opaque));
  const out = ep.submitReversal(req, opaqueOf(published));
  u.outcome('accepted in its scenario under shapeRules.order and shapeRules.reversal', 'accepted', out);
  if (!out.ok) return;
  compareDerivedReceipt(u, published, out.receipt);
  u.eq('receiptHash derived from the request and the reversed action record (profile-defined fields from the vector)', vec.receiptHash, H.receiptHash(out.receipt));
  if (req.destination !== ZERO20) {
    u.eq('the nonzero RELEASE destination is the fixture account named as another account of the holder', fx.holderOtherAccount, req.destination);
  }
}

function evalHolding(u, vec, V, fx) {
  checkFieldSet(u, 'HoldingRequest', vec.request);
  const req = normRequest('HoldingRequest', vec.request, `${vec.id}.request`);
  const kind = ENUM.HoldingKind[req.operation];
  u.eq('operation names the request enum value', vec.operation, kind);
  const operationId = H.operationId(fx, req);
  u.eq('operationId = keccak256(domain, tags.HOLDING_OPERATION, endpoint, chainId, request with operationId zeroed)', vec.operationId, operationId);
  u.eq('request.operationId equals the derived operationId', req.operationId, operationId);
  u.eq('holdingHash = keccak256(domain, tags.HOLDING_OPERATION, endpoint, chainId, completed request)', vec.holdingHash, H.holdingHash(fx, req));
  checkCalldata(u, 'HoldingRequest', vec, req, V.constants.holdingCalldataLength);
  u.eq('receipt fields are the HoldingReceipt fields', [...HOLDING_RECEIPT_ALL].sort().join(','), sortedKeys(vec.receipt));
  const r = normHoldingReceipt(vec.receipt, `${vec.id}.receipt`);
  const sc = H.stateCommitment(r);
  u.eq('receipt.stateCommitment = keccak256(domain, the six balance fields of the receipt)', r.stateCommitment, sc);
  u.eq('stateCommitment equals the recomputed state commitment', vec.stateCommitment, sc);
  const rh = H.holdingReceiptHash(r);
  u.eq('receipt.receiptHash = keccak256 of the 12-word holding receipt preimage', r.receiptHash, rh);
  u.eq('receiptHash equals the recomputed holding receipt hash', vec.receiptHash, rh);
  if (req.counterparty === ZERO20) {
    u.ok('both counterparty balances are zero when counterparty is zero', r.counterpartyBalanceBefore === '0' && r.counterpartyBalanceAfter === '0');
  }
  if (kind === 'REDEEM') u.eq('assessmentEvidence is zero for REDEEM', ZERO32, r.assessmentEvidence);
  const ep = new Endpoint(fx);
  const out = ep.submitHolding(req, fx.issuer.account, opaqueOf(r));
  u.outcome('accepted against fixture.holdingState with the registered issuer account as caller, under shapeRules.holding', 'accepted', out);
  if (!out.ok) return;
  for (const f of HOLDING_RECEIPT_ALL) {
    if (f === 'assessmentEvidence' && kind !== 'REDEEM') continue;
    u.eq(`receipt field ${f} derived from the request and fixture.holdingState`, r[f], out.receipt[f]);
  }
  if (kind === 'REKEY') {
    u.ok('REKEY moves the whole balance, larger than the request amount as the vector scenarios state', BigInt(out.receipt.amount) > BigInt(req.amount));
  }
}

function evalSeparation(u, s, fx, ctx) {
  const base = ctx.holdings.get(s.base);
  if (!u.ok('base names a holding vector', Boolean(base))) return;
  const hreq = normRequest('HoldingRequest', s.holdingRequest, 'holdingIdentifierSeparation.holdingRequest');
  const rreq = normRequest('ReversalRequest', s.reversalRequest, 'holdingIdentifierSeparation.reversalRequest');
  u.eq('holdingRequest is the base request with operationId zeroed', requestText('HoldingRequest', { ...base.req, operationId: ZERO32 }), requestText('HoldingRequest', hreq));
  const operationId = H.operationId(fx, hreq);
  u.eq('operationId re-derived from holdingRequest', s.operationId, operationId);
  u.eq('operationId equals the operationId of the base vector', base.req.operationId, operationId);
  u.eq('reversal request domain is the holding request domain', hreq.domain, rreq.domain);
  u.eq('reversal request identifier is zero', ZERO32, rreq.reversalId);
  u.eq('reversal request third word (actionId) is the holding operation code', `0x${BigInt(hreq.operation).toString(16).padStart(64, '0')}`, rreq.actionId);
  for (const f of ['dependencyRoot', 'dependencyEpoch', 'authorityRef', 'authorityEpoch', 'nonce', 'validAfter', 'validBefore']) {
    u.eq(`reversal request ${f} is the holding request ${f}`, hreq[f], rreq[f]);
  }
  const reversalId = H.reversalId(fx, rreq);
  u.eq('reversalId re-derived from reversalRequest', s.reversalId, reversalId);
  u.ok('the two derived identifiers differ', reversalId !== operationId);
  const hw = encode(PREIMAGE.operationId(fx, hreq), 'operationId preimage').words;
  const rw = encode(PREIMAGE.reversalId(fx, rreq), 'reversalId preimage').words;
  const m = /holding identifier preimage has (\d+) words and the reversal identifier preimage (\d+)/.exec(s.rule ?? '');
  if (u.ok('rule states the two preimage lengths', Boolean(m))) {
    u.eq('holding identifier preimage length in words, as the rule states', m[1], hw.length);
    u.eq('reversal identifier preimage length in words, as the rule states', m[2], rw.length);
  }
  u.eq('holdingPreimageSecondWord is the second word of the operationId preimage (tags.HOLDING_OPERATION)', s.holdingPreimageSecondWord, `0x${hw[1]}`);
  u.eq('reversalPreimageSecondWord is the second word of the reversalId preimage (the endpoint address)', s.reversalPreimageSecondWord, `0x${rw[1]}`);
  const hr = encode([STRUCT_ITEM('HoldingRequest', hreq)], 'holding request encoding').words;
  const rr = encode([STRUCT_ITEM('ReversalRequest', rreq)], 'reversal request encoding').words;
  let shared = 0;
  while (shared < Math.min(hr.length, rr.length) && hr[shared] === rr[shared]) shared += 1;
  u.eq('sharedLeadingWords: leading equal words of the two request encodings with zero identifiers', s.sharedLeadingWords, shared);
  const items = PREIMAGE.operationId(fx, hreq);
  const untagged = hashItems([items[0], ...items.slice(2)], 'operationId preimage without the tag word');
  u.eq('untaggedOperationDerivation: the operationId preimage with the tag word removed', s.untaggedOperationDerivation, untagged);
  u.ok('the tag changes the derivation: the untagged value differs from operationId', untagged !== operationId);
}

// ---------------------------------------------------------------------------
// Negative vectors. Each states its outcome in prose; the error name and reason are
// parsed from that prose and compared with the model's first failing step for requests
// constructed from the vector requests (named fields changed, identifier re-derived).
// ---------------------------------------------------------------------------

const OTHER_CASE = `0x${'0c'.repeat(32)}`; // a caseId that no vector uses

function parseExpected(text) {
  const t = String(text ?? '');
  const out = { text: t };
  let m;
  if ((m = /^TrustInvalidCommand reason (\d+)/.exec(t))) {
    out.error = 'TrustInvalidCommand';
    out.reason = Number(m[1]);
  } else if (/^TrustTerminal\b/.test(t)) out.error = 'TrustTerminal';
  else if (/^TrustReplay\b/.test(t)) out.error = 'TrustReplay';
  else if (/^TrustUnauthorized\b/.test(t)) out.error = 'TrustUnauthorized';
  else if (/^different receiptHash\b/.test(t)) out.error = 'different receiptHash';
  if ((m = /except (\w+), which the \w+ rule rejects first with reason (\d+)/.exec(t))) {
    out.exception = { field: m[1], reason: Number(m[2]) };
  }
  if ((m = /with the (\w+) or the (\w+)/.exec(t))) out.keys = [m[1], m[2]];
  if ((m = /fails the role rule first, with reason (\d+)/.exec(t))) out.roleFirst = { reason: Number(m[1]) };
  out.distinct = /yields a different derived identifier/.test(t);
  out.stutter = /full-state stutter/.test(t);
  return out;
}

function expectedText(exp, specifics = {}) {
  switch (exp.error) {
    case 'TrustInvalidCommand':
      return `TrustInvalidCommand reason ${specifics.reason ?? exp.reason}`;
    case 'TrustReplay':
      return `TrustReplay key ${specifics.key}`;
    case 'TrustTerminal':
      return `TrustTerminal caseId ${specifics.caseId}`;
    case 'TrustUnauthorized':
      return `TrustUnauthorized caller ${specifics.caller} authorityRef ${specifics.authorityRef}`;
    default:
      return `unparsed expectation: ${exp.text}`;
  }
}

function parsed(u, n) {
  const exp = parseExpected(n.expected);
  u.ok('the expected outcome is parsed from the vector text', exp.error !== undefined, { expected: exp.text });
  return exp;
}

function make(u, ctx, label, structName, baseId, changes) {
  const req = derive(structName, ctx.fx, ctx.req(structName, baseId), changes);
  return u.construct(label, structName, baseId, req, changes);
}

// Run the listed commands from the initial fixture state; each must be accepted.
function setup(u, ctx, steps, options) {
  const ep = new Endpoint(ctx.fx, options);
  for (const [label, kind, req] of steps) {
    let o;
    if (kind === 'action') o = ep.submitAction(req);
    else if (kind === 'reversal') o = ep.submitReversal(req);
    else o = ep.submitHolding(req, ctx.fx.issuer.account);
    u.outcome(`setup: ${label} accepted`, 'accepted', o);
  }
  return ep;
}

const CHECKER = {
  ActionRequest: (ep, req) => ep.checkAction(req),
  ReversalRequest: (ep, req) => ep.checkReversal(req),
  HoldingRequest: (ep, req, ctx) => ep.checkHolding(req, ctx.fx.issuer.account),
};

const NEGATIVE = {
  'NEG-WRONG-DOMAIN': (u, n, ctx) => {
    const exp = parsed(u, n);
    const wrong = keccakUtf8('ERC-TRUST/v2');
    u.ok('the constructed domain keccak256("ERC-TRUST/v2") differs from the kernel domain', wrong !== K.DOMAIN);
    const cases = [
      ['ActionRequest', 'ACTION-FREEZE', []],
      ['ReversalRequest', 'REVERSAL-UNFREEZE', [['ACTION-FREEZE', 'action', ctx.A('ACTION-FREEZE')]]],
      ['HoldingRequest', 'HOLDING-ISSUE', []],
    ];
    for (const [s, baseId, pre] of cases) {
      const kept = { ...ctx.req(s, baseId), domain: wrong };
      const rederived = make(u, ctx, `${baseId} with the wrong domain and a re-derived identifier`, s, baseId, { domain: wrong });
      u.outcome(`${baseId} with request.domain changed and its identifier kept`, expectedText(exp), CHECKER[s](setup(u, ctx, pre), kept, ctx));
      u.outcome(`${baseId} with request.domain changed and its identifier re-derived`, expectedText(exp), CHECKER[s](setup(u, ctx, pre), rederived, ctx));
    }
  },

  'NEG-FIELD-BINDING': (u, n, ctx) => {
    const exp = parsed(u, n);
    u.ok('the vector states the domain exception and that every derived identifier differs', exp.exception?.field === 'domain' && exp.distinct);
    for (const [key, id] of Object.entries(DEF.fieldBindingBases)) {
      u.eq(`${key} is the request that the definition vectors.negativeFieldBinding names`, id, n[key]);
    }
    const lists = [
      ['ActionRequest', n.base, n.mutatedDerivedActionIds, 'derivedActionId'],
      ['ReversalRequest', n.reversalBase, n.mutatedDerivedReversalIds, 'derivedReversalId'],
      ['HoldingRequest', n.holdingBase, n.mutatedDerivedOperationIds, 'derivedOperationId'],
    ];
    for (const [s, baseId, list, key] of lists) {
      const base = ctx.req(s, baseId);
      const idField = ID_FIELD[s];
      const entries = Array.isArray(list) ? list : [];
      u.eq(
        `${baseId}: the mutations cover every ${s} field except ${idField}, once each`,
        fieldNames(s).filter((f) => f !== idField).sort().join(','),
        entries.map((m) => m.field).sort().join(','),
      );
      const seen = new Set([base[idField]]);
      let distinct = true;
      for (const m of entries) {
        const where = `${baseId}.${m.field}`;
        u.eq(`${where}: originalValue is the base request value`, canon(base[m.field]), canon(normField(s, m.field, m.originalValue, `${where}.originalValue`)));
        const mutated = { ...base, [m.field]: normField(s, m.field, m.mutatedValue, `${where}.mutatedValue`) };
        u.ok(`${where}: mutatedValue differs from originalValue`, canon(mutated[m.field]) !== canon(base[m.field]));
        const derived = DERIVE_ID[s](ctx.fx, mutated);
        u.eq(`${where}: ${key} re-derived with ${idField} zeroed`, m[key], derived);
        if (seen.has(derived)) distinct = false;
        seen.add(derived);
        const reason = m.field === exp.exception?.field ? exp.exception.reason : exp.reason;
        u.outcome(`${where}: mutated after the identifier was derived`, expectedText(exp, { reason }), CHECKER[s](new Endpoint(ctx.fx), mutated, ctx));
      }
      u.ok(`${baseId}: every mutation yields a different derived identifier, different from the base identifier`, distinct && entries.length > 0);
    }
  },

  'NEG-STALE-DEPENDENCY': (u, n, ctx) => {
    const exp = parsed(u, n);
    for (const kind of ENUM.BindingKind) {
      const ep = setup(u, ctx, [['ACTION-FREEZE', 'action', ctx.A('ACTION-FREEZE')]]);
      const root = ep.root;
      const epoch = ep.dependencyEpoch;
      ep.rebind(kind);
      u.ok(`a ${kind} rebind changes the root and advances dependencyEpoch by exactly one`, ep.root !== root && ep.dependencyEpoch === epoch + 1n);
      u.outcome(`REVERSAL-UNFREEZE built before the ${kind} rebind`, expectedText(exp), ep.checkReversal(ctx.R('REVERSAL-UNFREEZE')));
      u.outcome(`ACTION-SEIZE built before the ${kind} rebind`, expectedText(exp), ep.checkAction(ctx.A('ACTION-SEIZE')));
      u.outcome(`HOLDING-ISSUE built before the ${kind} rebind`, expectedText(exp), ep.checkHolding(ctx.Hd('HOLDING-ISSUE'), ctx.fx.issuer.account));
    }
  },

  'NEG-CASE-CONFLICT': (u, n, ctx) => {
    const exp = parsed(u, n);
    const freeze = ctx.A('ACTION-FREEZE');
    const restrict = ctx.A('ACTION-RESTRICT');
    const freeze2 = make(u, ctx, 'FREEZE of the same subject in another case, above the current target', 'ActionRequest', 'ACTION-FREEZE', {
      caseId: OTHER_CASE,
      amount: '124',
      nonce: '1001',
    });
    const restrict2 = make(u, ctx, 'RESTRICT of the same subject in another case', 'ActionRequest', 'ACTION-RESTRICT', { caseId: OTHER_CASE, nonce: '1002' });
    const confiscate = make(u, ctx, 'CONFISCATE in the open FREEZE case', 'ActionRequest', 'ACTION-CONFISCATE', { caseId: freeze.caseId, nonce: '1003' });
    const liquidate = make(u, ctx, 'LIQUIDATE in the open RESTRICT case', 'ActionRequest', 'ACTION-LIQUIDATE', { caseId: restrict.caseId, nonce: '1004' });
    const onFreeze = [['ACTION-FREEZE', 'action', freeze]];
    const onRestrict = [['ACTION-RESTRICT', 'action', restrict]];
    u.outcome("FREEZE while the subject's live FREEZE head belongs to a different open case (CT-3)", expectedText(exp), setup(u, ctx, onFreeze).checkAction(freeze2));
    u.outcome("RESTRICT while the subject's live RESTRICT head belongs to a different open case (CT-7)", expectedText(exp), setup(u, ctx, onRestrict).checkAction(restrict2));
    u.outcome('a disposition against an open FREEZE case (CT-14)', expectedText(exp), setup(u, ctx, onFreeze).checkAction(confiscate));
    u.outcome('a disposition against an open RESTRICT case (CT-14)', expectedText(exp), setup(u, ctx, onRestrict).checkAction(liquidate));
    // Clauses of the current case table that the vector mutation does not list: their model
    // outcomes are recorded next to what the definition states, and are not counted.
    const other = ctx.fx.holderOtherAccount;
    const unlisted = [
      [
        'a FREEZE on another subject inside the open FREEZE case',
        'CT-3',
        'TrustInvalidCommand reason 10',
        onFreeze,
        make(u, ctx, 'FREEZE of another subject in the open FREEZE case', 'ActionRequest', 'ACTION-FREEZE', { subject: other, source: other, amount: '1', nonce: '1031' }),
      ],
      [
        'a RESTRICT on another subject inside the open RESTRICT case',
        'CT-7',
        'TrustInvalidCommand reason 10',
        onRestrict,
        make(u, ctx, 'RESTRICT of another subject in the open RESTRICT case', 'ActionRequest', 'ACTION-RESTRICT', { subject: other, source: other, nonce: '1032' }),
      ],
      [
        'a second RESTRICT on the same subject in its own case',
        'CT-6',
        'TrustInvalidCommand reason 13',
        onRestrict,
        make(u, ctx, 'second RESTRICT of the same subject in its own case', 'ActionRequest', 'ACTION-RESTRICT', { nonce: '1033' }),
      ],
    ];
    for (const [clause, rule, definitionStates, pre, req] of unlisted) {
      const ep = new Endpoint(ctx.fx);
      const setupOutcomes = pre.map(([, , r]) => describe(ep.submitAction(r)));
      const o = ep.checkAction(req);
      u.notes.push({
        clause,
        rule,
        counted: false,
        setup: setupOutcomes.join('; '),
        definitionStates,
        modelOutcome: describe(o),
        firstFailingStep: o.ok ? null : o.step,
      });
    }
  },

  'NEG-TERMINAL': (u, n, ctx) => {
    const exp = parsed(u, n);
    const confiscate = ctx.A('ACTION-CONFISCATE');
    const seize = ctx.A('ACTION-SEIZE');
    const freeze = ctx.A('ACTION-FREEZE');
    const restrict = ctx.A('ACTION-RESTRICT');
    const custodyConfiscate = ctx.A('ACTION-CONFISCATE-CUSTODY');
    const release = ctx.R('REVERSAL-RELEASE');
    const liquidate = make(u, ctx, 'LIQUIDATE in the case that a direct CONFISCATE closed', 'ActionRequest', 'ACTION-LIQUIDATE', {
      caseId: confiscate.caseId,
      nonce: '1011',
    });
    const freeze3 = make(u, ctx, 'FREEZE in the case that UNFREEZE closed', 'ActionRequest', 'ACTION-FREEZE', { amount: '200', nonce: '1012' });
    const restrict3 = make(u, ctx, 'RESTRICT in the case that UNRESTRICT closed', 'ActionRequest', 'ACTION-RESTRICT', { nonce: '1013' });
    u.outcome(
      'an action against the TERMINAL case of a direct disposition (CT-13, then CT-15)',
      expectedText(exp, { caseId: confiscate.caseId }),
      setup(u, ctx, [['ACTION-CONFISCATE', 'action', confiscate]]).checkAction(liquidate),
    );
    const released = [
      ['ACTION-SEIZE', 'action', seize],
      ['REVERSAL-RELEASE', 'reversal', release],
    ];
    u.outcome(
      'a reversal whose referenced action is in a TERMINAL case: REVERSAL-RELEASE-DESTINATION after REVERSAL-RELEASE (CT-11, then CT-15)',
      expectedText(exp, { caseId: seize.caseId }),
      setup(u, ctx, released).checkReversal(ctx.R('REVERSAL-RELEASE-DESTINATION')),
    );
    u.outcome(
      'FREEZE in the case that UNFREEZE of its only head closed (CT-4, then CT-15)',
      expectedText(exp, { caseId: freeze.caseId }),
      setup(u, ctx, [
        ['ACTION-FREEZE', 'action', freeze],
        ['REVERSAL-UNFREEZE', 'reversal', ctx.R('REVERSAL-UNFREEZE')],
      ]).checkAction(freeze3),
    );
    u.outcome(
      'RESTRICT in the case that UNRESTRICT closed (CT-8, then CT-15)',
      expectedText(exp, { caseId: restrict.caseId }),
      setup(u, ctx, [
        ['ACTION-RESTRICT', 'action', restrict],
        ['REVERSAL-UNRESTRICT', 'reversal', ctx.R('REVERSAL-UNRESTRICT')],
      ]).checkAction(restrict3),
    );
    u.outcome(
      'ACTION-CONFISCATE-CUSTODY after REVERSAL-RELEASE (the vector scenarios call the two closings of the SEIZE case mutually exclusive)',
      expectedText(exp, { caseId: seize.caseId }),
      setup(u, ctx, released).checkAction(custodyConfiscate),
    );
    u.outcome(
      'REVERSAL-RELEASE after ACTION-CONFISCATE-CUSTODY (the vector scenarios call the two closings of the SEIZE case mutually exclusive)',
      expectedText(exp, { caseId: seize.caseId }),
      setup(u, ctx, [
        ['ACTION-SEIZE', 'action', seize],
        ['ACTION-CONFISCATE-CUSTODY', 'action', custodyConfiscate],
      ]).checkReversal(release),
    );
  },

  'NEG-REPLAY': (u, n, ctx) => {
    const exp = parsed(u, n);
    const freeze = ctx.A('ACTION-FREEZE');
    const confiscate = ctx.A('ACTION-CONFISCATE');
    const unfreeze = ctx.R('REVERSAL-UNFREEZE');
    const reuse = { nonce: freeze.nonce, authorityEpoch: freeze.authorityEpoch };
    const seizeReuse = make(u, ctx, 'SEIZE reusing the nonce tuple of ACTION-FREEZE', 'ActionRequest', 'ACTION-SEIZE', reuse);
    const unfreezeReuse = make(u, ctx, 'UNFREEZE reusing the nonce tuple of ACTION-FREEZE', 'ReversalRequest', 'REVERSAL-UNFREEZE', reuse);
    const key = H.nonceKey(freeze);
    const onFreeze = [['ACTION-FREEZE', 'action', freeze]];
    u.outcome('ACTION-FREEZE submitted again (key: the actionId)', expectedText(exp, { key: freeze.actionId }), setup(u, ctx, onFreeze).checkAction(freeze));
    u.outcome('another action reusing the nonce tuple of an applied action (key: the nonceKey)', expectedText(exp, { key }), setup(u, ctx, onFreeze).checkAction(seizeReuse));
    u.outcome('a reversal reusing the nonce tuple of an applied action (key: the nonceKey)', expectedText(exp, { key }), setup(u, ctx, onFreeze).checkReversal(unfreezeReuse));
    u.eq('the reported nonceKey is fixture.nonceKeyExample.nonceKey', ctx.V.fixture?.nonceKeyExample?.nonceKey, key);
    u.outcome(
      'REVERSAL-UNFREEZE submitted again after it closed its case: the replay is reported before the TERMINAL case',
      expectedText(exp, { key: unfreeze.reversalId }),
      setup(u, ctx, [...onFreeze, ['REVERSAL-UNFREEZE', 'reversal', unfreeze]]).checkReversal(unfreeze),
    );
    u.outcome(
      'ACTION-CONFISCATE submitted again after it closed its case: the replay is reported before the TERMINAL case',
      expectedText(exp, { key: confiscate.actionId }),
      setup(u, ctx, [['ACTION-CONFISCATE', 'action', confiscate]]).checkAction(confiscate),
    );
  },

  'NEG-RECEIPT-KIND': (u, n, ctx) => {
    const exp = parsed(u, n);
    u.eq('the vector expects a different receipt hash', 'different receiptHash', exp.error);
    const ex = n.example ?? {};
    const rv = ctx.reversalList.find((r) => r.receiptHash === canon(ex.reversalReceiptHash));
    if (!u.ok('example.reversalReceiptHash is the receiptHash of a reversal vector', Boolean(rv), rv ? { vector: rv.id } : undefined)) return;
    const r = normReceipt(rv.receiptInput, `${rv.id}.receiptInput`);
    u.eq('the reversal receipt hash recomputed from its receiptInput', ex.reversalReceiptHash, H.receiptHash(r));
    const asAction = H.receiptHash({ ...r, receiptKind: enumValue('ReceiptKind', 'ACTION') });
    u.eq('sameFieldsWithActionKind: the same fields with receiptKind ACTION', ex.sameFieldsWithActionKind, asAction);
    u.ok('the two receipt hashes differ', asAction !== canon(ex.reversalReceiptHash));
  },

  'NEG-DESTINATION-SHAPE': (u, n, ctx) => {
    const exp = parsed(u, n);
    const other = ctx.fx.holderOtherAccount;
    const seize = ctx.A('ACTION-SEIZE');
    const unfreeze = make(u, ctx, 'UNFREEZE with a nonzero destination', 'ReversalRequest', 'REVERSAL-UNFREEZE', { destination: other });
    const unrestrict = make(u, ctx, 'UNRESTRICT with a nonzero destination', 'ReversalRequest', 'REVERSAL-UNRESTRICT', { destination: other });
    const toCustodian = make(u, ctx, 'RELEASE to the custodian', 'ReversalRequest', 'REVERSAL-RELEASE-DESTINATION', { destination: seize.custodian });
    const toHolder = make(u, ctx, 'RELEASE to the declared prior holder', 'ReversalRequest', 'REVERSAL-RELEASE-DESTINATION', { destination: seize.subject });
    const onSeize = [['ACTION-SEIZE', 'action', seize]];
    u.outcome('UNFREEZE with a nonzero destination', expectedText(exp), setup(u, ctx, [['ACTION-FREEZE', 'action', ctx.A('ACTION-FREEZE')]]).checkReversal(unfreeze));
    u.outcome('UNRESTRICT with a nonzero destination', expectedText(exp), setup(u, ctx, [['ACTION-RESTRICT', 'action', ctx.A('ACTION-RESTRICT')]]).checkReversal(unrestrict));
    u.outcome('RELEASE whose nonzero destination is the custodian', expectedText(exp), setup(u, ctx, onSeize).checkReversal(toCustodian));
    u.outcome('RELEASE whose nonzero destination is the declared prior holder', expectedText(exp), setup(u, ctx, onSeize).checkReversal(toHolder));
  },

  'NEG-HOLDER-JUDGMENT': (u, n, ctx) => {
    const exp = parsed(u, n);
    const tag = K.TAG.HOLDER_JUDGMENT;
    const responses = [
      ['has no judgesHolders() and no fallback, so the call reverts', { reverted: true, returnData: '0x' }],
      ['has no judgesHolders() and a fallback that returns no data', { reverted: false, returnData: '0x' }],
      ['reverts on judgesHolders() even with the tag as revert data', { reverted: true, returnData: tag }],
      ['returns 32 zero bytes', { reverted: false, returnData: ZERO32 }],
      ['returns the domain constant', { reverted: false, returnData: K.DOMAIN }],
      ['returns the tag followed by 32 more bytes', { reverted: false, returnData: `${tag}${'00'.repeat(32)}` }],
    ];
    for (const [label, response] of responses) {
      u.eq(`judgesHolders read at bind is false when the IDENTITY dependency ${label}`, false, judgesHoldersAtBind(response));
    }
    u.eq('judgesHolders read at bind is true for an exact 32-byte return of tags.HOLDER_JUDGMENT', true, judgesHoldersAtBind({ reverted: false, returnData: tag }));
    const judging = new Endpoint(ctx.fx);
    const plain = new Endpoint(ctx.fx, { identityJudgesHolders: false });
    u.ok(
      'judgesHolders is committed: the IDENTITY binding hash and the root change when it is false',
      plain.bindingHashes.IDENTITY !== judging.bindingHashes.IDENTITY && plain.root !== judging.root,
    );
    const root = plain.root;
    const seize = make(u, ctx, 'SEIZE built against the root of an IDENTITY binding that does not judge holders', 'ActionRequest', 'ACTION-SEIZE', {
      dependencyRoot: root,
    });
    const releaseTo = make(u, ctx, 'RELEASE with the holder account destination, for that SEIZE and root', 'ReversalRequest', 'REVERSAL-RELEASE-DESTINATION', {
      dependencyRoot: root,
      actionId: seize.actionId,
    });
    const release = make(u, ctx, 'RELEASE with a zero destination, for that SEIZE and root', 'ReversalRequest', 'REVERSAL-RELEASE', {
      dependencyRoot: root,
      actionId: seize.actionId,
    });
    const rekey = make(u, ctx, 'REKEY built against that root', 'HoldingRequest', 'HOLDING-REKEY', { dependencyRoot: root });
    const options = { identityJudgesHolders: false };
    const ep = setup(u, ctx, [['the rebuilt SEIZE', 'action', seize]], options);
    u.outcome('a RELEASE with a nonzero destination when the IDENTITY binding does not judge holders', expectedText(exp), ep.checkReversal(releaseTo));
    u.outcome('control: a RELEASE with a zero destination on the same endpoint', 'accepted', ep.checkReversal(release));
    u.outcome('a REKEY when the IDENTITY binding does not judge holders', expectedText(exp), new Endpoint(ctx.fx, options).checkHolding(rekey, ctx.fx.issuer.account));
  },

  'NEG-HOLDING-ROLE': (u, n, ctx) => {
    const exp = parsed(u, n);
    const fx = ctx.fx;
    const rekey = ctx.Hd('HOLDING-REKEY');
    const seize = ctx.A('ACTION-SEIZE');
    const onSeize = [['ACTION-SEIZE', 'action', seize]];
    const cases = [
      ['a REKEY from the endpoint', { account: fx.endpoint }, []],
      ['a REKEY to the endpoint', { counterparty: fx.endpoint }, []],
      ['a REKEY from the custodian of an active custody record', { account: seize.custodian, amount: seize.amount }, onSeize],
      ['a REKEY to the custodian of an active custody record', { counterparty: seize.custodian }, onSeize],
      ['a REKEY to the same wallet', { counterparty: rekey.account }, []],
    ];
    for (const [label, changes, pre] of cases) {
      const req = make(u, ctx, label, 'HoldingRequest', 'HOLDING-REKEY', changes);
      u.outcome(label, expectedText(exp), setup(u, ctx, pre).checkHolding(req, fx.issuer.account));
    }
  },

  'NEG-HOLDING-REPLAY': (u, n, ctx) => {
    const exp = parsed(u, n);
    u.ok('the vector names the operationId and the holdingNonceKey as the reported keys', Boolean(exp.keys?.includes('operationId') && exp.keys?.includes('holdingNonceKey')));
    const fx = ctx.fx;
    const rekey = ctx.Hd('HOLDING-REKEY');
    const issue = make(u, ctx, 'ISSUE reusing the holding nonce tuple of HOLDING-REKEY', 'HoldingRequest', 'HOLDING-ISSUE', {
      nonce: rekey.nonce,
      authorityEpoch: rekey.authorityEpoch,
    });
    const key = H.holdingNonceKey(rekey);
    const onRekey = [['HOLDING-REKEY', 'holding', rekey]];
    u.outcome('HOLDING-REKEY submitted again (key: the operationId)', expectedText(exp, { key: rekey.operationId }), setup(u, ctx, onRekey).checkHolding(rekey, fx.issuer.account));
    u.outcome('another holding request reusing the holding nonce tuple (key: the holdingNonceKey)', expectedText(exp, { key }), setup(u, ctx, onRekey).checkHolding(issue, fx.issuer.account));
    const ex = n.example ?? {};
    u.eq('example.holdingNonceKey is the reported key', ex.holdingNonceKey, key);
    u.eq(
      'example.holdingNonceKey = keccak256(domain, tags.HOLDING_NONCE, authorityRef, authorityEpoch, nonce) of the example',
      ex.holdingNonceKey,
      H.holdingNonceKey({ authorityRef: hexOf(ex.authorityRef, 32, 'example.authorityRef'), authorityEpoch: ex.authorityEpoch, nonce: ex.nonce }),
    );
    u.ok('holding nonces and command nonces are kept apart: the command nonceKey of the same tuple differs', H.nonceKey(rekey) !== key);
  },

  'NEG-ISSUER-AUTHORITY': (u, n, ctx) => {
    const exp = parsed(u, n);
    const fx = ctx.fx;
    const issue = ctx.Hd('HOLDING-ISSUE');
    u.outcome('control: the registered issuer account submits HOLDING-ISSUE', 'accepted', new Endpoint(fx).checkHolding(issue, fx.issuer.account));
    const callers = [
      ['the subject account of the command vectors', ctx.A('ACTION-FREEZE').subject],
      ['the custodian account of the SEIZE vector', ctx.A('ACTION-SEIZE').custodian],
    ];
    for (const [label, caller] of callers) {
      u.outcome(
        `${label} submits HOLDING-ISSUE`,
        expectedText(exp, { caller, authorityRef: issue.authorityRef }),
        new Endpoint(fx).checkHolding(issue, caller),
      );
    }
  },

  'NEG-HOLDING-TARGET': (u, n, ctx) => {
    const exp = parsed(u, n);
    const fx = ctx.fx;
    const freeze = ctx.A('ACTION-FREEZE');
    const restrict = ctx.A('ACTION-RESTRICT');
    const seize = ctx.A('ACTION-SEIZE');
    const rekey = ctx.Hd('HOLDING-REKEY');
    const other = rekey.counterparty;
    const issueTo = make(u, ctx, 'ISSUE to the restricted subject', 'HoldingRequest', 'HOLDING-ISSUE', { account: restrict.subject });
    const restrictOther = make(u, ctx, 'RESTRICT of the REKEY counterparty', 'ActionRequest', 'ACTION-RESTRICT', { subject: other, source: other, nonce: '1021' });
    const freezeOther = make(u, ctx, 'FREEZE of the REKEY counterparty', 'ActionRequest', 'ACTION-FREEZE', {
      subject: other,
      source: other,
      amount: '1',
      nonce: '1022',
    });
    const onRestrict = [['ACTION-RESTRICT', 'action', restrict]];
    const cases = [
      ['an ISSUE to a restricted account', onRestrict, issueTo],
      ['a REDEEM from a restricted account', onRestrict, ctx.Hd('HOLDING-REDEEM')],
      ['a REKEY from a wallet with a restriction and a live RESTRICT head', onRestrict, rekey],
      ['a REKEY from a wallet with a frozen target and a live FREEZE head', [['ACTION-FREEZE', 'action', freeze]], rekey],
      ['a REKEY to a wallet with a restriction and a live RESTRICT head', [['RESTRICT of the counterparty', 'action', restrictOther]], rekey],
      ['a REKEY to a wallet with a frozen target and a live FREEZE head', [['FREEZE of the counterparty', 'action', freezeOther]], rekey],
    ];
    for (const [label, pre, req] of cases) {
      u.outcome(label, expectedText(exp), setup(u, ctx, pre).checkHolding(req, fx.issuer.account));
    }
    // Custody backing is held by the custodian (caseTransitions.crossCase), and the vector
    // states that such a wallet fails the role rule first.
    u.ok('the vector states the outcome for a wallet that holds custody backing as a custodian', exp.roleFirst !== undefined);
    const fromCustodian = make(u, ctx, 'REKEY from the custodian that holds custody backing', 'HoldingRequest', 'HOLDING-REKEY', {
      account: seize.custodian,
      amount: seize.amount,
    });
    u.outcome(
      'a REKEY from a wallet with custody backing, held as the custodian of an active custody record: the role rule fails first',
      expectedText(exp, { reason: exp.roleFirst?.reason }),
      setup(u, ctx, [['ACTION-SEIZE', 'action', seize]]).checkHolding(fromCustodian, fx.issuer.account),
    );
  },

  'NEG-HOLDING-AMOUNT': (u, n, ctx) => {
    const exp = parsed(u, n);
    const fx = ctx.fx;
    const freeze = ctx.A('ACTION-FREEZE');
    const seize = ctx.A('ACTION-SEIZE');
    const balanceOf = (a) => BigInt(fx.balances[a] ?? '0');
    const redeemAccount = ctx.Hd('HOLDING-REDEEM').account;
    const rekeyAccount = ctx.Hd('HOLDING-REKEY').account;
    const capacity = balanceOf(redeemAccount) - (freeze.subject === redeemAccount ? BigInt(freeze.amount) : 0n);
    const supply = BigInt(fx.totalSupply);
    const onFreeze = [['ACTION-FREEZE', 'action', freeze]];
    const cases = [
      ['a REDEEM one above the balance of its account', 'HOLDING-REDEEM', { amount: (balanceOf(redeemAccount) + 1n).toString() }, [], false],
      ['a REDEEM one above the ordinary capacity that a frozen target leaves', 'HOLDING-REDEEM', { amount: (capacity + 1n).toString() }, onFreeze, false],
      ['control: a REDEEM of exactly the ordinary capacity that a frozen target leaves', 'HOLDING-REDEEM', { amount: capacity.toString() }, onFreeze, true],
      ['a REDEEM from a custodian whose whole balance is custody backing', 'HOLDING-REDEEM', { account: seize.custodian, amount: '1' }, [['ACTION-SEIZE', 'action', seize]], false],
      ['an ISSUE that would take the total supply to 2^256', 'HOLDING-ISSUE', { amount: ((1n << 256n) - supply).toString() }, [], false],
      ['control: an ISSUE that takes the total supply to exactly 2^256 - 1', 'HOLDING-ISSUE', { amount: (MAX_UINT256 - supply).toString() }, [], true],
      ['a REKEY whose wallet holds one less than amount', 'HOLDING-REKEY', { amount: (balanceOf(rekeyAccount) + 1n).toString() }, [], false],
      ['control: a REKEY whose wallet holds exactly amount', 'HOLDING-REKEY', { amount: balanceOf(rekeyAccount).toString() }, [], true],
    ];
    for (const [label, baseId, changes, pre, control] of cases) {
      const req = make(u, ctx, label, 'HoldingRequest', baseId, changes);
      u.outcome(label, control ? 'accepted' : expectedText(exp), setup(u, ctx, pre).checkHolding(req, fx.issuer.account));
    }
  },
};

// ---------------------------------------------------------------------------
// Findings, claims not evaluable from the vectors, and method
// ---------------------------------------------------------------------------

// No finding is open under the current definition; resolved ones are listed below.
const FINDINGS = [];

// Items of earlier runs that the current definition resolves. anchor is a JSON pointer into
// spec/erc-trust-kernel-v3.json; vectorAnchor, when present, is a JSON pointer into the
// vector file and is computed from the file at run time.
const CUSTODY_BACKING_ANCHOR = '/caseTransitions/crossCase/3';
const PRIOR_HOLDER_ANCHOR = '/caseTransitions/rules/8/effect';

function vectorPointer(V, id, field) {
  const i = (V.negative ?? []).findIndex((n) => n.id === id);
  return i < 0 ? null : `/negative/${i}/${field}`;
}

function resolvedFindings(V) {
  const targetExpected = vectorPointer(V, 'NEG-HOLDING-TARGET', 'expected');
  return [
    {
      id: 'rekey-custody-backing-clause-unreachable',
      from: 'findings',
      anchor: CUSTODY_BACKING_ANCHOR,
      vectorAnchor: targetExpected,
      observation:
        'NEG-HOLDING-TARGET listed a REKEY from a wallet with custody backing under reason 14, while the REKEY role rule (reason 6, step 8) runs before the state rules (step 9) and the definition did not say which account carries custody backing.',
      resolution:
        "caseTransitions.crossCase now states that tokens held under a custody record are custody backing of the custodian's balance, so a wallet with custody backing is the custodian of an active custody record, and NEG-HOLDING-TARGET now states that such a wallet fails the role rule first with reason 6. The clause is evaluated and counted. The clause 'custody backing 0' of shapeRules.holding.REKEY.state remains and can fail only together with the role rule, which the vector now states.",
    },
    {
      id: 'declared-prior-holder-undefined',
      from: 'findings',
      anchor: PRIOR_HOLDER_ANCHOR,
      observation: "The term 'declared prior holder' was used in six places of the definition without a sentence that defines it.",
      resolution:
        'CT-9 now moves the amount from the subject to the custodian and opens a custody record naming the custodian, the subject as declared prior holder, and the encumbered amount; this is the reading the earlier run used, and REVERSAL-RELEASE and ACTION-CONFISCATE-CUSTODY are evaluated under it.',
    },
    {
      id: 'a REKEY from a wallet with custody backing',
      from: 'notEvaluable',
      anchor: CUSTODY_BACKING_ANCHOR,
      vectorAnchor: targetExpected,
      observation: 'The clause was not counted because the definition did not say which account carries custody backing.',
      resolution:
        'Now evaluable: the definition places custody backing with the custodian, and the vector states the reason 6 outcome. NEG-HOLDING-TARGET evaluates the clause and counts it.',
    },
    {
      id: 'freeze-in-an-open-freeze-case-for-another-subject',
      from: 'findings',
      anchor: '/caseTransitions/rules/2/guard',
      relatedAnchors: ['/caseTransitions/rules/2/from', '/caseTransitions/rules/5/guard', '/caseTransitions/rules/6/guard', '/caseTransitions/rules/6/from'],
      observation:
        'No case transition rule matched a FREEZE whose subject had no live FREEZE head in an OPEN(FREEZE) case, and CT-6 rejected every RESTRICT in an OPEN(RESTRICT) case with reason 13 while shapeRules.RESTRICT.state stated the requirement for the subject.',
      resolution:
        "CT-3 now rejects with reason 10 a FREEZE when the subject's live FREEZE head belongs to another case or the case is OPEN(FREEZE) and the subject has no live FREEZE head in it; CT-6 now applies only when the subject's live RESTRICT head belongs to this case, and CT-7 rejects with reason 10 the same two situations for RESTRICT. Every FREEZE and RESTRICT now matches exactly one rule. The model follows the new table; results.negative NEG-CASE-CONFLICT notes record its outcomes for these clauses, not counted, because the vector mutation does not list them.",
    },
    {
      id: 'command-authority-checks-unordered',
      from: 'findings',
      anchor: '/shapeRules/order',
      observation: "shapeRules.order step 5 read 'authority epoch (reason 4) and registered account (TrustUnauthorized)' without an order between the two checks.",
      resolution:
        "Step 5 now reads 'authority epoch (reason 4), then the registered account (TrustUnauthorized)', the same order as shapeRules.holding.order. The vectors still do not exercise the command authority register.",
    },
    ...resolvedAmbiguities().map((a) => ({ id: a.id, from: 'method.ambiguities.current', anchor: a.anchor, resolution: a.resolution })),
  ];
}

function resolvedAmbiguities() {
  return [
    {
      id: 'declared-prior-holder',
      where: 'structs.ReversalRequest; hashes.receiptHash.rule; shapeRules.CONFISCATE.path; caseTransitions CT-12',
      anchor: PRIOR_HOLDER_ANCHOR,
      resolution: 'CT-9 names the subject as declared prior holder of the custody record, the reading this program used.',
    },
    {
      id: 'custody-backing-holder',
      where: 'shapeRules.SEIZE; shapeRules.CONFISCATE; shapeRules.holding.ordinaryCapacity; shapeRules.holding.REKEY; caseTransitions.crossCase',
      anchor: CUSTODY_BACKING_ANCHOR,
      resolution:
        "caseTransitions.crossCase states that tokens held under a custody record are custody backing of the custodian's balance, the reading this program used for the availability rules (reason 8), the ordinary capacity (reason 15), and the REKEY state rule.",
    },
  ];
}

function notEvaluable(V) {
  const stutter = (V.negative ?? []).filter((n) => parseExpected(n.expected).stutter).map((n) => n.id);
  return [
    {
      item: 'full-state stutter',
      where: `negative ${stutter.join(', ')}: expected`,
      why: 'A full-state stutter is a property of an executing endpoint: every observable state unchanged and no log. The vectors carry no state trace and no logs, so only the error and the reason of each negative vector are evaluated.',
    },
    {
      item: 'profile-defined receipt commitments',
      where:
        'actions[*].receiptInput and reversals[*].receiptInput (assessmentEvidence, preState, postState); holdings HOLDING-ISSUE and HOLDING-REKEY receipt.assessmentEvidence',
      why: 'Their preimages are profile-defined and documented by an implementation, not by the kernel definition. The values are taken from the vectors as opaque inputs to the receipt hashes; the REDEEM assessmentEvidence is checked to be zero as structs.HoldingReceipt requires.',
    },
    {
      item: 'command authority epochs and registered accounts',
      where: 'actions[*].request.authorityEpoch and reversals[*].request.authorityEpoch (1, and 3 for ACTION-CONFISCATE-CUSTODY)',
      why: 'The fixture does not model the command authority register, so validation step 5 (reason 4 and TrustUnauthorized) is not evaluated for commands; the epochs enter the identifiers and the nonce keys only. The issuer authority register is in the fixture and is evaluated for holding requests.',
    },
    {
      item: 'a registered command authority as the caller of a holding request',
      where: 'negative NEG-ISSUER-AUTHORITY: mutation',
      why: 'The fixture names no account registered for a command authority. Callers other than the registered issuer account are evaluated; this clause is not.',
    },
    {
      item: 'holder sameness of the other account',
      where: 'fixture.holderOtherAccount; REVERSAL-RELEASE-DESTINATION destination; HOLDING-REKEY counterparty',
      why: 'That the account belongs to the holder of the subject is judged by the IDENTITY dependency during assessment, and the vectors carry no assessment responses. The endpoint-side rules are evaluated: the destination differs from the custodian and from the declared prior holder, and the IDENTITY binding judges holders.',
    },
    {
      item: 'separation request fields that the rule does not name',
      where: 'holdingIdentifierSeparation.reversalRequest: reversal, destination, provenanceCommitment',
      why: 'holdingIdentifierSeparation.rule names the domain, the zero identifier, the third word, and the dependency pair, authority, nonce, and validity window of the reversal request; these three values are taken from the vector to recompute reversalId.',
    },
  ];
}

function method() {
  return {
    transcription: {
      implemented:
        'The author reports copying by hand from the definition into this program the constant strings, enum values, struct field orders and types, hash preimage lists, interface function lists, validation orders, reason codes, the per-action, reversal, and holding rules, and the case transition table; this is a statement about how the program was written. At run time the program hashes the definition and ABI files with sha256 and does not parse them.',
    },
    constants: {
      implemented: 'keccak-256 of the UTF-8 bytes of the domain string, the five tag strings, and the three profile identifier strings.',
    },
    selectorsAndInterfaceIds: {
      implemented:
        'Canonical signatures are built from the transcribed function lists: the function name and the parenthesized comma-separated parameter types without spaces, a struct written as the parenthesized list of its field types and an enum field as uint8. A selector is the first four bytes of keccak-256 of the signature; an interface identifier is the XOR of the selectors of its listed functions, without supportsInterface.',
    },
    encoder: {
      implemented:
        'A hand-written static encoder writes one 32-byte word per item: bytes32 as is, addresses and unsigned integers left-padded with zero bytes, bool as 0 or 1, with the integer width and the enum range checked; a struct is the static tuple of its fields in fields order. Every encoding is produced a second time by the ethers ABI coder (structs as static tuples) and compared byte for byte.',
      crossCheckedEncodings: CROSS.encodings,
      disagreements: CROSS.disagreements.length,
    },
    calldata: {
      implemented:
        'Calldata is the selector of the typed function followed by the hand encoding of the request. A hand decoder checks canonical form (exact length, selector, zero high bits in address and narrow integer words, enum values in range) and that the vector calldata decodes to the vector request.',
    },
    identifiers: {
      implemented:
        'actionId, commandHash, reversalId, reversalHash, operationId, holdingHash, nonceKey, and holdingNonceKey are keccak-256 of the transcribed preimage lists; the identifier field is zeroed for an identifier and kept for a command digest.',
    },
    bindingsAndRoot: {
      implemented:
        'Each bindingHash is keccak-256 of the domain, the BindingKind value, the dependency address, the runtime code identifier, the configuration digest, the schema, the judgesHolders flag, and the per-kind epoch; the dependency root is keccak-256 of the domain, the root tag, and the four bindings in BindingKind order.',
    },
    receipts: {
      implemented:
        'Each receipt hash is computed from the published receiptInput, and a second time from receipt fields that the model derives from the request (and, for a reversal, from the record of the reversed action) under the field sourcing of hashes.receiptHash; the profile-defined fields are copied from the vector.',
    },
    holdingReceipts: {
      implemented:
        'The state commitment and the holding receipt hash are computed from the published receipt, and a second time from the model execution of the request against fixture.holdingState: ISSUE and REDEEM move the exact amount, REKEY moves the whole balance at execution, counterparty balances are zero when the counterparty is zero, and the REDEEM assessmentEvidence is zero.',
    },
    separation: {
      implemented:
        'The separation vector is checked against its rule: the fields the two requests share, the two derived identifiers, the preimage lengths and second words, the count of shared leading words, and the derivation without the tag word.',
    },
    validationModel: {
      implemented:
        'An abstract endpoint follows shapeRules.order and shapeRules.holding.order step by step and reports the first failing step. It holds cases, live heads per subject and overlay family, action records with parents and prior values, frozen targets, restriction flags, custody records, balances, total supply, applied identifiers, consumed nonces and holding nonces, consumed entitlements, the four bindings, and the issuer register. Where the definition leaves the order of rules implementation-defined (step 10 for actions, step 9 for holdings), the model reports every failing rule of that step, and an assertion requires that set to be exactly the expected reason. Every action, reversal, and holding vector is executed in its own scenario from the initial fixture state (a reversal after its reversed action, the custody disposition after its SEIZE).',
      commandOrder: ORDER_TEXT.command,
      holdingOrder: ORDER_TEXT.holding,
      modelTimestamp: MODEL_TIMESTAMP.toString(10),
    },
    negatives: {
      implemented:
        'The error name and the reason of each negative vector are parsed from its prose with fixed patterns. Requests are constructed from the vector requests by changing named fields and re-deriving the identifier, executed in the model from the initial fixture state after any setup commands, and the first failing step is compared with the parsed outcome. Positive controls show that the boundary values next to a rejected request are accepted. The constructed inputs are listed under results.negative[*].constructedInputs.',
    },
    ambiguities: {
      historicalResolved: resolvedAmbiguities(),
      current: [
        {
          id: 'calldata-function',
          where: 'definition vectors.fixture',
          question: "Which function selector prefixes the calldata of each vector? The definition says only 'selector followed by the canonical encoding'.",
          resolution: 'The typed function of each request: executeRegulatoryAction, executeRegulatoryReversal, and executeHoldingOperation. Every calldata value is compared under this reading.',
        },
        {
          id: 'initial-scenario-state',
          where: 'vectors scenarios; fixture.holdingState',
          question: 'What is the state at the start of each scenario?',
          resolution:
            'No case, head, action record, frozen target, restriction, custody record, applied identifier, consumed nonce, or consumed entitlement; balances and total supply from fixture.holdingState, other accounts zero; the four fixture bindings with per-kind epoch 1 and dependencyEpoch 1; the fixture issuer register. The action and reversal vector values do not depend on balances.',
        },
        {
          id: 'block-timestamp',
          where: 'validAfter and validBefore of every request',
          question: 'The fixture states no block timestamp.',
          resolution: 'The model evaluates the validity window at the fixed timestamp 2^32. Every vector window is [0, 2^48 - 1], so the result is the same at every uint48 timestamp.',
        },
        {
          id: 'direct-path-source-reason',
          where: 'shapeRules.CONFISCATE.path; caseTransitions CT-13',
          question: 'Which reason rejects a direct disposition whose source differs from its subject?',
          resolution: 'Reason 6, by reasonBinding 6 for a field rule without a code of its own. Not exercised by the vectors.',
        },
        {
          id: 'path-label',
          where: 'actions[*].path',
          question: "The label 'direct' is a definition term only for dispositions.",
          resolution: 'The label is checked for CONFISCATE, LIQUIDATE, and RECOVER, where it names the CT-13 or CT-12 path; for FREEZE, SEIZE, and RESTRICT it is not checked.',
        },
        {
          id: 'separation-shared-leading-words',
          where: 'holdingIdentifierSeparation.sharedLeadingWords',
          question: 'The kernel definition does not define this field.',
          resolution: 'Read as the number of leading equal 32-byte words of the two request encodings with zero identifiers.',
        },
        {
          id: 'separation-untagged-derivation',
          where: 'holdingIdentifierSeparation.untaggedOperationDerivation',
          question: 'The kernel definition does not define this field.',
          resolution:
            'Read as keccak-256 of the operationId preimage with the tag word removed: the domain, the endpoint, the chain identifier, and the holding request with a zero operationId.',
        },
        {
          id: 'negative-outcome-prose',
          where: 'negative[*].expected',
          question: 'The negative vectors state their outcomes in prose, without concrete requests.',
          resolution:
            'The error name, the reason, the exception, and the key kinds are parsed with fixed patterns, and a vector whose text does not parse fails. Concrete requests are constructed as described under negatives.',
        },
      ],
    },
  };
}

// ---------------------------------------------------------------------------
// Main
// ---------------------------------------------------------------------------

function buildContext(V, fx) {
  const actions = new Map();
  const reversals = new Map();
  const holdings = new Map();
  for (const a of V.actions ?? []) {
    actions.set(a.id, {
      id: a.id,
      action: a.action,
      path: a.path,
      req: normRequest('ActionRequest', a.request ?? {}, `${a.id}.request`),
      opaque: a.receiptInput ? opaqueOf(a.receiptInput) : NO_OPAQUE,
    });
  }
  for (const r of V.reversals ?? []) {
    reversals.set(r.id, {
      id: r.id,
      req: normRequest('ReversalRequest', r.request ?? {}, `${r.id}.request`),
      receiptInput: r.receiptInput,
      receiptHash: canon(r.receiptHash),
    });
  }
  for (const h of V.holdings ?? []) {
    holdings.set(h.id, { id: h.id, req: normRequest('HoldingRequest', h.request ?? {}, `${h.id}.request`) });
  }
  const getter = (map, kind) => (id) => {
    const e = map.get(id);
    if (!e) throw new InputError(`no ${kind} vector ${id}`);
    return e.req;
  };
  const ctx = { V, fx, actions, reversals, holdings, actionList: [...actions.values()], reversalList: [...reversals.values()] };
  ctx.A = getter(actions, 'action');
  ctx.R = getter(reversals, 'reversal');
  ctx.Hd = getter(holdings, 'holding');
  ctx.req = (structName, id) => ({ ActionRequest: ctx.A, ReversalRequest: ctx.R, HoldingRequest: ctx.Hd })[structName](id);
  return ctx;
}

const KINDS = ['constants', 'fixture', 'actions', 'reversals', 'holdings', 'holdingIdentifierSeparation', 'negative'];

function main() {
  const args = parseArgs(process.argv.slice(2));
  ETHERS = loadEthers(args.ethers);
  computeConstants();
  const schemaBytes = fs.readFileSync(args.schema);
  const abiBytes = fs.readFileSync(args.abi);
  const vectorBytes = fs.readFileSync(args.vectors);
  let V;
  try {
    V = JSON.parse(vectorBytes.toString('utf8'));
  } catch (e) {
    throw new InputError(`the vector file is not JSON: ${e.message}`);
  }
  const fx = normFixture(V.fixture ?? {});
  const ctx = buildContext(V, fx);

  runUnit('constants', 'constants', (u) => evalConstants(u, V));
  runUnit('fixture', 'fixture', (u) => evalFixture(u, V, fx));
  for (const a of V.actions ?? []) runUnit('actions', a.id, (u) => evalAction(u, a, V, fx, ctx));
  for (const r of V.reversals ?? []) runUnit('reversals', r.id, (u) => evalReversal(u, r, V, fx, ctx));
  for (const h of V.holdings ?? []) runUnit('holdings', h.id, (u) => evalHolding(u, h, V, fx));
  const separation = V.holdingIdentifierSeparation ?? {};
  runUnit('holdingIdentifierSeparation', separation.id ?? 'holdingIdentifierSeparation', (u) => evalSeparation(u, separation, fx, ctx));
  for (const n of V.negative ?? []) {
    runUnit('negative', n.id, (u) => {
      const evaluator = NEGATIVE[n.id];
      if (u.ok('this program has an evaluator for the negative vector', Boolean(evaluator))) evaluator(u, n, ctx);
    });
  }

  const perKind = {};
  const totals = { vectors: 0, assertions: 0, passed: 0, failed: 0 };
  for (const kind of KINDS) {
    const units = UNITS.filter((x) => x.kind === kind);
    const assertions = units.reduce((t, x) => t + x.assertions.length, 0);
    const passed = units.reduce((t, x) => t + x.assertions.filter((a) => a.pass).length, 0);
    perKind[kind] = { vectors: units.length, assertions, passed, failed: assertions - passed };
    totals.vectors += units.length;
    totals.assertions += assertions;
    totals.passed += passed;
    totals.failed += assertions - passed;
  }
  const failures = [];
  for (const x of UNITS) {
    for (const a of x.assertions) {
      if (a.pass) continue;
      const f = { kind: x.kind, id: x.id, check: a.check };
      if (a.expected !== undefined) Object.assign(f, { expected: a.expected, computed: a.computed });
      if (a.info !== undefined) f.info = a.info;
      failures.push(f);
    }
  }
  const verdict = totals.failed === 0 && totals.assertions > 0 ? 'PASS' : 'FAIL';
  const resultsOf = (kind) => UNITS.filter((x) => x.kind === kind).map((x) => x.result());
  const one = (kind) => resultsOf(kind)[0] ?? null;

  const receipt = {
    schema: 'erc-trust-independent-reproduction-v3',
    kernelVersion: 3,
    producer: {
      program: PROGRAM,
      role: 'Independent reproduction of the conformance vectors from the normative definition. The author was instructed to read only the files listed under specificationTranscribedFrom, the vector file, and the ethers package, and reports having read only those; this is a statement about how the program was written, not a property the program can check.',
      specificationTranscribedFrom: ['spec/erc-trust-kernel-v3.json', 'spec/generated/kernel-v3.md', 'spec/generated/kernel-v3-abi.json'],
      note: 'specificationTranscribedFrom names the files the author reports transcribing by hand, and inputsNotRead lists the paths the author was instructed not to read and reports not having read; both are statements about how the program was written, not properties the program can check. What the program itself does is checkable in its code: at run time it parses only the vector file and hashes the definition and ABI files with sha256 without parsing them, so a changed definition changes this receipt while the transcription in the program stays as written. Values that the definition leaves to a profile, and claims that the vectors alone cannot decide, are listed under notEvaluable.',
      inputsNotRead: [
        'implementation/',
        'sdk/src/',
        'sdk/*.ts',
        'scripts/ (every file other than this program, including earlier reproduction programs)',
        'formal/',
        'evidence/ (other than writing this receipt)',
        'pilot/',
        'docs/',
        'schemas/',
        'README.md',
        'FORMAL_VERIFICATION.md',
        'CHANGELOG.md',
        'the definition and vector files of other kernel versions',
      ],
      externalModule: {
        name: ETHERS.name,
        version: ETHERS.version,
        usedFor: 'keccak-256, and a second ABI encoding of every preimage and request that only cross-checks the hand-written encoder',
      },
    },
    inputs: {
      vectorsPath: repoPath(args.vectors),
      schemaSha256: sha256Hex(schemaBytes),
      abiSha256: sha256Hex(abiBytes),
      vectorsBytes: vectorBytes.length,
      vectorsSha256: sha256Hex(vectorBytes),
      vectorsKeccak256: keccakHex(`0x${vectorBytes.toString('hex')}`),
      vectorsSchema: V.schema ?? null,
      vectorsSource: V.source ?? null,
    },
    counts: { perKind, totals },
    verdict,
    failures,
    findings: FINDINGS,
    historicalFindingsResolved: resolvedFindings(V),
    notEvaluable: notEvaluable(V),
    method: method(),
    results: {
      constants: one('constants'),
      fixture: one('fixture'),
      actions: resultsOf('actions'),
      reversals: resultsOf('reversals'),
      holdings: resultsOf('holdings'),
      holdingIdentifierSeparation: one('holdingIdentifierSeparation'),
      negative: resultsOf('negative'),
    },
  };
  const text = `${JSON.stringify(receipt, (k, v) => (typeof v === 'bigint' ? v.toString(10) : v), 2)}\n`;
  fs.writeFileSync(args.out, text);
  process.stdout.write(
    `${verdict}: ${totals.passed} of ${totals.assertions} assertions passed over ${totals.vectors} vectors; ${CROSS.encodings} encodings cross-checked\n`,
  );
  return verdict === 'PASS' ? 0 : 1;
}

try {
  process.exitCode = main();
} catch (e) {
  const known = e instanceof UsageError || e instanceof InputError;
  process.stderr.write(`${known ? e.message : (e && e.stack) || String(e)}\n`);
  process.exitCode = 2;
}
