# Integration guide

This guide is for evaluating and reproducing the unaudited reference
candidate. It is not a deployment runbook.

> [!WARNING]
> **Unaudited. Not for production.** Do not use this candidate with
> production assets. No audit, deployment, proxy, migration, signer, relayer,
> monitoring, or incident-response system is included.

## 1. Reproduce the candidate

Use the exact toolchain recorded in
[`evidence/release-manifest.json`](../evidence/release-manifest.json):

- Foundry `1.7.1`
- Solidity `0.8.36`
- Node.js `24.14.0`
- pnpm `11.9.0`

```bash
forge fmt --check
forge build --sizes
forge test --fuzz-runs 256 -vv
forge lint

corepack enable
corepack prepare pnpm@11.9.0 --activate
pnpm --dir sdk install --frozen-lockfile --ignore-scripts
pnpm --dir sdk test
```

Then verify the generated artifacts, the evidence bindings, and the public
surface:

```bash
node scripts/generate-normative-kernel.mjs --check
forge build
node scripts/generate-release-manifest.mjs
node scripts/verify-release.mjs --mode=pr
node scripts/verify-trust12-anchor.mjs
node scripts/verify-current-profile-release-v3.mjs
node scripts/verify-obligation-ledger-v3.mjs
node scripts/verify-links.mjs
node scripts/verify-public-surface.mjs
node scripts/verify-repository-health.mjs
```

`forge build --sizes` is a release gate. The release manifest records the
native TrustToken runtime and its EIP-170 margin. The deterministic build
receipt (`evidence/deterministic-build.json`) binds those of the TRUST 1.2
anchor commit. Every change reruns the size gate, the tests, the
abstract-model proofs, the mutation anchors, the obligation ledger, and the
manifest, and a change to the mutation inputs reruns the whole mutation
campaign. The runtime bridge, the runtime binding, and the other
bytecode-level evidence for changed source are recorded once, at the Last
Call freeze; [CONTRIBUTING.md](../CONTRIBUTING.md) lists every check.

## 2. Select and bind a profile

Do not infer a profile from a token name or an interface probe. Read
`trustProfile()` and apply the [profile rules](PROFILES.md):

- Native Full requires the exact immutable implementation and its four bound
  read-only dependencies.
- An ERC-3643 Partial endpoint reports the exact Partial profile identifier,
  `profileKind = PARTIAL`, and `full = false`.
- ERC-3643 Verified Full requires a fresh T-REX 5.0.1 suite, atomically sealed
  by its governor with the pinned implementations, empty identity factory, and
  TRUST modules. Confirm the evidence bound to a deployment before relying on
  the declaration. Existing T-REX suite imports are Partial.

