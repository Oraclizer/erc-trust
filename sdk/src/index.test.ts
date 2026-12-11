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

test("the package root exposes kernel version 4", () => {
  assert.equal(KERNEL_VERSION, 4);
  assert.equal(KERNEL_DOMAIN, "0xb0bb91ff64c88f9371b981ca2117a4026b53484f2938d0267199c9341f920589");
  assert.equal(KERNEL_INTERFACE_ID, "0xebfbf04b");
  assert.equal(PROFILE_INTERFACE_IDS.IERCTrustNativeRoute, "0x6e88c14c");
  assert.equal(PROFILE_INTERFACE_IDS.ITrustBoundDependency, "0xb2306fd2");
  assert.equal(PROFILE_INTERFACE_IDS.ITrustHolderJudgment, "0x2202353c");
  assert.equal(PROFILE_INTERFACE_IDS.IERCTrustHolding, "0x4d3937e7");
  assert.equal(HOLDER_JUDGMENT_TAG, "0x8d94c7fb3bff2f77c993fd1c2f90b71b3954a7231379fa45bd88408b22e5cf78");
  assert.deepEqual(Object.keys(PROFILE_IDS).sort(), ["erc3643-partial", "erc3643-verified-full", "native-full"]);
  assert.equal(PROFILE_IDS["native-full"], "0x3d93a8e9d721668f3c5c933d29e0fb6a266d2347d55afeb50d3bfd5d2b86ae5b");
  assert.equal(PROFILE_IDS["erc3643-partial"], "0x1b8b83805ecd10e3947262217d3ffc10aaf7b87468dddefe93258b9bb87cee8f");
  assert.equal(PROFILE_IDS["erc3643-verified-full"], "0x2c45cf77233db5050ab15e91724a48286aa2a514f55187f854865c119190f8cc");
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
