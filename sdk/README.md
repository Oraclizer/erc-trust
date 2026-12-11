# ERC-TRUST operator SDK

This candidate package provides deterministic, side-effect-free helpers for:

- action, reversal, and holding operation identifiers;
- canonical command, reversal, holding, dependency, and receipt hashes,
  including the holding receipt and its state commitment;
- kernel version 4 calldata, including the holding operations;
- address checksum normalization.

It does not submit transactions, manage or store keys, decide legal authority,
fetch policy or identity data, validate a deployment, or attest external
facts.

> [!WARNING]
> Unaudited and not for production. The SDK is a convenience implementation,
> not an independent security boundary.

## Requirements

- Node.js `24.14.0`
- pnpm `11.9.0`

```bash
corepack enable
corepack prepare pnpm@11.9.0 --activate
pnpm install --frozen-lockfile --ignore-scripts
pnpm test
```

## Example

```ts
import {
  ActionKind,
  KERNEL_DOMAIN,
  deriveActionId,
  encodeAction,
} from "@oraclizer/erc-trust-sdk";

const unsignedRequest = {
  domain: KERNEL_DOMAIN,
  actionId: "0x" + "00".repeat(32),
  action: ActionKind.FREEZE,
  // Provide every other field from the selected deployment profile and case.
};

const actionId = deriveActionId(tokenAddress, chainId, unsignedRequest);
const request = { ...unsignedRequest, actionId };
const calldata = encodeAction(request);
```

The package root exports kernel version 4. Earlier helpers are available
at the `./v3`, `./v2`, and `./v1` subpaths.

`PROFILE_IDS["erc3643-partial"]` is the identifier of the ERC-3643 Partial
profile, whose descriptor is `PARTIAL` with `full = false`.
`PROFILE_IDS["erc3643-verified-full"]` identifies the sealed ERC-3643
profile. A deployment reports its live conditions in `trustProfile()`.

```ts
import { KERNEL_DOMAIN as KERNEL_V2_DOMAIN } from "@oraclizer/erc-trust-sdk/v2";
import {
  TRUST_DOMAIN,
  actionReceiptHash,
} from "@oraclizer/erc-trust-sdk/v1";
```

A holding operation is derived and encoded the same way, and its receipt is
recomputed from the fields of the `HoldingOperationApplied` event:

```ts
import {
  HoldingKind,
  KERNEL_DOMAIN,
  deriveHoldingOperationId,
  encodeHoldingOperation,
  holdingReceiptHash,
} from "@oraclizer/erc-trust-sdk";

const unsignedHolding = {
  domain: KERNEL_DOMAIN,
  operationId: "0x" + "00".repeat(32),
  operation: HoldingKind.REKEY,
  // Provide every other field from the issuer's register entry and instruction.
};

const operationId = deriveHoldingOperationId(tokenAddress, chainId, unsignedHolding);
const holdingCalldata = encodeHoldingOperation({ ...unsignedHolding, operationId });
// After execution, holdingReceiptHash over the event's fields equals its receiptHash.
```

## Integration rules

- Populate all fields. Action-specific zero and nonzero requirements are
  security-relevant.
- Derive IDs from the actual chain ID and deployed contract address.
- Bind the current authority and epoch, the dependency root and epoch,
  nonce, validity, and action-specific commitments before encoding.
- Compare results against the repository's
  [kernel version 4 vectors](https://github.com/Oraclizer/erc-trust/blob/main/vectors/conformance-v4.json).
  The explicit `./v2` subpath is compared with the preserved
  [kernel version 2 vectors](https://github.com/Oraclizer/erc-trust/blob/main/vectors/conformance-v2.json),
  and `./v1` with the preserved
  [kernel version 1 vectors](https://github.com/Oraclizer/erc-trust/blob/main/vectors/conformance-v1.json).
- Recompute the stored receipt and emitted receipt hash independently.
- Never treat SDK output as proof that an upstream fact or authority is valid.

See the repository
[integration guide](https://github.com/Oraclizer/erc-trust/blob/main/docs/INTEGRATION.md)
for the complete request and failure lifecycle.

## Package entry points

The package root re-exports `src/kernel-v3.ts`, generated from
`spec/erc-trust-kernel-v4.json`. It provides the version 4 identifiers,
command and holding hashes, dependency root, binding hash with the holder
judgment, the command and holding nonce keys, calldata, the unified action and
reversal receipt hash, and the holding receipt hash with its state
commitment. `./v2` re-exports the kernel version 2 helpers byte for byte from
`src/kernel-v2.ts`, generated from `spec/erc-trust-kernel-v2.json`, which is
kept as history. `./v1` preserves the historical candidate 2 helper surface.
Neither subpath is the package default.

Version `0.4.0-candidate.1` uses the version 4 domain. Select helpers
using the endpoint's `trustProfile().standardVersion`, since versions 3
and 4 use the same ERC-165 interface identifier. Use
`@oraclizer/erc-trust-sdk/v3` for version 3 endpoints.
