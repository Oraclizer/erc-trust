// SPDX-License-Identifier: BSD-3-Clause

import assert from "node:assert/strict";
import test from "node:test";
import {
  HOLDER_JUDGMENT_TAG,
  HoldingKind,
  KERNEL_DOMAIN,
  KERNEL_INTERFACE_ID,
  KERNEL_VERSION,
  PROFILE_IDS,
  PROFILE_INTERFACE_IDS,
  ProfileKind,
  ReceiptKind,
} from "./index.js";
import * as kernelV2 from "./kernel-v2.js";

test("the package root exposes kernel version 3", () => {
  assert.equal(KERNEL_VERSION, 3);
  assert.equal(KERNEL_DOMAIN, "0xc1205eb517535009f0bdeb78ad58880f96ec74a4d0c4c2094e4256ebee1f334e");
  assert.equal(KERNEL_INTERFACE_ID, "0xebfbf04b");
  assert.equal(PROFILE_INTERFACE_IDS.IERCTrustNativeRoute, "0x6e88c14c");
  assert.equal(PROFILE_INTERFACE_IDS.ITrustBoundDependency, "0xb2306fd2");
  assert.equal(PROFILE_INTERFACE_IDS.ITrustHolderJudgment, "0x2202353c");
  assert.equal(PROFILE_INTERFACE_IDS.IERCTrustHolding, "0x4d3937e7");
  assert.equal(HOLDER_JUDGMENT_TAG, "0x28b5c3408f697bc6c9d1225a0ce7e1da03a68236eb72dd97dded360f11356d57");
  assert.deepEqual(Object.keys(PROFILE_IDS).sort(), ["erc3643-partial", "erc3643-verified-full", "native-full"]);
  assert.equal(PROFILE_IDS["native-full"], "0xb309d1b48326667257e278340c7f093662c85ab163fde64e1f53e01d7283d216");
  assert.equal(PROFILE_IDS["erc3643-partial"], "0x528aac5d6aac22de67f9b04eec2e4c070b0161ad31d683307aa7ee05e2627447");
  assert.equal(PROFILE_IDS["erc3643-verified-full"], "0x199ef9663081ffcbdf517b3bf06105bfa54b6c6e0de13b114125775832517536");
  assert.equal(ProfileKind.PARTIAL, 3);
  assert.equal(ReceiptKind.ACTION, 1);
  assert.equal(ReceiptKind.REVERSAL, 2);
  assert.equal(HoldingKind.REKEY, 2);
});

test("the kernel version 2 helpers stay available beside the root", () => {
  assert.equal(kernelV2.KERNEL_VERSION, 2);
  assert.equal(kernelV2.KERNEL_INTERFACE_ID, "0x2b020308");
  assert.notEqual(kernelV2.KERNEL_DOMAIN, KERNEL_DOMAIN);
});
