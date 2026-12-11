// SPDX-License-Identifier: BSD-3-Clause

import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { dirname, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import Ajv2020 from "../sdk/node_modules/ajv/dist/2020.js";

const root = resolve(dirname(fileURLToPath(import.meta.url)), "..");
const readJson = (path) => JSON.parse(readFileSync(resolve(root, path), "utf8"));
const schema = readJson("schemas/receipt.schema.json");
const kernel = readJson("spec/erc-trust-kernel-v4.json");
const vectors = readJson("vectors/conformance-v4.json");
const holdingSchema = readJson("schemas/holding-receipt.schema.json");
const solidity = readFileSync(resolve(root, "implementation/src/generated/IERCTrustKernel.sol"), "utf8");
const validate = new Ajv2020({ allErrors: true, strict: true }).compile(schema);

const structMatch = solidity.match(/struct Receipt \{([\s\S]*?)\n    \}/);
assert.ok(structMatch, "generated Solidity Receipt struct not found");
const solidityFields = [...structMatch[1].matchAll(/^\s+([^/\n;]+)\s+(\w+);$/gm)]
  .map((match) => ({ type: match[1].trim(), name: match[2] }));
const kernelFields = kernel.structs.Receipt.fields.map((field) => ({
  type: field.enum ? `TrustKernelTypes.${field.enum}` : field.type,
  name: field.name,
}));
assert.deepEqual(solidityFields, kernelFields, "generated Solidity Receipt type/name order must equal the machine source");
assert.deepEqual(schema.required, kernelFields.map((field) => field.name), "schema field order must equal the machine source");
assert.deepEqual(Object.keys(schema.properties), kernelFields.map((field) => field.name), "schema property order must equal the machine source");
assert.equal(solidityFields.length, 17);

const receipts = [
  ...vectors.actions.map((vector) => ({ ...vector.receiptInput, receiptHash: vector.receiptHash })),
  ...vectors.reversals.map((vector) => ({ ...vector.receiptInput, receiptHash: vector.receiptHash })),
].map((receipt) => ({ ...receipt, receiptKind: Number(receipt.receiptKind), commandKind: Number(receipt.commandKind) }));

for (const [index, receipt] of receipts.entries()) {
  assert.equal(validate(receipt), true, `vector receipt ${index}: ${JSON.stringify(validate.errors)}`);
}

const base = receipts[0];
const missing = { ...base };
delete missing.dependencyRoot;
for (const invalid of [
  missing,
  { ...base, legacyPolicyBinding: base.dependencyRoot },
  { ...base, receiptKind: 0 },
  { ...base, amount: "01" },
  { ...base, parentCommandId: `0x${"11".repeat(32)}` },
  { ...receipts.at(-1), commandKind: 5 },
  { ...receipts.at(-1), parentCommandId: `0x${"00".repeat(32)}` },
]) {
  assert.equal(validate(invalid), false, `negative receipt unexpectedly validated: ${JSON.stringify(invalid)}`);
}

// Holding receipts: the schema, the generated Solidity struct, and the machine source list the same
// fields in the same order, and every holding vector's receipt validates.
const validateHolding = new Ajv2020({ allErrors: true, strict: true }).compile(holdingSchema);
const holdingMatch = solidity.match(/struct HoldingReceipt \{([\s\S]*?)\n    \}/);
assert.ok(holdingMatch, "generated Solidity HoldingReceipt struct not found");
const holdingSolidityFields = [...holdingMatch[1].matchAll(/^\s+([^/\n;]+)\s+(\w+);$/gm)]
  .map((match) => ({ type: match[1].trim(), name: match[2] }));
const holdingKernelFields = kernel.structs.HoldingReceipt.fields.map((field) => ({
  type: field.enum ? `TrustKernelTypes.${field.enum}` : field.type,
  name: field.name,
}));
assert.deepEqual(holdingSolidityFields, holdingKernelFields, "generated Solidity HoldingReceipt type/name order must equal the machine source");
assert.deepEqual(holdingSchema.required, holdingKernelFields.map((field) => field.name), "holding schema field order must equal the machine source");
assert.deepEqual(Object.keys(holdingSchema.properties), holdingKernelFields.map((field) => field.name), "holding schema property order must equal the machine source");
assert.equal(holdingSolidityFields.length, 17);
const holdingReceipts = vectors.holdings.map((vector) => ({ ...vector.receipt, operation: Number(vector.receipt.operation) }));
for (const [index, receipt] of holdingReceipts.entries()) {
  assert.equal(validateHolding(receipt), true, `holding vector receipt ${index}: ${JSON.stringify(validateHolding.errors)}`);
}
const holdingBase = holdingReceipts[0];
const holdingMissing = { ...holdingBase };
delete holdingMissing.stateCommitment;
for (const invalid of [
  holdingMissing,
  { ...holdingBase, operation: 3 },
  { ...holdingBase, amount: "01" },
  { ...holdingBase, counterparty: "0x1" },
  { ...holdingBase, receiptKind: 1 },
]) {
  assert.equal(validateHolding(invalid), false, `negative holding receipt unexpectedly validated: ${JSON.stringify(invalid)}`);
}

console.log(`receipt schema consumer PASS: ${receipts.length} command and ${holdingReceipts.length} holding vectors, ${solidityFields.length} and ${holdingSolidityFields.length} generated Solidity fields`);
