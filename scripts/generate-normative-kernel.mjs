// SPDX-License-Identifier: BSD-3-Clause
//
// Generates every artifact that is derived from the normative kernel machine
// source (spec/erc-trust-kernel-v4.json):
//   spec/generated/IERCTrustKernel.sol   Solidity types and interfaces
//   implementation/src/generated/IERCTrustKernel.sol   byte-exact copy consumed by the native token
//   spec/generated/kernel-v4-abi.json    JSON ABI, selectors, interface identifiers
//   spec/generated/kernel-v4.md          human-readable rendering of the schema
//   sdk/src/kernel-v4.ts                 TypeScript types and hash helpers
//   vectors/conformance-v4.json          conformance vectors
//   schemas/receipt.schema.json          canonical 17-field receipt JSON schema
//   schemas/holding-receipt.schema.json  17-field holding receipt JSON schema
//
// The version 2 machine source (spec/erc-trust-kernel-v2.json) and its version 2
// artifacts (spec/generated/kernel-v2-abi.json, spec/generated/kernel-v2.md,
// sdk/src/kernel-v2.ts, vectors/conformance-v2.json) are kept byte for byte as
// history and are no longer generated.
//
// Usage:
//   node scripts/generate-normative-kernel.mjs            write the artifacts
//   node scripts/generate-normative-kernel.mjs --check    fail if any artifact differs
//   node scripts/generate-normative-kernel.mjs --print-ids  print computed constants
//
// The schema carries the literal domain, tag, profile, and interface identifiers.
// The generator recomputes every one of them and refuses to run when a literal
// disagrees with the recomputation, so the schema cannot silently drift from the
// values that implementations and indexers depend on.

import { existsSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { dirname, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import {
  AbiCoder,
  Interface,
  ZeroAddress,
  ZeroHash,
  getAddress,
  id,
  keccak256,
} from "../sdk/node_modules/ethers/lib.esm/index.js";

const root = resolve(dirname(fileURLToPath(import.meta.url)), "..");
const schemaPath = "spec/erc-trust-kernel-v4.json";
const schema = JSON.parse(readFileSync(resolve(root, schemaPath), "utf8"));
const version = schema.kernelVersion;
const importIdReference = schema.profiles["erc3643-partial"].referenceImportId;
const partialImportTag = id(importIdReference.tag);
if (partialImportTag !== importIdReference.keccak256) throw new Error("Partial reference import tag drift");
const checkMode = process.argv.includes("--check");
const printIds = process.argv.includes("--print-ids");
const coder = AbiCoder.defaultAbiCoder();
const failures = [];
const fail = (message) => failures.push(message);

// ---------------------------------------------------------------------------
// Identity recomputation
// ---------------------------------------------------------------------------

const computed = {
  domain: id(schema.domain.string),
  tags: Object.fromEntries(Object.entries(schema.tags).map(([name, tag]) => [name, id(tag.string)])),
  profiles: Object.fromEntries(
    Object.entries(schema.profiles).map(([name, profile]) => [name, id(profile.profileId.string)]),
  ),
};

function structFieldSolidityType(field) {
  return field.enum ? `TrustKernelTypes.${field.enum}` : field.type;
}

function canonicalType(param) {
  if (param.struct) {
    const fields = schema.structs[param.struct].fields;
    return `(${fields.map((field) => field.type).join(",")})`;
  }
  return param.type;
}

function tupleType(structName) {
  const fields = schema.structs[structName].fields;
  return `tuple(${fields.map((field) => `${field.type} ${field.name}`).join(",")})`;
}

function signature(fn) {
  return `${fn.name}(${fn.inputs.map(canonicalType).join(",")})`;
}

function selectorOf(fn) {
  return id(signature(fn)).slice(0, 10);
}

function interfaceIdOf(functions) {
  let acc = 0n;
  for (const fn of functions) acc ^= BigInt(selectorOf(fn));
  return `0x${acc.toString(16).padStart(8, "0")}`;
}

function eventSignature(event) {
  return `${event.name}(${event.inputs.map((param) => param.type).join(",")})`;
}

computed.selectors = Object.fromEntries(schema.interface.functions.map((fn) => [signature(fn), selectorOf(fn)]));
computed.interfaceId = interfaceIdOf(schema.interface.functions);
computed.profileInterfaceIds = Object.fromEntries(
  Object.entries(schema.profileInterfaces).map(([name, entry]) => [name, interfaceIdOf(entry.functions)]),
);
computed.profileSelectors = Object.fromEntries(
  Object.entries(schema.profileInterfaces).map(([name, entry]) => [
    name,
    Object.fromEntries(entry.functions.map((fn) => [signature(fn), selectorOf(fn)])),
  ]),
);

if (printIds) {
  console.log(JSON.stringify(computed, null, 2));
  process.exit(0);
}

if (schema.domain.keccak256 !== computed.domain) {
  fail(`domain literal ${schema.domain.keccak256} != keccak256("${schema.domain.string}") ${computed.domain}`);
}
if (schema.domain.standardVersion !== version) fail(`standard version ${schema.domain.standardVersion} != kernel version ${version}`);
for (const [name, tag] of Object.entries(schema.tags)) {
  if (tag.keccak256 !== computed.tags[name]) fail(`tag ${name} literal drift: ${tag.keccak256} != ${computed.tags[name]}`);
}
for (const [name, profile] of Object.entries(schema.profiles)) {
  if (profile.profileId.keccak256 !== computed.profiles[name]) {
    fail(`profile ${name} literal drift: ${profile.profileId.keccak256} != ${computed.profiles[name]}`);
  }
}
if (schema.interface.erc165.interfaceId !== computed.interfaceId) {
  fail(`interface identifier literal ${schema.interface.erc165.interfaceId} != computed ${computed.interfaceId}`);
}
for (const [name, entry] of Object.entries(schema.profileInterfaces)) {
  if (entry.interfaceId !== computed.profileInterfaceIds[name]) {
    fail(`profile interface ${name} identifier literal ${entry.interfaceId} != computed ${computed.profileInterfaceIds[name]}`);
  }
}
for (const [enumName, entry] of Object.entries(schema.enums)) {
  const values = Object.values(entry.values);
  if (new Set(values).size !== values.length) fail(`enum ${enumName} has duplicate values`);
}
for (const [structName, entry] of Object.entries(schema.structs)) {
  for (const field of entry.fields) {
    if (field.enum && !schema.enums[field.enum]) fail(`struct ${structName}.${field.name} references unknown enum ${field.enum}`);
    if (field.enum && field.type !== "uint8") fail(`struct ${structName}.${field.name}: enum fields must be uint8`);
  }
}
const preimageName = (field, wideTypes) => (wideTypes.includes(field.type) ? `${field.name}(${field.type})` : field.name);
const expectedReceiptPreimage = ["domain", ...schema.structs.Receipt.fields.slice(0, -1).map((field) => preimageName(field, ["uint8"]))];
if (JSON.stringify(schema.hashes.receiptHash.preimage) !== JSON.stringify(expectedReceiptPreimage)) {
  fail(`receipt preimage list must equal domain followed by every Receipt field except receiptHash; expected ${JSON.stringify(expectedReceiptPreimage)}`);
}
// The holding receipt hash covers the domain, the holding receipt tag, and the first ten fields of
// HoldingReceipt; the state commitment covers the domain and the next six fields.
const holdingReceiptFields = schema.structs.HoldingReceipt.fields;
if (holdingReceiptFields.length !== 17 || holdingReceiptFields.at(-1).name !== "receiptHash") fail("HoldingReceipt must have 17 fields ending with receiptHash");
const holdingPreimageFields = holdingReceiptFields.slice(0, 10);
const stateCommitmentFields = holdingReceiptFields.slice(10, 16);
const expectedHoldingPreimage = ["domain", "tags.HOLDING_RECEIPT", ...holdingPreimageFields.map((field) => preimageName(field, ["uint8"]))];
if (JSON.stringify(schema.hashes.holdingReceiptHash.preimage) !== JSON.stringify(expectedHoldingPreimage)) {
  fail(`holding receipt preimage list must equal domain, tags.HOLDING_RECEIPT, and the first ten HoldingReceipt fields; expected ${JSON.stringify(expectedHoldingPreimage)}`);
}
const expectedStatePreimage = ["domain", ...stateCommitmentFields.map((field) => preimageName(field, ["uint256"]))];
if (JSON.stringify(schema.hashes.stateCommitment.preimage) !== JSON.stringify(expectedStatePreimage)) {
  fail(`state commitment preimage list must equal domain and HoldingReceipt fields 10 to 15; expected ${JSON.stringify(expectedStatePreimage)}`);
}
if (holdingPreimageFields.at(-1).name !== "stateCommitment") fail("the tenth HoldingReceipt field must be stateCommitment");
const holdingEvent = schema.profileInterfaces.IERCTrustHolding.events.find((event) => event.name === "HoldingOperationApplied");
if (JSON.stringify(holdingEvent.inputs.map((input) => [input.name, input.type])) !== JSON.stringify(holdingReceiptFields.map((field) => [field.name, field.type]))) {
  fail("HoldingOperationApplied must carry the HoldingReceipt fields in declared order");
}
if (failures.length) {
  for (const failure of failures) console.error(failure);
  process.exit(1);
}

// ---------------------------------------------------------------------------
// Solidity rendering
// ---------------------------------------------------------------------------

function renderEnum(name, entry) {
  const ordered = Object.entries(entry.values).sort((a, b) => a[1] - b[1]);
  ordered.forEach(([, value], index) => {
    if (value !== index) fail(`enum ${name} values must be contiguous from zero`);
  });
  return `    /// @dev ${entry.description}\n    enum ${name} {\n${ordered.map(([member]) => `        ${member}`).join(",\n")}\n    }\n`;
}

function renderStruct(name, entry) {
  return `    /// @dev ${entry.description}\n    struct ${name} {\n${entry.fields
    .map((field) => `        ${structFieldSolidityType(field)} ${field.name};`)
    .join("\n")}\n    }\n`;
}

function renderParam(param, location) {
  if (param.struct) return `TrustKernelTypes.${param.struct} ${location} ${param.name}`;
  return `${param.type} ${param.name}`;
}

function renderFunction(fn) {
  const inputs = fn.inputs.map((param) => renderParam(param, "calldata")).join(", ");
  const outputs = fn.outputs.map((param) => renderParam(param, "memory")).join(", ");
  const mutability = fn.mutability === "nonpayable" ? "" : ` ${fn.mutability}`;
  return `    function ${fn.name}(${inputs}) external${mutability} returns (${outputs});`;
}

function renderEvent(event) {
  const inputs = event.inputs
    .map((param) => `${param.type}${param.indexed ? " indexed" : ""} ${param.name}`)
    .join(", ");
  return `    event ${event.name}(${inputs});`;
}

function renderError(error) {
  return `    error ${error.name}(${error.inputs.map((param) => `${param.type} ${param.name}`).join(", ")});`;
}

function renderInterfaceBody(entry) {
  const blocks = [
    (entry.events ?? []).map(renderEvent).join("\n"),
    (entry.errors ?? []).map(renderError).join("\n"),
    entry.functions.map(renderFunction).join("\n"),
  ].filter((block) => block.length > 0);
  return blocks.join("\n\n");
}

const tagConstant = (name) => `${name}_TAG`;
const enumNames = Object.keys(schema.enums);
const solidity = `// SPDX-License-Identifier: BSD-3-Clause
pragma solidity 0.8.36;

// GENERATED by scripts/generate-normative-kernel.mjs from ${schemaPath}. DO NOT EDIT.
// Kernel version ${version}. Interface identifier ${computed.interfaceId}.
// This file is the normative Solidity rendering of the kernel machine source. The
// native token under implementation/ consumes the byte-exact copy that this generator
// writes to implementation/src/generated/IERCTrustKernel.sol; the check mode rejects
// any drift between the two.

/// @notice ERC-165 minimal interface, declared here so the generated file is self-contained.
interface IERC165 {
    function supportsInterface(bytes4 interfaceId) external view returns (bool);
}

/// @notice Constants, enums, and structs shared by every ERC-TRUST kernel endpoint.
library TrustKernelTypes {
    /// @dev keccak256("${schema.domain.string}")
    bytes32 internal constant DOMAIN = ${computed.domain};
    uint8 internal constant STANDARD_VERSION = ${schema.domain.standardVersion};
    /// @dev Reference Partial sealing uses the import tag from its profile entry.
    bytes32 internal constant ERC3643_PARTIAL_IMPORT_TAG = ${partialImportTag};
${Object.entries(schema.tags)
  .map(([name, tag]) => `    /// @dev keccak256("${tag.string}")\n    bytes32 internal constant ${tagConstant(name)} = ${computed.tags[name]};`)
  .join("\n")}
${Object.entries(schema.profiles)
  .map(([name, profile]) => `    /// @dev keccak256("${profile.profileId.string}")\n    bytes32 internal constant PROFILE_${name.toUpperCase().replace(/-/g, "_")} = ${computed.profiles[name]};`)
  .join("\n")}

${enumNames.map((name) => renderEnum(name, schema.enums[name])).join("\n")}
${Object.entries(schema.structs).map(([name, entry]) => renderStruct(name, entry)).join("\n")}}

