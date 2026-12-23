# Conformance profiles

A profile is an evidence-backed deployment claim, not an interface-detection
shortcut. A deployment inherits no Full status by importing these contracts,
using the same function names, or matching an ERC-165 identifier. Every
endpoint reports one `ProfileDescriptor` through `trustProfile()`; the
descriptor is a declaration. A Full profile computes `full` from its live
conformance conditions; a Partial or Unsupported profile always returns
`full = false`.

| Profile | Identifier | Six actions | ERC-7943 | State owner | Classification |
| --- | --- | --- | --- | --- | --- |
| Native Full | `keccak256("ERC-TRUST/v4/native-full")` | Yes | Fungible `0x3edbb4c4` and the exact-use route `0x6e88c14c` | Token | Exact immutable source, pinned compiler, and four bound read-only dependencies |
| Unsupported | none | No reliable declaration | No | Unknown | Missing, stale, or contradictory evidence |

The ERC-3643 reference implements the common kernel and holding extension.
The [T-REX v5 guide](ERC3643-V5.md) describes setup and deployment evidence.

The native reference implements the kernel interface `0xebfbf04b` from the
generated copy of the kernel machine source (`spec/erc-trust-kernel-v4.json`)
and reports `standardVersion = 4`, `actionMask = 0x3f`, `reversalMask = 0x07`,
and `proxySupported = false`. It also implements the optional extension
`IERCTrustHolding` (`0x4d3937e7`) for the typed holding operations `ISSUE`,
`REDEEM`, and `REKEY`, submitted by an issuer authority, and its `RELEASE`
admits a destination at another account of the declared prior holder when the
`IDENTITY` binding declares that it judges holders.

## Native Full

The reference's rule for preserving another case when a forced movement
crosses frozen units applies to multi-party permissioned deployments. In a
single-party deployment, ERC-7943 requires an advance unfreeze and a
`Frozen` event before any such `Transfer` that bypasses `canTransfer`.
The deployment policy needs to admit only compliant movements. The
ERC-165 interface and `full` descriptor provide capability information.

The endpoint is the token itself; `underlyingToken` is zero and
`manifestHash` is the current `dependencyRoot`. The declaration is valid only
while all of the following remain true:

- the deployed runtime bytecode matches the declared source, compiler, EVM
  version, optimizer, IR, metadata, and constructor inputs (the reference
  binds these in `evidence/release-manifest.json` for the current tree and in
  `evidence/runtime-binding-v3.json` for the TRUST 1.2 anchor commit; the
  runtime binding of later source is recorded at the Last Call freeze);
- the deployment is immutable and relies on no proxy, `delegatecall`,
  migration, or unbound extension surface;
- the four dependencies (policy, identity, settlement, entitlement) match
  their bound address, runtime code, configuration digest, schema, and
  per-kind epoch, and the ordered dependency root and global epoch reported by
  `dependencyState()` are the ones every command carries;
- all six actions and three reversals retain the case transition table, the
  custody backing rule, the replay keys, the failure classes, and the receipt
  preimage of the kernel;
- raw `setFrozenTokens` and `forcedTransfer` calls remain closed and the
  exact-use route ticket remains same-transaction and single-consumption.

Authority is direct: the caller of a command is the account registered for
its `authorityRef`, which may be a contract; the kernel has no delegation
surface. Any source, compiler, dependency, authority, or deployment change
requires a new manifest and an evidence-impact assessment.

## ERC-3643 profiles

| Profile | Identifier | Classification |
| --- | --- | --- |
| ERC-3643 Partial | `keccak256("ERC-TRUST/v3/erc3643-partial")` | An adapter over an existing T-REX 5.0.1 token with the bound TRUST rule and tracker. Always `full = false`. |
| ERC-3643 Verified Full | `keccak256("ERC-TRUST/v3/erc3643-verified-full")` | A fresh isolated T-REX 5.0.1 suite with a pinned deployment, a fixed empty identity factory, and the locked roles and beacons of the reference governor. |

Both profiles use the adapter as the endpoint and report the T-REX token as
`underlyingToken`. The token's compliance contract sends ordinary-movement
checks to the TRUST rule and notifies the tracker after movements. Exact
deployment evidence includes the pin record, the sealing transaction and
the linked libraries.

The TRUST 1.2 anchor retains the earlier ERC-3643 implementation and the
evidence recorded for that commit. See [the anchor
profiles](https://github.com/Oraclizer/erc-trust/blob/af5a5c6ff96b6f41f6d5d232b9822840a8dc9da8/docs/PROFILES.md)
and [the TRUST 1.2 records at that
commit](https://github.com/Oraclizer/erc-trust/blob/af5a5c6ff96b6f41f6d5d232b9822840a8dc9da8/evidence/trust12/README.md).

## Partial and Unsupported

Partial is an explicit gap report. It must list each unproved or unsupported
Full condition and must not use Full badges, documentation, or machine-readable
claims. Unsupported is required when evidence is absent, internally
inconsistent, stale, or impossible to bind to the deployed runtime.
Unsupported is a safe classification, not a statement that the deployment is
malicious.

## Required deployment manifest

No deployment manifest is included because no deployment is claimed. A
deployment-specific manifest should bind at least:

| Category | Required binding |
| --- | --- |
| Identity | Chain ID, addresses, deployment transactions, block numbers |
| Source | Repository, exact commit, source-tree root, license |
| Build | Compiler and commit, EVM version, optimizer, runs, via-IR, metadata settings |
| Bytecode | Creation and runtime hashes, linked libraries, constructor arguments |
| Profile | Profile identifier, action and reversal masks, proxy flag, `full` at the time of the claim |
| Governance | Owners, authorities and their epochs, Agents, role holders, signer policy |
| Dependencies | Addresses, code identities, schemas, configurations, per-kind binding hashes and epochs, dependency root and epoch |
| Evidence | Test, proof, mutation, audit, deterministic-build, runtime-binding, and provenance manifests |
| Operations | Finality, monitoring, incident response, upgrade or immutability statement |

The manifest must distinguish repository evidence from deployment evidence.
An audit of one commit does not cover a different runtime, and a matching
runtime does not verify current external facts.

No profile in this repository is audited or approved for production.