The current deployment and entry points are described in
[T-REX 5.0.1 adapter profiles](ERC3643-V5.md). The earlier Partial and hook
implementations of the TRUST 1.2 anchor are described in
[this guide at that commit](https://github.com/Oraclizer/erc-trust/blob/af5a5c6ff96b6f41f6d5d232b9822840a8dc9da8/docs/INTEGRATION.md).

This repository provides no deployable address or deployment manifest. An
integrator evaluating a deployment must create a separate manifest and bind
the exact commit, source-tree root, compiler settings, bytecode, chain,
addresses, roles, constructor inputs, bindings, and evidence package.

## 3. Construct a typed request

Every value of the wire format is defined by the machine-readable kernel
source (`spec/erc-trust-kernel-v3.json`, kernel version 3) and rendered in
`spec/generated/kernel-v3.md`. An action request contains:

| Field group | Purpose |
| --- | --- |
| `domain`, `actionId`, `action` | Protocol separation, deterministic identity, and typed meaning |
| `subject`, `source`, `destination`, `custodian`, `amount`, `caseId` | Action-specific state transition and the case the command belongs to |
| `dependencyRoot`, `dependencyEpoch` | The endpoint's current dependency state, read from `dependencyState()` |
| `provenanceCommitment` | The evidence record the command binds |
| `settlementCommitment`, `proceedsCommitment`, `entitlementCommitment` | Action-specific external inputs (`LIQUIDATE` and `RECOVER`) |
| `authorityRef`, `authorityEpoch` | The authority and its current epoch |
| `nonce`, `validAfter`, `validBefore` | Replay and validity controls |

A reversal request carries the reversed `actionId`, the reversal kind, a
`destination`, the dependency pair, the provenance commitment, the authority,
the nonce, and the validity window (13 words, 420 bytes of calldata). The
`destination` is zero for `UNFREEZE` and `UNRESTRICT`. For `RELEASE`, zero
returns the seized tokens to the declared prior holder, and a nonzero value
names another account of the same holder; the endpoint admits it only when it
differs from the custodian and the declared prior holder and the endpoint's
`IDENTITY` binding declares that it judges holders, and the `IDENTITY`
binding is then consulted about that account. The receipt and the case keep
naming the declared prior holder as the subject.

A holding request, on an endpoint that implements `IERCTrustHolding`, carries:

| Field group | Purpose |
| --- | --- |
| `domain`, `operationId`, `operation` | Protocol separation, deterministic identity, and `ISSUE`, `REDEEM`, or `REKEY` |
| `account`, `counterparty`, `amount` | The account issued to or redeemed from, or the old wallet; the new wallet of a `REKEY` (zero otherwise); the amount, which for a `REKEY` is the least balance the old wallet must hold, since the whole balance moves |
| `dependencyRoot`, `dependencyEpoch` | The endpoint's current dependency state |
| `referenceCommitment` | The off-chain instruction the operation executes |
| `authorityRef`, `authorityEpoch` | The issuer authority and its current epoch, from the issuer register |
| `nonce`, `validAfter`, `validBefore` | Replay and validity controls; holding nonces are apart from command nonces |

Start from a vector in
[`vectors/conformance-v3.json`](../vectors/conformance-v3.json), not from a
partially populated object: the field rules require some fields to be zero
and others to be nonzero, and a request that is not in canonical form (a
wrong calldata length, a field with bits outside its declared width, an enum
value out of range, or a nonzero call value) is rejected, and the revert data
of that rejection is not specified.

The generated TypeScript helpers in `sdk/src/kernel-v3.ts` derive
identifiers, hashes, and calldata for kernel version 3:

```ts
import {
  ActionKind,
  KERNEL_DOMAIN,
  deriveActionId,
  encodeAction,
} from "@oraclizer/erc-trust-sdk";

const unsigned = {
  domain: KERNEL_DOMAIN,
  actionId: "0x" + "00".repeat(32),
  action: ActionKind.FREEZE,
  // Supply every remaining field from the selected profile, case, and dependencyState().
};

const actionId = deriveActionId(endpointAddress, chainId, unsigned);
const request = { ...unsigned, actionId };
const calldata = encodeAction(request);
```

The package root exports the kernel version 3 helpers, including
`deriveHoldingOperationId`, `encodeHoldingOperation`, and
`holdingReceiptHash`. The kernel version 2 helpers are available from the
explicit `@oraclizer/erc-trust-sdk/v2` subpath and the historical kernel
version 1 helpers from `@oraclizer/erc-trust-sdk/v1`. A pack-install smoke
verifies the installed package root against the version 3 conformance vectors
and the `./v2` subpath against the version 2 vectors.
The SDK does not decide authority, obtain facts, manage keys, submit a
transaction, or validate a deployment.

## 4. Submit only through a canonical entrypoint

| Intent | Entrypoint |
| --- | --- |
| Native action | `executeRegulatoryAction` |
| Native reversal | `executeRegulatoryReversal` |
| Native ERC-7943 exact-use route | `executeERC7943Action`, `executeERC7943Reversal` |
| Typed holding operation (`IERCTrustHolding`) | `executeHoldingOperation` |

Never call `setFrozenTokens` or `forcedTransfer` as an operator shortcut. The
native reference rejects raw calls unless a canonical wrapper has created an
exact-use, same-transaction ticket.

Before submission, independently confirm:

- that the calldata is the canonical encoding produced from the kernel types
  and that the call sends zero value;
- the chain ID and endpoint address used to derive the command identifier;
- the account currently registered for the authority and its epoch;
- the current `dependencyState()` pair, which every command must carry;
- the validity window and an unused nonce under the current authority epoch;
- the case: an open case of the right family, a live head for a reversal, an
  active custody record for `RELEASE` or a custody disposition, and no
  terminal case;
- all action-specific commitments and the exact address and amount shape;
- that the profile still satisfies its Full or Partial declaration;
- for a holding operation: the account registered for the issuer authority
  and its epoch in the issuer register, an unused holding nonce, and the
  wallet state the operation requires. A wallet that a freeze or a
  restriction holds is replaced only by lifting the effect, replacing the
  wallet, and imposing the effect again on the new wallet in one
  transaction from an account registered in both registers.

## 5. Interpret failures

The meanings below hold for a request in canonical form that is not rejected
as a reentrant call. A request that is not in canonical form can revert with
empty data, with any error below, or with other data, so confirm the encoding
and a zero call value before interpreting an error.

| Failure | Meaning | Operator response |
| --- | --- | --- |
| `TrustInvalidCommand` (reason class 1) | Domain, identifier, window, authority epoch, dependency pair, field rule, or a case, custody, entitlement, pairing, live-head, freeze-direction, or no-change rule failed; the reason names the earliest failing check. Reason 6 also covers a destination rule of a reversal and the field and role rules of a holding operation; reason 14 is a holding target that carries regulatory state the operation forbids, and reason 15 a holding amount that is not available | Rebuild from the current state; do not retry unchanged |
| `TrustUnauthorized`, `TrustReplay` | The caller is not the registered authority (the issuer authority for a holding operation), or the command or operation identifier or the nonce tuple was already consumed | Investigate authority state; never bypass |
| `TrustRejected` (class 100) | A completed assessment denied the command | Treat as denied |
| `TrustOperationalFailure` (classes 200, 300, 400) | A bound dependency, the sealed topology, or an upstream call was unavailable, malformed, stale, or inconsistent | Stop and repair the dependency or topology |
| `TrustConsultationGasShortfall` (native) | At a call to a bound dependency (a consultation), the gas left was below `gasRequired`, the 109,588 gas the endpoint needs at that point to give the dependency its documented 100,000. `gasRequired` is measured at the consultation, not at the start of the transaction; the transaction needs more, because it also pays for the work before the consultation. No dependency was found at fault and nothing changed. The `trustProfile()` view consults every dependency and reverts with this error when it is called with too little gas | Retry with more gas |
| `TrustRouteMismatch` | A sensitive ERC-7943 selector lacked the exact ticket | Use the canonical typed wrapper |
| `TrustTerminal` | The case is terminal | Do not attempt another command in that case |
| any revert of a non-canonical request | Wrong calldata length, dirty bits, an enum out of range, or a nonzero call value; the revert data is not specified and can be empty, any error above, or other data | Re-encode from the canonical types, send zero value, and only then interpret an error |

Every one of these paths is a full-state stutter: the call leaves the
endpoint exactly as it was and consumes nothing. The rejection of a request
that is not in canonical form also makes no external call. A failed command must not
be treated as authorization to continue through another administrative
mechanism.

## 6. Verify and retain the receipt

On success:

1. Wait for the transaction receipt under the integrator's chosen finality
   policy.
2. Read the stored receipt with `receipt(commandId)`; every preimage input is
   returned, so the hash is recomputable without the transaction calldata.
3. Recompute `receiptHash` independently with the SDK helper or an
   independent ABI implementation (the domain, then the first sixteen
   fields in declared order).
4. Confirm that the applied event is the final protocol log of the command,
   that its `receiptHash` equals the stored value and the execute return
   value, and that `parentCommandId` of a reversal receipt names the reversed
   action. The destination of a `RELEASE` receipt is the account that received
   the tokens.
5. Retain the request, the deployment manifest, the dependency root and epoch
   the command was validated against, the transaction hash, the block
   context, and the recomputed receipt together.

For a holding operation, `HoldingOperationApplied` is the final event and
carries every field of the holding receipt. Recompute the state commitment
(the domain and the account and counterparty balances and the total supply
before and after) and then the holding receipt hash (the domain, the holding
receipt tag, and the first ten fields) with `stateCommitment` and
`holdingReceiptHash`, and compare it with the event, the execute return value,
and `holdingReceiptHash(operationId)`.

A matching receipt shows that the endpoint committed to the observed fields.
It does not prove off-chain legal authority or factual truth; a holding
receipt does not prove that an issuance or a redemption is lawful, paid, or
settled, or that two wallets belong to one holder.

## 7. Integration exit criteria

Before an integration may describe itself as evaluation-ready, it should have:

- a reproducible source and bytecode binding;
- an explicit Native Full, ERC-3643 Partial, ERC-3643 Verified Full, or
  Unsupported declaration, with an endpoint over an existing ERC-3643 token
  kept Partial;
- independent identifier, calldata, vector, and receipt reproduction;
- negative tests for replay, stale dependency pairs, dependency failure,
  topology drift, direct ERC-7943 calls, terminal cases, and action-specific
  shape errors;
- a documented signer, relayer, finality, monitoring, rollback, and incident
  process outside this repository.

Production use additionally requires independent audit and deployment-specific
assurance. Repository verification alone does not satisfy that bar.