/// @notice The kernel interface implemented by every conforming endpoint.
/// @dev ERC-165 identifier ${computed.interfaceId}: XOR of the selectors of every function below;
///      the inherited supportsInterface selector is excluded.
interface IERCTrustKernel is IERC165 {
${renderInterfaceBody(schema.interface)}
}
${Object.entries(schema.profileInterfaces)
  .map(([name, entry]) => `
/// @notice ${entry.description}
/// @dev ERC-165 identifier ${computed.profileInterfaceIds[name]}.
interface ${name} {
${renderInterfaceBody(entry)}
}`)
  .join("\n")}
`;

// ---------------------------------------------------------------------------
// ABI JSON rendering
// ---------------------------------------------------------------------------

function abiParam(param, indexed) {
  if (param.struct) {
    return {
      name: param.name,
      type: "tuple",
      internalType: `struct TrustKernelTypes.${param.struct}`,
      components: schema.structs[param.struct].fields.map((field) => ({
        name: field.name,
        type: field.type,
        internalType: field.enum ? `enum TrustKernelTypes.${field.enum}` : field.type,
      })),
      ...(indexed === undefined ? {} : { indexed }),
    };
  }
  return { name: param.name, type: param.type, internalType: param.type, ...(indexed === undefined ? {} : { indexed }) };
}

function abiOf(entry) {
  return [
    ...entry.functions.map((fn) => ({
      type: "function",
      name: fn.name,
      stateMutability: fn.mutability,
      inputs: fn.inputs.map((param) => abiParam(param)),
      outputs: fn.outputs.map((param) => abiParam(param)),
    })),
    ...(entry.events ?? []).map((event) => ({
      type: "event",
      name: event.name,
      anonymous: false,
      inputs: event.inputs.map((param) => abiParam(param, param.indexed)),
    })),
    ...(entry.errors ?? []).map((error) => ({
      type: "error",
      name: error.name,
      inputs: error.inputs.map((param) => abiParam(param)),
    })),
  ];
}

const abiJson = {
  schema: "erc-trust-kernel-abi",
  kernelVersion: version,
  source: schemaPath,
  domain: { string: schema.domain.string, keccak256: computed.domain },
  interfaceId: computed.interfaceId,
  interfaceIdRule: schema.interface.erc165.rule,
  selectors: computed.selectors,
  profileInterfaceIds: computed.profileInterfaceIds,
  calldataLengths: {
    ActionRequest: 4 + 32 * schema.structs.ActionRequest.fields.length,
    ReversalRequest: 4 + 32 * schema.structs.ReversalRequest.fields.length,
    HoldingRequest: 4 + 32 * schema.structs.HoldingRequest.fields.length,
  },
  abi: abiOf(schema.interface),
  profileInterfaces: Object.fromEntries(Object.entries(schema.profileInterfaces).map(([name, entry]) => [name, {
    interfaceId: computed.profileInterfaceIds[name],
    selectors: computed.profileSelectors[name],
    topics: Object.fromEntries((entry.events ?? []).map((event) => [eventSignature(event), id(eventSignature(event))])),
    abi: abiOf(entry),
  }])),
};

// ---------------------------------------------------------------------------
// Markdown rendering
// ---------------------------------------------------------------------------

function table(headers, rows) {
  return [`| ${headers.join(" | ")} |`, `| ${headers.map(() => "---").join(" | ")} |`, ...rows.map((row) => `| ${row.join(" | ")} |`)].join("\n");
}

function ruleText(rules) {
  if (typeof rules === "object" && rules !== null && !Array.isArray(rules)) {
    return Object.entries(rules).map(([field, rule]) => (typeof rule === "object" && rule !== null && !Array.isArray(rule)
      ? `${field}: (${ruleText(rule)})`
      : `${field}: ${rule}`)).join("; ");
  }
  return String(rules);
}

const markdown = `# ERC-TRUST kernel version ${version}

GENERATED by \`scripts/generate-normative-kernel.mjs\` from \`${schemaPath}\`. Do not edit; edit the schema and regenerate.

Status: ${schema.status.stage}. Assurance: ${schema.status.assurance}.

## Constants

${table(["Constant", "String", "keccak256"], [
  ["DOMAIN", `\`${schema.domain.string}\``, `\`${computed.domain}\``],
  ...Object.entries(schema.tags).map(([name, tag]) => [tagConstant(name), `\`${tag.string}\``, `\`${computed.tags[name]}\``]),
  ...Object.entries(schema.profiles).map(([name, profile]) => [`profile ${name}`, `\`${profile.profileId.string}\``, `\`${computed.profiles[name]}\``]),
])}

Standard version: ${schema.domain.standardVersion}. Kernel interface identifier: \`${computed.interfaceId}\`.

## Enums

${enumNames.map((name) => `### ${name}\n\n${schema.enums[name].description}\n\n${table(["Member", "Value"], Object.entries(schema.enums[name].values).sort((a, b) => a[1] - b[1]).map(([member, value]) => [`\`${member}\``, String(value)]))}`).join("\n\n")}

## Structs

${Object.entries(schema.structs).map(([name, entry]) => `### ${name}\n\n${entry.description}\n\n${table(["#", "Field", "Type", "Meaning"], entry.fields.map((field, index) => [String(index), `\`${field.name}\``, `\`${field.enum ? `uint8 (${field.enum})` : field.type}\``, field.meaning ?? ""]))}`).join("\n\n")}

## Hash preimages

Encoding: ${schema.hashes.encoding.rule}. ${schema.hashes.encoding.canonicality}

${Object.entries(schema.hashes).filter(([name]) => name !== "encoding").map(([name, entry]) => `### ${name}\n\n${entry.profile ? `Profile: ${entry.profile}.\n\n` : ""}Preimage, in order:\n\n${entry.preimage.map((item, index) => `${index + 1}. \`${item}\``).join("\n")}\n\n${entry.rule}`).join("\n\n")}

## Interface \`${schema.interface.name}\`

${schema.interface.erc165.rule}

${table(["Function", "Selector", "Mutability"], schema.interface.functions.map((fn) => [`\`${signature(fn)}\``, `\`${selectorOf(fn)}\``, fn.mutability]))}

Events:

${schema.interface.events.map((event) => `- \`${event.name}(${event.inputs.map((param) => `${param.type}${param.indexed ? " indexed" : ""} ${param.name}`).join(", ")})\``).join("\n")}

Errors:

${schema.interface.errors.map((error) => `- \`${error.name}(${error.inputs.map((param) => `${param.type} ${param.name}`).join(", ")})\`${error.meaning ? `: ${error.meaning}` : ""}`).join("\n")}

Event order: ${schema.interface.eventOrder}

## Profile interfaces

${Object.entries(schema.profileInterfaces).map(([name, entry]) => `### ${name}\n\n${entry.description}\n\nIdentifier \`${computed.profileInterfaceIds[name]}\`.\n\n${table(["Function", "Selector"], entry.functions.map((fn) => [`\`${signature(fn)}\``, `\`${selectorOf(fn)}\``]))}${entry.events?.length ? `\n\nEvents:\n\n${entry.events.map((event) => `- \`${event.name}(${event.inputs.map((param) => `${param.type}${param.indexed ? " indexed" : ""} ${param.name}`).join(", ")})\`, topic \`${id(eventSignature(event))}\``).join("\n")}` : ""}${entry.operationEncoding ? `\n\n${entry.operationEncoding}.` : ""}${entry.holderJudgment ? `\n\nHolder judgment: ${entry.holderJudgment}.` : ""}`).join("\n\n")}

## Shape rules

Common: ${schema.shapeRules.common.map((rule) => `\`${rule}\``).join("; ")}.

${table(["Action", "Rule"], Object.entries(schema.shapeRules).filter(([name]) => name !== "common").map(([name, rules]) => [`\`${name}\``, ruleText(rules)]))}

## Case transitions

${schema.caseTransitions.description}

${table(["Family", "Opening commands", "Overlay", "Reversal", "Dispositions"], Object.entries(schema.caseTransitions.families).map(([name, family]) => [`\`${name}\``, family.opening.join(", "), String(family.overlay), family.reversal ?? "none", (family.dispositions ?? []).join(", ") || "none"]))}

${table(["Rule", "From", "Command", "Guard", "To", "Effect or reason"], schema.caseTransitions.rules.map((rule) => [rule.id, rule.from, rule.command, rule.guard ?? "", rule.to, rule.effect ?? (rule.reason !== undefined ? `reason ${rule.reason}` : rule.error ?? "")]))}

Cross-case notes:

${schema.caseTransitions.crossCase.map((note) => `- ${note}`).join("\n")}

## Reason classes

${schema.reasonClasses.description}

${table(["Class", "Range", "Error", "Codes"], Object.entries(schema.reasonClasses.classes).map(([name, entry]) => [name, `${entry.range[0]} to ${entry.range[1]}`, `\`${entry.error}\``, Object.entries(entry.codes).map(([code, label]) => `${code} ${label}`).join(", ")]))}

## Profiles

${Object.entries(schema.profiles).map(([name, profile]) => `### ${name}\n\n${table(["Property", "Value"], Object.entries(profile).filter(([key]) => key !== "profileId").map(([key, value]) => [key, typeof value === "string" ? value : JSON.stringify(value)]))}`).join("\n\n")}

## Nonclaims

${schema.nonclaims.map((claim) => `- ${claim}`).join("\n")}
`;

// ---------------------------------------------------------------------------
// TypeScript rendering
// ---------------------------------------------------------------------------

function tsType(field) {
  if (field.type === "address" || field.type.startsWith("bytes")) return "string";
  if (field.type === "bool") return "boolean";
  if (field.enum) return field.enum;
  return "bigint";
}

function renderTsEnum(name, entry) {
  const ordered = Object.entries(entry.values).sort((a, b) => a[1] - b[1]);
  return `export enum ${name} {\n${ordered.map(([member, value]) => `  ${member} = ${value},`).join("\n")}\n}\n`;
}

function renderTsInterface(name, fields) {
  return `export interface ${name} {\n${fields.map((field) => `  ${field.name}: ${tsType(field)};`).join("\n")}\n}\n`;
}

const receiptInputFields = schema.structs.Receipt.fields.filter((field) => field.name !== "receiptHash");
const addressFieldsOf = (structName) => schema.structs[structName].fields.filter((field) => field.type === "address").map((field) => field.name);
const tsValue = (field, source) => (field.type === "address" ? `getAddress(${source}.${field.name})` : `${source}.${field.name}`);
const normalizer = (structName) => `export function normalize${structName}(request: ${structName}): ${structName} {
  return {
    ...request,
${addressFieldsOf(structName).map((name) => `    ${name}: getAddress(request.${name}),`).join("\n")}
  };
}
`;

const typescript = `// SPDX-License-Identifier: BSD-3-Clause
// GENERATED by scripts/generate-normative-kernel.mjs from ${schemaPath}. DO NOT EDIT.
// Kernel version ${version}. Deterministic, side-effect-free helpers for the
// ERC-TRUST kernel wire format. The helpers do not sign, submit, decide authority,
// or validate a deployment.

import { AbiCoder, Interface, ZeroHash, getAddress, id, keccak256 } from "ethers";

export const KERNEL_VERSION = ${version};
export const KERNEL_DOMAIN = "${computed.domain}";
${Object.keys(schema.tags).map((name) => `export const ${tagConstant(name)} = "${computed.tags[name]}";`).join("\n")}
export const KERNEL_INTERFACE_ID = "${computed.interfaceId}";
export const PROFILE_INTERFACE_IDS = {
${Object.keys(schema.profileInterfaces).map((name) => `  ${name}: "${computed.profileInterfaceIds[name]}",`).join("\n")}
} as const;
export const PROFILE_IDS = {
${Object.entries(schema.profiles).map(([name]) => `  "${name}": "${computed.profiles[name]}",`).join("\n")}
} as const;
export const KERNEL_SELECTORS = {
${schema.interface.functions.map((fn) => `  ${fn.name}: "${selectorOf(fn)}",`).join("\n")}
} as const;
export const HOLDING_SELECTORS = {
${schema.profileInterfaces.IERCTrustHolding.functions.map((fn) => `  ${fn.name}: "${selectorOf(fn)}",`).join("\n")}
} as const;
/** The operation code passed to a bound dependency for a holding operation is 0x40 | HoldingKind. */
export const HOLDING_OPERATION_FLAG = 0x40;

${enumNames.map((name) => renderTsEnum(name, schema.enums[name])).join("\n")}
${["ActionRequest", "ReversalRequest", "HoldingRequest", "CaseRecord", "ProfileDescriptor"].map((name) => renderTsInterface(name, schema.structs[name].fields)).join("\n")}
/** Every receipt field except receiptHash, in preimage order. */
${renderTsInterface("ReceiptInput", receiptInputFields).trimEnd()}

/** The holding receipt fields that HoldingOperationApplied carries, except stateCommitment and receiptHash. */
${renderTsInterface("HoldingReceiptInput", holdingReceiptFields.filter((field) => !["stateCommitment", "receiptHash"].includes(field.name))).trimEnd()}

export const ACTION_TUPLE = "${tupleType("ActionRequest")}";
export const REVERSAL_TUPLE = "${tupleType("ReversalRequest")}";
export const HOLDING_TUPLE = "${tupleType("HoldingRequest")}";
export const RECEIPT_PREIMAGE_TYPES = ${JSON.stringify(["bytes32", ...receiptInputFields.map((field) => field.type)])} as const;
export const HOLDING_RECEIPT_PREIMAGE_TYPES = ${JSON.stringify(["bytes32", "bytes32", ...holdingPreimageFields.map((field) => field.type)])} as const;
export const STATE_COMMITMENT_PREIMAGE_TYPES = ${JSON.stringify(["bytes32", ...stateCommitmentFields.map((field) => field.type)])} as const;

const coder = AbiCoder.defaultAbiCoder();
const kernelInterface = new Interface([
  \`function executeRegulatoryAction(\${ACTION_TUPLE} request) returns (bytes32)\`,
  \`function executeRegulatoryReversal(\${REVERSAL_TUPLE} request) returns (bytes32)\`,
  \`function executeHoldingOperation(\${HOLDING_TUPLE} request) returns (bytes32)\`,
]);

${normalizer("ActionRequest")}
${normalizer("ReversalRequest")}
${normalizer("HoldingRequest")}
function encodeCommand(tuple: string, endpoint: string, chainId: bigint, request: object): string {
  return keccak256(coder.encode(["bytes32", "address", "uint256", tuple], [KERNEL_DOMAIN, getAddress(endpoint), chainId, request]));
}

function encodeHoldingPreimage(endpoint: string, chainId: bigint, request: HoldingRequest): string {
  return keccak256(coder.encode(
    ["bytes32", "bytes32", "address", "uint256", HOLDING_TUPLE],
    [KERNEL_DOMAIN, HOLDING_OPERATION_TAG, getAddress(endpoint), chainId, normalizeHoldingRequest(request)],
  ));
}

/** hashes.actionId: the request with actionId zeroed, bound to the endpoint and chain. */
export function deriveActionId(endpoint: string, chainId: bigint, request: ActionRequest): string {
  return encodeCommand(ACTION_TUPLE, endpoint, chainId, normalizeActionRequest({ ...request, actionId: ZeroHash }));
}

/** hashes.commandHash: the completed request including its actionId. */
export function commandHash(endpoint: string, chainId: bigint, request: ActionRequest): string {
  return encodeCommand(ACTION_TUPLE, endpoint, chainId, normalizeActionRequest(request));
}

/** hashes.reversalId: the request with reversalId zeroed, bound to the endpoint and chain. */
export function deriveReversalId(endpoint: string, chainId: bigint, request: ReversalRequest): string {
  return encodeCommand(REVERSAL_TUPLE, endpoint, chainId, normalizeReversalRequest({ ...request, reversalId: ZeroHash }));
}

/** hashes.reversalHash: the completed reversal request including its reversalId. */
export function reversalHash(endpoint: string, chainId: bigint, request: ReversalRequest): string {
  return encodeCommand(REVERSAL_TUPLE, endpoint, chainId, normalizeReversalRequest(request));
}

/** hashes.operationId: the holding request with operationId zeroed, after the holding operation tag. */
export function deriveHoldingOperationId(endpoint: string, chainId: bigint, request: HoldingRequest): string {
  return encodeHoldingPreimage(endpoint, chainId, { ...request, operationId: ZeroHash });
}

/** hashes.holdingHash: the completed holding request, the digest passed to bound dependencies. */
export function holdingHash(endpoint: string, chainId: bigint, request: HoldingRequest): string {
  return encodeHoldingPreimage(endpoint, chainId, request);
}

/** hashes.bindingHash of the native profile. judgesHolders is true only for an IDENTITY binding that judges holders. */
export function bindingHash(
  kind: BindingKind,
  dependency: string,
  runtimeCodeId: string,
  configurationDigest: string,
  schema: string,
  judgesHolders: boolean,
  epoch: bigint,
): string {
  return keccak256(
    coder.encode(
      ["bytes32", "uint8", "address", "bytes32", "bytes32", "bytes32", "bool", "uint64"],
      [KERNEL_DOMAIN, kind, getAddress(dependency), runtimeCodeId, configurationDigest, schema, judgesHolders, epoch],
    ),
  );
}

/** hashes.dependencyRoot over the four per-kind bindings in BindingKind order. */
export function dependencyRoot(policy: string, identity: string, settlement: string, entitlement: string): string {
  return keccak256(
    coder.encode(
      ["bytes32", "bytes32", "bytes32", "bytes32", "bytes32", "bytes32"],
      [KERNEL_DOMAIN, DEPENDENCY_ROOT_TAG, policy, identity, settlement, entitlement],
    ),
  );
}

/** hashes.nonceKey reported by TrustReplay. */
export function nonceKey(authorityRef: string, authorityEpoch: bigint, nonce: bigint): string {
  return keccak256(coder.encode(["bytes32", "bytes32", "uint64", "uint256"], [KERNEL_DOMAIN, authorityRef, authorityEpoch, nonce]));
}

/** hashes.holdingNonceKey reported by TrustReplay when a holding nonce is reused. */
export function holdingNonceKey(authorityRef: string, authorityEpoch: bigint, nonce: bigint): string {
  return keccak256(coder.encode(
    ["bytes32", "bytes32", "bytes32", "uint64", "uint256"],
    [KERNEL_DOMAIN, HOLDING_NONCE_TAG, authorityRef, authorityEpoch, nonce],
  ));
}

/** The action-specific external commitment bound by an ACTION receipt. */
export function externalCommitmentFor(request: ActionRequest): string {
  if (request.action === ActionKind.LIQUIDATE) {
    return keccak256(coder.encode(["bytes32", "bytes32"], [request.settlementCommitment, request.proceedsCommitment]));
  }
  if (request.action === ActionKind.RECOVER) return request.entitlementCommitment;
  return ZeroHash;
}

/** hashes.receiptHash over the domain and every receipt field except receiptHash. */
export function receiptHash(input: ReceiptInput): string {
  return keccak256(
    coder.encode(
      [...RECEIPT_PREIMAGE_TYPES],
      [
        KERNEL_DOMAIN,
${receiptInputFields.map((field) => `        ${tsValue(field, "input")},`).join("\n")}
      ],
    ),
  );
}

/** hashes.stateCommitment over the balances and the total supply that HoldingOperationApplied carries. */
export function stateCommitment(input: HoldingReceiptInput): string {
  return keccak256(
    coder.encode(
      [...STATE_COMMITMENT_PREIMAGE_TYPES],
      [
        KERNEL_DOMAIN,
${stateCommitmentFields.map((field) => `        ${tsValue(field, "input")},`).join("\n")}
      ],
    ),
  );
}

/** hashes.holdingReceiptHash over the domain, the holding receipt tag, and the first ten holding receipt fields. */
export function holdingReceiptHash(input: HoldingReceiptInput): string {
  const commitment = stateCommitment(input);
  return keccak256(
    coder.encode(
      [...HOLDING_RECEIPT_PREIMAGE_TYPES],
      [
        KERNEL_DOMAIN,
        HOLDING_RECEIPT_TAG,
${holdingPreimageFields.map((field) => (field.name === "stateCommitment" ? "        commitment," : `        ${tsValue(field, "input")},`)).join("\n")}
      ],
    ),
  );
}

export function encodeAction(request: ActionRequest): string {
  return kernelInterface.encodeFunctionData("executeRegulatoryAction", [normalizeActionRequest(request)]);
}

export function encodeReversal(request: ReversalRequest): string {
  return kernelInterface.encodeFunctionData("executeRegulatoryReversal", [normalizeReversalRequest(request)]);
}

export function encodeHoldingOperation(request: HoldingRequest): string {
  return kernelInterface.encodeFunctionData("executeHoldingOperation", [normalizeHoldingRequest(request)]);
}

export function kernelSelector(signature: string): string {
  return id(signature).slice(0, 10);
}
`;

// ---------------------------------------------------------------------------
// Vectors
// ---------------------------------------------------------------------------

const fixture = {
  endpoint: "0x1111111111111111111111111111111111111111",
  chainId: 1n,
  subject: "0x2222222222222222222222222222222222222222",
  custodian: "0x3333333333333333333333333333333333333333",
  buyer: "0x4444444444444444444444444444444444444444",
  recovered: "0x5555555555555555555555555555555555555555",
  // Another account of the subject's holder: the destination of a RELEASE to another account and
  // the new wallet of a REKEY.
  holderOtherAccount: "0x6666666666666666666666666666666666666666",
  issuerAccount: "0x7777777777777777777777777777777777777777",
  provenance: `0x${"66".repeat(32)}`,
  authorityRef: `0x${"77".repeat(32)}`,
  issuerAuthorityRef: `0x${"7e".repeat(32)}`,
  preState: `0x${"88".repeat(32)}`,
  postState: `0x${"99".repeat(32)}`,
  assessmentEvidence: `0x${"aa".repeat(32)}`,
  dependencies: {
    policy: { dependency: "0x000000000000000000000000000000000000a001", runtimeCodeId: `0x${"b1".repeat(32)}`, configurationDigest: `0x${"c1".repeat(32)}`, schema: `0x${"d1".repeat(32)}`, judgesHolders: false, epoch: 1n },
    identity: { dependency: "0x000000000000000000000000000000000000a002", runtimeCodeId: `0x${"b2".repeat(32)}`, configurationDigest: `0x${"c2".repeat(32)}`, schema: `0x${"d1".repeat(32)}`, judgesHolders: true, epoch: 1n },
    settlement: { dependency: "0x000000000000000000000000000000000000a003", runtimeCodeId: `0x${"b3".repeat(32)}`, configurationDigest: `0x${"c3".repeat(32)}`, schema: `0x${"d1".repeat(32)}`, judgesHolders: false, epoch: 1n },
    entitlement: { dependency: "0x000000000000000000000000000000000000a004", runtimeCodeId: `0x${"b4".repeat(32)}`, configurationDigest: `0x${"c4".repeat(32)}`, schema: `0x${"d1".repeat(32)}`, judgesHolders: false, epoch: 1n },
  },
  // The state the holding vectors start from, each independently.
  holdingState: {
    totalSupply: 1000000n,
    balances: {
      "0x2222222222222222222222222222222222222222": 5000n,
      "0x4444444444444444444444444444444444444444": 0n,
      "0x6666666666666666666666666666666666666666": 0n,
    },
  },
};

const kinds = schema.enums.BindingKind.values;
const bindingHashJs = (kind, entry) =>
  keccak256(coder.encode(
    ["bytes32", "uint8", "address", "bytes32", "bytes32", "bytes32", "bool", "uint64"],
    [computed.domain, kind, getAddress(entry.dependency), entry.runtimeCodeId, entry.configurationDigest, entry.schema, entry.judgesHolders, entry.epoch],
  ));
const bindings = {
  policy: bindingHashJs(kinds.POLICY, fixture.dependencies.policy),
  identity: bindingHashJs(kinds.IDENTITY, fixture.dependencies.identity),
  settlement: bindingHashJs(kinds.SETTLEMENT, fixture.dependencies.settlement),
  entitlement: bindingHashJs(kinds.ENTITLEMENT, fixture.dependencies.entitlement),
};
const dependencyRootValue = keccak256(coder.encode(
  ["bytes32", "bytes32", "bytes32", "bytes32", "bytes32", "bytes32"],
  [computed.domain, computed.tags.DEPENDENCY_ROOT, bindings.policy, bindings.identity, bindings.settlement, bindings.entitlement],
));
const dependencyEpoch = 1n;
const actionTuple = tupleType("ActionRequest");
const reversalTuple = tupleType("ReversalRequest");
const holdingTuple = tupleType("HoldingRequest");
const kernelInterface = new Interface([
  `function executeRegulatoryAction(${actionTuple} request) returns (bytes32)`,
  `function executeRegulatoryReversal(${reversalTuple} request) returns (bytes32)`,
  `function executeHoldingOperation(${holdingTuple} request) returns (bytes32)`,
]);
const encodeCommandJs = (tuple, request) =>
  keccak256(coder.encode(["bytes32", "address", "uint256", tuple], [computed.domain, fixture.endpoint, fixture.chainId, request]));
const encodeHoldingJs = (request) =>
  keccak256(coder.encode(
    ["bytes32", "bytes32", "address", "uint256", holdingTuple],
    [computed.domain, computed.tags.HOLDING_OPERATION, fixture.endpoint, fixture.chainId, request],
  ));
const stringify = (value) => {
  if (typeof value === "bigint") return value.toString();
  if (Array.isArray(value)) return value.map(stringify);
  if (value !== null && typeof value === "object") return Object.fromEntries(Object.entries(value).map(([key, entry]) => [key, stringify(entry)]));
  return value;
};

const actionKinds = schema.enums.ActionKind.values;
const reversalKinds = schema.enums.ReversalKind.values;
const holdingKinds = schema.enums.HoldingKind.values;
const validBefore = 281474976710655n;

function baseRequest(action, nonce) {
  return {
    domain: computed.domain,
    actionId: ZeroHash,
    action,
    subject: fixture.subject,
    source: fixture.subject,
    destination: ZeroAddress,
    custodian: ZeroAddress,
    amount: 0n,
    caseId: keccak256(coder.encode(["string", "uint256"], ["case", nonce])),
    dependencyRoot: dependencyRootValue,
    dependencyEpoch,
    provenanceCommitment: fixture.provenance,
    settlementCommitment: ZeroHash,
    proceedsCommitment: ZeroHash,
    entitlementCommitment: ZeroHash,
    authorityRef: fixture.authorityRef,
    authorityEpoch: 1n,
    nonce,
    validAfter: 0n,
    validBefore,
  };
}

const actionFixtures = [
  { name: "FREEZE", build: (r) => ({ ...r, amount: 123n }) },
  { name: "SEIZE", build: (r) => ({ ...r, destination: fixture.custodian, custodian: fixture.custodian, amount: 500n }) },
  { name: "CONFISCATE", build: (r) => ({ ...r, destination: fixture.buyer, amount: 700n }) },
  { name: "LIQUIDATE", build: (r) => ({ ...r, destination: fixture.buyer, amount: 800n, settlementCommitment: `0x${"e1".repeat(32)}`, proceedsCommitment: `0x${"e2".repeat(32)}` }) },
  { name: "RESTRICT", build: (r) => ({ ...r, amount: 0n }) },
  { name: "RECOVER", build: (r) => ({ ...r, destination: fixture.recovered, amount: 900n, entitlementCommitment: `0x${"e3".repeat(32)}` }) },
  {
    // Custody disposition of the SEIZE case: source is the custodian, subject is the declared
    // prior holder, the amount is the encumbered amount, and the authority epoch differs from
    // the dependency epoch so that no two request words carry the same value by accident.
    name: "CONFISCATE-CUSTODY",
    kind: "CONFISCATE",
    build: (r) => ({
      ...r,
      source: fixture.custodian,
      destination: fixture.buyer,
      amount: 500n,
      caseId: keccak256(coder.encode(["string", "uint256"], ["case", 2n])),
      authorityEpoch: 3n,
    }),
  },
];

const receiptHashJs = (input) => keccak256(coder.encode(
  ["bytes32", ...receiptInputFields.map((field) => field.type)],
  [computed.domain, ...receiptInputFields.map((field) => input[field.name])],
));

const actionVectors = actionFixtures.map((entry, index) => {
  const nonce = BigInt(index + 1);
  const kind = entry.kind ?? entry.name;
  const unsigned = entry.build(baseRequest(actionKinds[kind], nonce));
  const actionId = encodeCommandJs(actionTuple, { ...unsigned, actionId: ZeroHash });
  const request = { ...unsigned, actionId };
  const effectiveDestination = kind === "SEIZE" ? request.custodian : request.destination;
  const externalCommitment = kind === "LIQUIDATE"
    ? keccak256(coder.encode(["bytes32", "bytes32"], [request.settlementCommitment, request.proceedsCommitment]))
    : kind === "RECOVER" ? request.entitlementCommitment : ZeroHash;
  const receiptInput = {
    receiptKind: schema.enums.ReceiptKind.values.ACTION,
    commandId: actionId,
    commandKind: request.action,
    parentCommandId: ZeroHash,
    subject: request.subject,
    source: request.source,
    destination: effectiveDestination,
    amount: request.amount,
    caseId: request.caseId,
    authorityRef: request.authorityRef,
    dependencyRoot: request.dependencyRoot,
    provenanceCommitment: request.provenanceCommitment,
    assessmentEvidence: fixture.assessmentEvidence,
    preState: fixture.preState,
    postState: fixture.postState,
    externalCommitment,
  };
  return {
    id: `ACTION-${entry.name}`,
    action: kind,
    path: entry.kind ? "custody disposition" : "direct",
    request: stringify(request),
    actionId,
    commandHash: encodeCommandJs(actionTuple, request),
    calldata: kernelInterface.encodeFunctionData("executeRegulatoryAction", [request]),
    receiptInput: stringify(receiptInput),
    receiptHash: receiptHashJs(receiptInput),
  };
});

// The effective destination of a RELEASE is its destination when nonzero and the declared prior
// holder otherwise; UNFREEZE and UNRESTRICT carry a zero destination.
const reversalFixtures = [
  { name: "UNFREEZE", of: "FREEZE", destination: ZeroAddress, receiptSource: fixture.subject, receiptDestination: fixture.subject },
  { name: "RELEASE", of: "SEIZE", destination: ZeroAddress, receiptSource: fixture.custodian, receiptDestination: fixture.subject },
  { name: "UNRESTRICT", of: "RESTRICT", destination: ZeroAddress, receiptSource: fixture.subject, receiptDestination: fixture.subject },
  { name: "RELEASE-DESTINATION", kind: "RELEASE", of: "SEIZE", destination: fixture.holderOtherAccount, receiptSource: fixture.custodian, receiptDestination: fixture.holderOtherAccount },
];

const reversalVectors = reversalFixtures.map((entry, index) => {
  const kind = entry.kind ?? entry.name;
  const original = actionVectors.find((vector) => vector.action === entry.of);
  const nonce = BigInt(100 + index);
  const unsigned = {
    domain: computed.domain,
    reversalId: ZeroHash,
    actionId: original.actionId,
    reversal: reversalKinds[kind],
    destination: entry.destination,
    dependencyRoot: dependencyRootValue,
    dependencyEpoch,
    provenanceCommitment: `0x${"6f".repeat(32)}`,
    authorityRef: fixture.authorityRef,
    authorityEpoch: 1n,
    nonce,
    validAfter: 0n,
    validBefore,
  };
  const reversalId = encodeCommandJs(reversalTuple, { ...unsigned, reversalId: ZeroHash });
  const request = { ...unsigned, reversalId };
  const receiptInput = {
    receiptKind: schema.enums.ReceiptKind.values.REVERSAL,
    commandId: reversalId,
    commandKind: request.reversal,
    parentCommandId: original.actionId,
    subject: fixture.subject,
    source: entry.receiptSource,
    destination: entry.receiptDestination,
    amount: BigInt(original.request.amount),
    caseId: original.request.caseId,
    authorityRef: request.authorityRef,
    dependencyRoot: request.dependencyRoot,
    provenanceCommitment: request.provenanceCommitment,
    assessmentEvidence: fixture.assessmentEvidence,
    preState: fixture.preState,
    postState: fixture.postState,
    externalCommitment: ZeroHash,
  };
  return {
    id: `REVERSAL-${entry.name}`,
    reversal: kind,
    reverses: original.id,
    request: stringify(request),
    reversalId,
    reversalHash: encodeCommandJs(reversalTuple, request),
    calldata: kernelInterface.encodeFunctionData("executeRegulatoryReversal", [request]),
    receiptInput: stringify(receiptInput),
    receiptHash: receiptHashJs(receiptInput),
  };
});

const stateCommitmentJs = (receipt) => keccak256(coder.encode(
  ["bytes32", ...stateCommitmentFields.map((field) => field.type)],
  [computed.domain, ...stateCommitmentFields.map((field) => receipt[field.name])],
));
const holdingReceiptHashJs = (receipt) => keccak256(coder.encode(
  ["bytes32", "bytes32", ...holdingPreimageFields.map((field) => field.type)],
  [computed.domain, computed.tags.HOLDING_RECEIPT, ...holdingPreimageFields.map((field) => receipt[field.name])],
));
const balanceOf = (account) => (account === ZeroAddress ? 0n : fixture.holdingState.balances[account] ?? 0n);

function holdingRequestOf(operation, nonce, fields) {
  return {
    domain: computed.domain,
    operationId: ZeroHash,
    operation,
    account: ZeroAddress,
    counterparty: ZeroAddress,
    amount: 0n,
    dependencyRoot: dependencyRootValue,
    dependencyEpoch,
    referenceCommitment: ZeroHash,
    authorityRef: fixture.issuerAuthorityRef,
    authorityEpoch: 1n,
    nonce,
    validAfter: 0n,
    validBefore,
    ...fields,
  };
}

const holdingFixtures = [
  {
    name: "ISSUE",
    fields: { account: fixture.buyer, amount: 1000n, referenceCommitment: `0x${"8a".repeat(32)}` },
    evidence: fixture.assessmentEvidence,
  },
  {
    name: "REDEEM",
    fields: { account: fixture.subject, amount: 250n, referenceCommitment: `0x${"8b".repeat(32)}` },
    evidence: ZeroHash,
  },
  {
    // The request amount is the least amount the replacement moves; the whole balance at execution
    // moves, here larger than the request amount, as a stray transfer into the lost wallet makes it.
    name: "REKEY",
    fields: { account: fixture.subject, counterparty: fixture.holderOtherAccount, amount: 4000n, referenceCommitment: `0x${"8c".repeat(32)}` },
    evidence: fixture.assessmentEvidence,
  },
];

const holdingVectors = holdingFixtures.map((entry, index) => {
  const operation = holdingKinds[entry.name];
  const unsigned = holdingRequestOf(operation, BigInt(200 + index), entry.fields);
  const operationId = encodeHoldingJs({ ...unsigned, operationId: ZeroHash });
  const request = { ...unsigned, operationId };
  const supply = fixture.holdingState.totalSupply;
  const accountBefore = balanceOf(request.account);
  const counterpartyBefore = balanceOf(request.counterparty);
  const moved = entry.name === "REKEY" ? accountBefore : request.amount;
  const effects = {
    ISSUE: { account: accountBefore + moved, counterparty: counterpartyBefore, supply: supply + moved },
    REDEEM: { account: accountBefore - moved, counterparty: counterpartyBefore, supply: supply - moved },
    REKEY: { account: accountBefore - moved, counterparty: counterpartyBefore + moved, supply },
  }[entry.name];
  const receipt = {
    operationId,
    operation,
    account: request.account,
    counterparty: request.counterparty,
    amount: moved,
    referenceCommitment: request.referenceCommitment,
    authorityRef: request.authorityRef,
    dependencyRoot: request.dependencyRoot,
    assessmentEvidence: entry.evidence,
    stateCommitment: ZeroHash,
    accountBalanceBefore: accountBefore,
    accountBalanceAfter: effects.account,
    counterpartyBalanceBefore: counterpartyBefore,
    counterpartyBalanceAfter: effects.counterparty,
    totalSupplyBefore: supply,
    totalSupplyAfter: effects.supply,
    receiptHash: ZeroHash,
  };
  receipt.stateCommitment = stateCommitmentJs(receipt);
  receipt.receiptHash = holdingReceiptHashJs(receipt);
  return {
    id: `HOLDING-${entry.name}`,
    operation: entry.name,
    request: stringify(request),
    operationId,
    holdingHash: encodeHoldingJs(request),
    calldata: kernelInterface.encodeFunctionData("executeHoldingOperation", [request]),
    receipt: stringify(receipt),
    stateCommitment: receipt.stateCommitment,
    receiptHash: receipt.receiptHash,
  };
});

// Identifier separation: a reversal request built to share the leading words of the REKEY request
// (the domain, a zero identifier, and the operation code as its third word) derives a different
// identifier; the second preimage word is the holding operation tag for the holding request and the
// endpoint address for the reversal, and the tag is not an address.
const rekeyVector = holdingVectors.find((vector) => vector.id === "HOLDING-REKEY");
const rekeyRequest = {
  ...rekeyVector.request,
  operation: Number(rekeyVector.request.operation),
  amount: BigInt(rekeyVector.request.amount),
  dependencyEpoch: BigInt(rekeyVector.request.dependencyEpoch),
  authorityEpoch: BigInt(rekeyVector.request.authorityEpoch),
  nonce: BigInt(rekeyVector.request.nonce),
  validAfter: BigInt(rekeyVector.request.validAfter),
  validBefore: BigInt(rekeyVector.request.validBefore),
};
const separationReversal = {
  domain: computed.domain,
  reversalId: ZeroHash,
  actionId: `0x${BigInt(rekeyRequest.operation).toString(16).padStart(64, "0")}`,
  reversal: reversalKinds.RELEASE,
  destination: ZeroAddress,
  dependencyRoot: rekeyRequest.dependencyRoot,
  dependencyEpoch: rekeyRequest.dependencyEpoch,
  provenanceCommitment: rekeyRequest.referenceCommitment,
  authorityRef: rekeyRequest.authorityRef,
  authorityEpoch: rekeyRequest.authorityEpoch,
  nonce: rekeyRequest.nonce,
  validAfter: rekeyRequest.validAfter,
  validBefore: rekeyRequest.validBefore,
};
const separationVector = {
  id: "HOLDING-ID-SEPARATION",
  base: "HOLDING-REKEY",
  rule: "the reversal request takes the domain, a zero identifier, the operation code of the holding request as its third word, and the dependency pair, authority, nonce, and validity window of the holding request; the two derived identifiers differ, the holding identifier preimage has 18 words and the reversal identifier preimage 16, and their second words are the holding operation tag and the endpoint address",
  holdingRequest: stringify({ ...rekeyRequest, operationId: ZeroHash }),
  operationId: rekeyVector.operationId,
  reversalRequest: stringify(separationReversal),
  reversalId: encodeCommandJs(reversalTuple, separationReversal),
  sharedLeadingWords: 3,
  holdingPreimageSecondWord: computed.tags.HOLDING_OPERATION,
  reversalPreimageSecondWord: `0x${BigInt(fixture.endpoint).toString(16).padStart(64, "0")}`,
  untaggedOperationDerivation: encodeCommandJs(holdingTuple, { ...rekeyRequest, operationId: ZeroHash }),
};

const freezeVector = actionVectors[0];
const freezeRequest = { ...freezeVector.request, amount: BigInt(freezeVector.request.amount), dependencyEpoch, authorityEpoch: 1n, nonce: 1n, validAfter: 0n, validBefore, action: actionKinds.FREEZE };
const mutatedIds = [
  ["domain", { ...freezeRequest, domain: `0x${"0d".repeat(32)}` }],
  ["action", { ...freezeRequest, action: actionKinds.RESTRICT }],
  ["subject", { ...freezeRequest, subject: fixture.buyer }],
  ["source", { ...freezeRequest, source: fixture.buyer }],
  ["destination", { ...freezeRequest, destination: fixture.buyer }],
  ["custodian", { ...freezeRequest, custodian: fixture.custodian }],
  ["amount", { ...freezeRequest, amount: 124n }],
  ["caseId", { ...freezeRequest, caseId: `0x${"01".repeat(32)}` }],
  ["dependencyRoot", { ...freezeRequest, dependencyRoot: `0x${"02".repeat(32)}` }],
  ["dependencyEpoch", { ...freezeRequest, dependencyEpoch: 2n }],
  ["provenanceCommitment", { ...freezeRequest, provenanceCommitment: `0x${"03".repeat(32)}` }],
  ["settlementCommitment", { ...freezeRequest, settlementCommitment: `0x${"05".repeat(32)}` }],
  ["proceedsCommitment", { ...freezeRequest, proceedsCommitment: `0x${"06".repeat(32)}` }],
  ["entitlementCommitment", { ...freezeRequest, entitlementCommitment: `0x${"07".repeat(32)}` }],
  ["authorityRef", { ...freezeRequest, authorityRef: `0x${"04".repeat(32)}` }],
  ["authorityEpoch", { ...freezeRequest, authorityEpoch: 2n }],
  ["nonce", { ...freezeRequest, nonce: 2n }],
  ["validAfter", { ...freezeRequest, validAfter: 1n }],
  ["validBefore", { ...freezeRequest, validBefore: validBefore - 1n }],
].map(([field, request]) => ({
  field,
  originalValue: String(freezeRequest[field]),
  mutatedValue: String(request[field]),
  derivedActionId: encodeCommandJs(actionTuple, { ...request, actionId: ZeroHash }),
}));

const releaseDestinationVector = reversalVectors.find((vector) => vector.id === "REVERSAL-RELEASE-DESTINATION");
const releaseRequest = {
  ...releaseDestinationVector.request,
  reversalId: ZeroHash,
  reversal: Number(releaseDestinationVector.request.reversal),
  dependencyEpoch,
  authorityEpoch: 1n,
  nonce: BigInt(releaseDestinationVector.request.nonce),
  validAfter: 0n,
  validBefore,
};
const mutatedReversalIds = [
  ["domain", { ...releaseRequest, domain: `0x${"0d".repeat(32)}` }],
  ["actionId", { ...releaseRequest, actionId: `0x${"0e".repeat(32)}` }],
  ["reversal", { ...releaseRequest, reversal: reversalKinds.UNFREEZE }],
  ["destination", { ...releaseRequest, destination: fixture.recovered }],
  ["dependencyRoot", { ...releaseRequest, dependencyRoot: `0x${"02".repeat(32)}` }],
  ["dependencyEpoch", { ...releaseRequest, dependencyEpoch: 2n }],
  ["provenanceCommitment", { ...releaseRequest, provenanceCommitment: `0x${"03".repeat(32)}` }],
  ["authorityRef", { ...releaseRequest, authorityRef: `0x${"04".repeat(32)}` }],
  ["authorityEpoch", { ...releaseRequest, authorityEpoch: 2n }],
  ["nonce", { ...releaseRequest, nonce: releaseRequest.nonce + 1n }],
  ["validAfter", { ...releaseRequest, validAfter: 1n }],
  ["validBefore", { ...releaseRequest, validBefore: validBefore - 1n }],
].map(([field, request]) => ({
  field,
  originalValue: String(releaseRequest[field]),
  mutatedValue: String(request[field]),
  derivedReversalId: encodeCommandJs(reversalTuple, request),
}));

const holdingBaseRequest = { ...rekeyRequest, operationId: ZeroHash };
const mutatedHoldingIds = [
  ["domain", { ...holdingBaseRequest, domain: `0x${"0d".repeat(32)}` }],
  ["operation", { ...holdingBaseRequest, operation: holdingKinds.ISSUE }],
  ["account", { ...holdingBaseRequest, account: fixture.buyer }],
  ["counterparty", { ...holdingBaseRequest, counterparty: fixture.recovered }],
  ["amount", { ...holdingBaseRequest, amount: holdingBaseRequest.amount + 1n }],
  ["dependencyRoot", { ...holdingBaseRequest, dependencyRoot: `0x${"02".repeat(32)}` }],
  ["dependencyEpoch", { ...holdingBaseRequest, dependencyEpoch: 2n }],
  ["referenceCommitment", { ...holdingBaseRequest, referenceCommitment: `0x${"03".repeat(32)}` }],
  ["authorityRef", { ...holdingBaseRequest, authorityRef: `0x${"04".repeat(32)}` }],
  ["authorityEpoch", { ...holdingBaseRequest, authorityEpoch: 2n }],
  ["nonce", { ...holdingBaseRequest, nonce: holdingBaseRequest.nonce + 1n }],
  ["validAfter", { ...holdingBaseRequest, validAfter: 1n }],
  ["validBefore", { ...holdingBaseRequest, validBefore: validBefore - 1n }],
].map(([field, request]) => ({
  field,
  originalValue: String(holdingBaseRequest[field]),
  mutatedValue: String(request[field]),
  derivedOperationId: encodeHoldingJs(request),
}));

const holdingNonceExample = {
  authorityRef: fixture.issuerAuthorityRef,
  authorityEpoch: 1n,
  nonce: 202n,
};
holdingNonceExample.holdingNonceKey = keccak256(coder.encode(
  ["bytes32", "bytes32", "bytes32", "uint64", "uint256"],
  [computed.domain, computed.tags.HOLDING_NONCE, holdingNonceExample.authorityRef, holdingNonceExample.authorityEpoch, holdingNonceExample.nonce],
));

const vectors = {
  schema: `erc-trust-conformance-vectors-v${version}`,
  kernelVersion: version,
  candidateStatus: schema.status.assurance,
  source: schemaPath,
  scenarios: schema.vectors.scenarios,
  overlayCases: schema.vectors.overlayCases,
  constants: {
    domain: computed.domain,
    dependencyRootTag: computed.tags.DEPENDENCY_ROOT,
    tags: computed.tags,
    kernelInterfaceId: computed.interfaceId,
    selectors: computed.selectors,
    profileInterfaceIds: computed.profileInterfaceIds,
    profileSelectors: computed.profileSelectors,
    profileIds: computed.profiles,
    actionCalldataLength: abiJson.calldataLengths.ActionRequest,
    reversalCalldataLength: abiJson.calldataLengths.ReversalRequest,
    holdingCalldataLength: abiJson.calldataLengths.HoldingRequest,
  },
  fixture: stringify({
    endpoint: fixture.endpoint,
    chainId: fixture.chainId,
    dependencies: fixture.dependencies,
    bindingHashes: bindings,
    dependencyRoot: dependencyRootValue,
    dependencyEpoch,
    nonceKeyExample: {
      authorityRef: fixture.authorityRef,
      authorityEpoch: 1n,
      nonce: 1n,
      nonceKey: keccak256(coder.encode(["bytes32", "bytes32", "uint64", "uint256"], [computed.domain, fixture.authorityRef, 1n, 1n])),
    },
    holdingNonceKeyExample: holdingNonceExample,
    issuerAuthority: { authorityRef: fixture.issuerAuthorityRef, account: fixture.issuerAccount, epoch: 1n },
    holderOtherAccount: fixture.holderOtherAccount,
    holdingState: fixture.holdingState,
    observationNote: "preState, postState, and assessmentEvidence are opaque fixture values in these vectors; their preimages are profile-defined and documented by each implementation. The holding vectors take their balances and total supply from holdingState, each independently.",
  }),
  actions: actionVectors,
  reversals: reversalVectors,
  holdings: holdingVectors,
  holdingIdentifierSeparation: separationVector,
  negative: [
    {
      id: "NEG-WRONG-DOMAIN",
      mutation: "request.domain is not the kernel domain",
      expected: "TrustInvalidCommand reason 1",
    },
    {
      id: "NEG-FIELD-BINDING",
      mutation: "change one request field after deriving the identifier (every field except the identifier is covered)",
      base: "ACTION-FREEZE",
      expected: "TrustInvalidCommand reason 2 for every mutated field except domain, which the domain rule rejects first with reason 1; every mutation below yields a different derived identifier",
      rule: "each entry mutates exactly one field of the base request from originalValue to mutatedValue, re-derives the identifier with the identifier zeroed, and records the result",
      mutatedDerivedActionIds: mutatedIds,
      reversalBase: "REVERSAL-RELEASE-DESTINATION",
      mutatedDerivedReversalIds: mutatedReversalIds,
      holdingBase: "HOLDING-REKEY",
      mutatedDerivedOperationIds: mutatedHoldingIds,
    },
    {
      id: "NEG-STALE-DEPENDENCY",
      mutation: "any of the four dependencies is rebound after the request was built",
      expected: "TrustInvalidCommand reason 5 because dependencyRoot and dependencyEpoch no longer match",
    },
    {
      id: "NEG-CASE-CONFLICT",
      mutation: "FREEZE or RESTRICT using the case identifier of an open case of a different subject or family; or a disposition using the identifier of an open overlay case",
      expected: "TrustInvalidCommand reason 10 and full-state stutter",
    },
    {
      id: "NEG-TERMINAL",
      mutation: "any action or reversal against a TERMINAL case",
      expected: "TrustTerminal(caseId) and full-state stutter",
    },
    {
      id: "NEG-REPLAY",
      mutation: "submit an applied command again, or reuse its nonce under the same authority epoch",
      expected: "TrustReplay and full-state stutter",
    },
    {
      id: "NEG-RECEIPT-KIND",
      mutation: "recompute a REVERSAL receipt with receiptKind ACTION",
      expected: "different receiptHash; receipt kinds are domain separated",
      example: {
        reversalReceiptHash: reversalVectors[0].receiptHash,
        sameFieldsWithActionKind: receiptHashJs({
          ...Object.fromEntries(receiptInputFields.map((field) => [field.name, reversalVectors[0].receiptInput[field.name]])),
          receiptKind: schema.enums.ReceiptKind.values.ACTION,
        }),
      },
    },
    {
      id: "NEG-DESTINATION-SHAPE",
      mutation: "a nonzero destination on UNFREEZE or UNRESTRICT, or a RELEASE whose nonzero destination is the custodian or the declared prior holder",
      expected: "TrustInvalidCommand reason 6 and full-state stutter",
    },
    {
      id: "NEG-HOLDER-JUDGMENT",
      mutation: "a RELEASE with a nonzero destination, or a REKEY, on an endpoint whose IDENTITY dependency lacks judgesHolders(), reverts on it, or returns another value",
      expected: "TrustInvalidCommand reason 6 and full-state stutter",
    },
    {
      id: "NEG-HOLDING-ROLE",
      mutation: "a REKEY from or to the endpoint or the custodian of an active custody record, or to the same wallet",
      expected: "TrustInvalidCommand reason 6 and full-state stutter",
    },
    {
      id: "NEG-HOLDING-REPLAY",
      mutation: "submit an applied holding request again, or reuse its holding nonce under the same issuer authority epoch",
      expected: "TrustReplay with the operationId or the holdingNonceKey, and full-state stutter",
      example: stringify(holdingNonceExample),
    },
    {
      id: "NEG-ISSUER-AUTHORITY",
      mutation: "an account other than the one registered for the request's issuer authorityRef, including a registered command authority, submits a holding request",
      expected: "TrustUnauthorized and full-state stutter",
    },
    {
      id: "NEG-HOLDING-TARGET",
      mutation: "an ISSUE to or a REDEEM from a restricted account, or a REKEY from a wallet with a restriction, a frozen target, a live overlay head, or custody backing, or to a wallet with a restriction, a frozen target, or a live overlay head",
      expected: "TrustInvalidCommand reason 14 and full-state stutter; a wallet whose custody backing it holds as the custodian of an active custody record fails the role rule first, with reason 6 (NEG-HOLDING-ROLE)",
    },
    {
      id: "NEG-HOLDING-AMOUNT",
      mutation: "a REDEEM above the ordinary capacity of its account, an ISSUE that would overflow the total supply, or a REKEY whose wallet holds less than amount at execution",
      expected: "TrustInvalidCommand reason 15 and full-state stutter",
    },
  ],
};

const receiptJsonSchema = {
  $schema: "https://json-schema.org/draft/2020-12/schema",
  $id: "receipt.schema.json",
  title: `ERC-TRUST kernel version ${version} canonical receipt`,
  description: `Generated from ${schemaPath}. The object contains every field of TrustKernelTypes.Receipt in canonical order.`,
  type: "object",
  additionalProperties: false,
  required: schema.structs.Receipt.fields.map((field) => field.name),
  properties: Object.fromEntries(schema.structs.Receipt.fields.map((field) => {
    if (["subject", "source", "destination"].includes(field.name)) return [field.name, { $ref: "#/$defs/address" }];
    if (field.name === "amount") return [field.name, { $ref: "#/$defs/uintString" }];
    if (field.name === "receiptKind") return [field.name, { type: "integer", enum: [1, 2] }];
    if (field.name === "commandKind") return [field.name, { type: "integer", minimum: 0, maximum: 5 }];
    return [field.name, { $ref: "#/$defs/bytes32" }];
  })),
  allOf: [
    {
      if: { properties: { receiptKind: { type: "integer", const: schema.enums.ReceiptKind.values.ACTION } }, required: ["receiptKind"] },
      then: {
        properties: {
          commandKind: { type: "integer", maximum: Math.max(...Object.values(schema.enums.ActionKind.values)) },
          parentCommandId: { type: "string", const: ZeroHash },
        },
      },
    },
    {
      if: { properties: { receiptKind: { type: "integer", const: schema.enums.ReceiptKind.values.REVERSAL } }, required: ["receiptKind"] },
      then: {
        properties: {
          commandKind: { type: "integer", maximum: Math.max(...Object.values(schema.enums.ReversalKind.values)) },
          parentCommandId: { type: "string", not: { const: ZeroHash } },
        },
      },
    },
  ],
  $defs: {
    bytes32: { type: "string", pattern: "^0x[0-9a-fA-F]{64}$" },
    address: { type: "string", pattern: "^0x[0-9a-fA-F]{40}$" },
    uintString: { type: "string", pattern: "^(0|[1-9][0-9]*)$" },
  },
};

const uintFields = new Set(holdingReceiptFields.filter((field) => field.type === "uint256").map((field) => field.name));
const holdingReceiptJsonSchema = {
  $schema: "https://json-schema.org/draft/2020-12/schema",
  $id: "holding-receipt.schema.json",
  title: `ERC-TRUST kernel version ${version} holding receipt`,
  description: `Generated from ${schemaPath}. The object contains every field of TrustKernelTypes.HoldingReceipt in declared order, as HoldingOperationApplied carries them. receiptHash is hashes.holdingReceiptHash over the domain, the holding receipt tag, and the first ten fields; stateCommitment is hashes.stateCommitment over the domain and the next six.`,
  type: "object",
  additionalProperties: false,
  required: holdingReceiptFields.map((field) => field.name),
  properties: Object.fromEntries(holdingReceiptFields.map((field) => {
    if (field.type === "address") return [field.name, { $ref: "#/$defs/address" }];
    if (uintFields.has(field.name)) return [field.name, { $ref: "#/$defs/uintString" }];
    if (field.name === "operation") return [field.name, { type: "integer", enum: Object.values(holdingKinds) }];
    return [field.name, { $ref: "#/$defs/bytes32" }];
  })),
  allOf: [
    {
      if: { properties: { operation: { type: "integer", enum: [holdingKinds.ISSUE, holdingKinds.REDEEM] } }, required: ["operation"] },
      then: {
        properties: {
          counterparty: { type: "string", const: ZeroAddress },
          counterpartyBalanceBefore: { type: "string", const: "0" },
          counterpartyBalanceAfter: { type: "string", const: "0" },
        },
      },
    },
    {
      if: { properties: { operation: { type: "integer", const: holdingKinds.REDEEM } }, required: ["operation"] },
      then: { properties: { assessmentEvidence: { type: "string", const: ZeroHash } } },
    },
    {
      if: { properties: { operation: { type: "integer", const: holdingKinds.REKEY } }, required: ["operation"] },
      then: { properties: { counterparty: { not: { const: ZeroAddress } } } },
    },
  ],
  $defs: receiptJsonSchema.$defs,
};

// ---------------------------------------------------------------------------
// Emit or check
// ---------------------------------------------------------------------------

const outputs = [
  ["spec/generated/IERCTrustKernel.sol", solidity],
  ["implementation/src/generated/IERCTrustKernel.sol", solidity],
  [`spec/generated/kernel-v${version}-abi.json`, `${JSON.stringify(abiJson, null, 2)}\n`],
  [`spec/generated/kernel-v${version}.md`, markdown],
  [`sdk/src/kernel-v${version}.ts`, typescript],
  [`vectors/conformance-v${version}.json`, `${JSON.stringify(vectors, null, 2)}\n`],
  ["schemas/receipt.schema.json", `${JSON.stringify(receiptJsonSchema, null, 2)}\n`],
  ["schemas/holding-receipt.schema.json", `${JSON.stringify(holdingReceiptJsonSchema, null, 2)}\n`],
];

if (failures.length) {
  for (const failure of failures) console.error(failure);
  process.exit(1);
}

if (checkMode) {
  for (const [path, text] of outputs) {
    const absolute = resolve(root, path);
    if (!existsSync(absolute)) {
      fail(`missing generated artifact: ${path}`);
      continue;
    }
    if (readFileSync(absolute, "utf8").replace(/\r\n?/g, "\n") !== text) fail(`generated artifact drift: ${path}`);
  }
  if (failures.length) {
    for (const failure of failures) console.error(failure);
    process.exit(1);
  }
  console.log(`normative kernel generation PASS: ${outputs.length} artifacts match ${schemaPath} (interface ${computed.interfaceId})`);
} else {
  for (const [path, text] of outputs) {
    mkdirSync(dirname(resolve(root, path)), { recursive: true });
    writeFileSync(resolve(root, path), text, "utf8");
  }
  console.log(`normative kernel generated: ${outputs.map(([path]) => path).join(", ")} (interface ${computed.interfaceId})`);
}
