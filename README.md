<div align="center">
  <picture>
    <source media="(max-width: 505px), (min-width: 768px) and (max-width: 801px)" srcset="docs/assets/erc-trust-banner-mobile.svg">
    <source media="(max-width: 1121px)" srcset="docs/assets/erc-trust-banner-medium.svg">
    <img src="docs/assets/erc-trust-banner.svg" alt="ERC-TRUST: Typed Regulatory Uniformity for Security Tokens" width="860">
  </picture>

  <p><strong>A typed, fail-closed execution standard candidate for regulatory actions on security tokens.</strong></p>

  [![CI](https://github.com/Oraclizer/erc-trust/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/Oraclizer/erc-trust/actions/workflows/ci.yml)
  [![Release identity](https://github.com/Oraclizer/erc-trust/actions/workflows/identity.yml/badge.svg?branch=main)](https://github.com/Oraclizer/erc-trust/actions/workflows/identity.yml)
  [![Proofs](https://github.com/Oraclizer/erc-trust/actions/workflows/proofs.yml/badge.svg?branch=main)](https://github.com/Oraclizer/erc-trust/actions/workflows/proofs.yml)
  [![Paper](https://img.shields.io/badge/arXiv-2608.29134-b31b1b.svg)](https://arxiv.org/abs/2608.29134)
  [![Solidity](https://img.shields.io/badge/solidity-0.8.36-2b247c.svg)](https://github.com/Oraclizer/erc-trust/actions/workflows/ci.yml)
  [![Software license](https://img.shields.io/badge/license-BSD--3--Clause-0b5cad.svg)](LICENSE)

  [ERC-8546](https://github.com/ethereum/ERCs/pull/2318) |
  [Architecture](docs/ARCHITECTURE.md) |
  [Integration](docs/INTEGRATION.md) |
  [Profiles](docs/PROFILES.md) |
  [Verification](FORMAL_VERIFICATION.md) |
  [Paper](https://arxiv.org/abs/2608.29134) |
  [Community review](docs/COMMUNITY-REVIEW.md)
</div>

> **Unaudited. Not for production.** No deployment, proxy, migration, or
> external legal or factual truth is verified. ERC-TRUST is proposed as
> ERC-8546, a Draft that has not been merged into the ERC repository.

## Standards track status

ERC-TRUST is a conformance extension of
[**ERC-8319**](https://eips.ethereum.org/EIPS/eip-8319) (Regulatory Compliance
Protocol), an ERC standard in Draft status. It has been submitted to the
Ethereum ERC repository as **ERC-8546: TRUST - Typed Regulatory Uniformity**
(status Draft) in
[ethereum/ERCs pull request #2318](https://github.com/ethereum/ERCs/pull/2318),
and it is discussed in the
[Ethereum Magicians thread](https://ethereum-magicians.org/t/erc-8546-typed-regulatory-uniformity-for-security-tokens/30634).
The text in that pull request is the proposal of record.
[`docs/ERC-DRAFT.md`](docs/ERC-DRAFT.md), whose preamble is
`requires: 20, 165, 7943, 8319`, is the earlier pre-submission draft that the
repository checks still read; where the two differ, the pull request text
governs. Rules added to the proposal during review reach this reference
implementation in later changes, each with the evidence boundary described in
[Verification policy](#verification-policy).

## Research paper

The accompanying paper,
[Mechanizing Typed Regulatory Actions for Security Tokens: Semantics, Falsification, and Bounded EVM Evidence](https://arxiv.org/abs/2608.29134),
sets out the Isabelle/HOL semantics, falsification strategy, and bounded
implementation-evidence boundary. The repository remains the executable
artifact and exact candidate SSOT; the paper does not turn bounded evidence
into an audit, deployment verification, compiler-correctness result, or a
complete Isabelle-to-EVM refinement theorem.

The permanent arXiv record preserves its version history: v1 binds candidate
1, v2 binds candidate 2, the shipped candidate, and v3 binds the kernel
version 2 successor at commit `a1cd93c8288b2a92655a9daf2e96d7f564cda614`. No
arXiv version describes the TRUST 1.2 hook profile or its registered-execution
evidence; this repository describes them. Readers should use the latest arXiv
version together with the exact commit and manifest identities stated here.

## The problem

Security-token systems expose privileged mechanics such as freezing balances
or forcing transfers. A primitive alone does not identify the regulatory
meaning of an operation, the authority and evidence that permitted it, whether
it may be replayed or reversed, or the receipt that an independent observer
should recompute.

ERC-TRUST binds those concerns without claiming that software can establish
the underlying legal facts.

| Layer | Question | ERC-TRUST contribution |
| --- | --- | --- |
| Meaning | What regulatory action is requested? | Six typed actions with separate reversal semantics |
| Mechanism | How is the token state changed? | Native execution, an exact-use ERC-7943 route, or an ERC-3643 profile endpoint |
| Assurance | What evidence applies to this exact candidate? | Recomputable receipts, claim matrices, pinned builds, and bounded verification rows |

## Candidate at a glance

The wire format is kernel version 3, defined once in the machine-readable
source `spec/erc-trust-kernel-v3.json`, from which the Solidity interface,
the ABI, the SDK types, the human-readable rendering, and the conformance
vectors are generated. Version 3 is version 2 with a destination in the
reversal request, a holder-judgment declaration of the `IDENTITY` dependency,
and the optional typed holding operations; the version 2 machine source and
its generated artifacts are kept byte for byte as history. The immutable
native reference implements:

- the six typed actions `FREEZE`, `SEIZE`, `CONFISCATE`, `LIQUIDATE`,
  `RESTRICT`, and `RECOVER`, and the separate `UNFREEZE`, `RELEASE`, and
  `UNRESTRICT` reversals, where a `RELEASE` may return the seized tokens to
  another account of the declared prior holder when the `IDENTITY` binding
  declares that it judges holders;
- the typed holding operations `ISSUE`, `REDEEM`, and `REKEY` (the
  replacement of a holder's wallet) of `IERCTrustHolding` (`0x4d3937e7`),
  submitted by an issuer authority registered apart from the command
  authorities; they belong to no case, change no regulatory state, and carry
  their own receipt;
- ERC-20, ERC-165, the ERC-7943 fungible interface, and the kernel
  interface `0xebfbf04b`;
- exactly-once command identifiers and authority nonce tuples, with stale
  and replayed commands reported before any state-dependent rule;
- a case transition table with one live overlay head per subject and
  family, one custody record per case, and terminal cases;
- distinct `TrustRejected` and `TrustOperationalFailure` outcomes, every
  failure a full-state stutter;
- four read-only dependencies bound by address, runtime code, configuration
  digest, schema, and epoch, folded into one dependency root that every
  command carries and any rebind invalidates;
- same-transaction exact-use tickets for the sensitive ERC-7943 selectors;
- one seventeen-field receipt for actions and reversals, stored, returned by
  `receipt(commandId)`, and emitted as the final log of the command.

This tree contains the native reference only, and no endpoint in it reports an
ERC-3643 profile. The ERC-3643 references of the TRUST 1.2 anchor commit (a
Partial adapter over a sealed token with its one-way `ProfileGovernor`, and a
constructor-sealed hook development reference built against T-REX 4.1.3) were
removed from `main` after that commit. Their sources, tests, runtimes, and
receipts remain at commit `af5a5c6ff96b6f41f6d5d232b9822840a8dc9da8`, where
the TRUST 1.2 anchor replay rebuilds them, reproduces their runtimes, and
re-verifies their recorded receipts. The kernel continues to define the
ERC-3643 Partial and Verified Full profile identifiers.

Proxy and migration support are `false` for every reference endpoint. At the
TRUST 1.2 anchor commit the native runtime is 20,043 bytes under the pinned
compiler settings (4,533 bytes below the EIP-170 limit), the ERC-3643 profile
adapter 19,480, and the profile governor 2,787, as bound by
`evidence/deterministic-build.json`; `evidence/release-manifest.json` records
the native runtime of the current tree. Every change reruns the size gate, the
tests, the abstract-model proofs, the mutation anchors, the obligation ledger,
and the manifest, and a change to the mutation inputs reruns the whole mutation
campaign; bytecode-level evidence for changed source is recorded once, at the
Last Call freeze.

## Architecture

<div align="center">
  <picture>
    <source media="(max-width: 900px)" srcset="docs/assets/architecture-overview-mobile.svg">
    <img src="docs/assets/architecture-overview.svg" alt="Four-stage ERC-TRUST action flow: command boundary, fail-closed gate, typed execution across the native and adapter profiles, and a canonical receipt emitted last" width="900">
  </picture>
</div>

The native token owns balances and TRUST state. Every external response is
treated as a bound input, never as proof that a legal, identity, settlement,
entitlement, or ownership claim is true.

The Native Full path gates sensitive ERC-7943 selectors behind a
same-transaction exact-use ticket. The figure also shows the ERC-3643 profile
class that the proposal defines; this tree has no endpoint of that class. At
the TRUST 1.2 anchor commit, the ERC-3643 Partial adapter owned TRUST state and
receipts while the upstream token owned balances, and it rechecked a sealed
`ProfileGovernor` topology before using the upstream token, Identity Registry,
or Compliance contract.

See [Architecture and trust boundaries](docs/ARCHITECTURE.md) for component
ownership, action flow, failure behavior, and deployment boundaries.

## Choose a profile

| Profile | Intended use | Classification condition |
| --- | --- | --- |
| Native Full | New immutable ERC-20 deployment | Exact source, compiler settings, and four bound read-only dependencies |
| ERC-3643 Partial | Interoperability with an existing ERC-3643 token | Always `full = false`; no reference endpoint in this tree (the TRUST 1.2 anchor commit carries the earlier adapter reference) |
| ERC-3643 Verified Full | TRUST 1.2 hook-enabled fresh deployment class | Requirements defined by the proposal; no reference endpoint in this tree (the anchor commit carries the earlier hook development reference) |
| Unsupported | Missing or contradictory evidence | No reliable conformance declaration |

No deployment manifest is included because this repository claims no
deployment. A deployment must bind exact runtime bytecode, compiler settings,
addresses, roles, dependency epochs, and the evidence manifest.

## Quickstart

### Prerequisites

- Foundry `1.7.1`
- Solidity `0.8.36`, selected through `foundry.toml`
- Node.js `24.14.0`
- pnpm `11.9.0`

Exact pins are recorded in
[`evidence/release-manifest.json`](evidence/release-manifest.json).

### Build and test the Solidity candidate

```bash
forge fmt --check
forge build --sizes
forge test --fuzz-runs 256 -vv
forge lint
```

### Build and test the operator SDK

```bash
corepack enable
corepack prepare pnpm@11.9.0 --activate
pnpm --dir sdk install --frozen-lockfile --ignore-scripts
pnpm --dir sdk test
```

### Verify generated artifacts and public surface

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

These are the checks every pull request runs; [CONTRIBUTING.md](CONTRIBUTING.md)
lists the complete set. The TRUST 1.2 gate is replayed on its anchor commit
with `bash scripts/replay-trust12-anchor.sh`. The runtime bridge and runtime
binding checks belong to that replay and to the Last Call freeze.

On Windows, the complete current-profile release replay is:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/replay-current-profile-release.ps1
```

Start with the [integration guide](docs/INTEGRATION.md) before constructing a
request. Operators must not call `setFrozenTokens` or `forcedTransfer` as
shortcuts. The native reference rejects raw calls.

## Assurance snapshot

Most of this repository is proof and evidence rather than implementation,
which is why the repository language bar is dominated by K and Isabelle rather
than Solidity. Measured at the TRUST 1.2 anchor commit (files | lines):

| Layer | Successor (kernel version 2) | Preserved candidate 2 history | What it is |
| --- | --- | --- | --- |
| Isabelle/HOL theories | 23 files, 10,239 lines in `formal/isabelle/ERC_TRUST/`; 11 files, 4,593 lines in `formal/isabelle/TRUST12_OBSTRUCTIONS/` | 41 files, 2,802 lines under `evidence/candidate-2/` | The abstract model, its theorems, the TRUST 1.2 state invariants, and the generated bridge and ledger theories |
| KEVM and Kontrol K sources | 1 file, 37 lines under `formal/kevm/` | 248 files, 35,114 lines under `evidence/candidate-2/formal/kevm/` | Bytecode-level claims and lemmas; the successor KEVM program has not been restarted |
| Certora rules | 1 successor spec with 4 rules and 56 lines under [implementation/certora](https://github.com/Oraclizer/erc-trust/tree/af5a5c6ff96b6f41f6d5d232b9822840a8dc9da8/implementation/certora) at the anchor commit; exact 4/4 PASS receipt recorded | 11 files, 858 lines under `evidence/candidate-2/` | Bounded source-level rules on the Partial adapter runtime of the anchor commit; not an end-to-end refinement result |
| Solidity | 19 source files, 4,748 lines, plus 18 test, Kontrol, and Certora harness files with 5,552 lines | 30 files, 15,315 lines under `evidence/candidate-2/` and `pilot/` | The reference contracts those artifacts are about |

The boundaries of what that evidence does and does not establish are stated
below, in `evidence/claim-matrix.md`, and in `evidence/known-limitations.md`;
they are part of the claim.

<div align="center">
  <picture>
    <source media="(max-width: 900px)" srcset="docs/assets/verification-architecture-mobile.svg">
    <img src="docs/assets/verification-architecture.svg" alt="ERC-TRUST verification architecture separating the Isabelle abstract model, Solidity and Certora checks, compiled EVM bytecode, Kontrol and KEVM proofs, the unclaimed full refinement theorem, and the separate deployment boundary" width="900">
  </picture>
</div>

The verification layers are complementary, not interchangeable. Solid paths
show actual artifact or verification inputs. The coral obligation boundary
does not claim a complete Isabelle-to-Solidity-to-EVM refinement theorem, and
the deployment boundary remains separate from repository evidence.

### Verification policy

Evidence is kept at three levels, and only the last one depends on exact
compiled bytes:

| Level | What it covers | When it runs |
| --- | --- | --- |
| Every change | Format, build and EIP-170 size gate, unit, fuzz, and invariant tests, lint, mutation anchors, the full mutation campaign when a change touches its inputs (sources, tests, `foundry.toml`, vectors, or the campaign and its runner), SDK, vector, and kernel generation determinism, the specification-only reproduction, the obligation ledger and its rendered summary, the Isabelle/HOL abstract model, the lane index, and the public surface, link, and hygiene checks | Every pull request and every push to `main`; `required` and `Proofs` are the merge-blocking checks. The license and release identity checks run in the separate Release identity workflow on every push and pull request |
| TRUST 1.2 anchor | The TRUST 1.2 gate replayed on the anchor commit with that commit's own scripts; every change only checks that the anchor is an ancestor and that the anchored records and receipts keep their bytes | Manual dispatch of the anchor replay workflow and every candidate release tag |
| Last Call freeze | Deterministic build receipt, runtime bridge, two-layer runtime binding, Kontrol, and a committed mutation campaign receipt for the frozen source; this tree has no Certora configuration, and the committed Certora receipt is that of the anchor commit | Once, before Last Call: the recorders and verifiers are first extended to write and read successor receipts, then the receipts are recorded and the candidate release tag checks them |

The TRUST 1.2 anchor is commit
`af5a5c6ff96b6f41f6d5d232b9822840a8dc9da8`, recorded with its pinned files in
[`evidence/trust12-anchor-v1.json`](evidence/trust12-anchor-v1.json). In the
lane index, a lane whose inputs are byte-identical to the anchor inputs
inherits the anchor receipt; a lane whose inputs differ is PENDING until the
Last Call freeze records evidence for the frozen source. For source that
differs from the anchor, this repository claims an abstract model verified and
bounded implementation evidence, and nothing at the bytecode level.

The results below are the receipts recorded at the anchor commit (kernel
version 2, working label `0.2.0-candidate.1`), lane by lane in
`evidence/current-profile-release-index-v3.json`:

| Layer | Result |
| --- | --- |
| Foundry | 102/102 tests across eight suites, including nine integration tests that execute the pinned upstream T-REX 4.1.3 bytecode through the hook adapter; two fuzz properties at 256 runs; nine invariants at 256 runs and depth 500 (1,152,000 calls, zero reverts) |
| Mutation | 121/121 declared faults killed, including Partial descriptor, touched-account restriction post-state, role-authentic observation, sealed-topology view, and Partial interface ID negatives |
| Kontrol and KEVM | 4/4 proofs on the native runtime of the anchor commit; the adapter has no symbolic lane |
| Isabelle/HOL abstract model | Sessions `ERC_TRUST` (23 theories modelling kernel version 2) and `TRUST12_Accounting_Obstruction` (11 theories); recorded clean build and proof audit with 675 explicit roots, 693 qualified facts, and zero oracle dependencies |
| Obligation ledger | 74 rows: 70 closed, 2 open (the undischarged runtime link), 2 not applicable; closure conditional |
| Deterministic build | Two isolated clean builds of the three runtimes, byte-identical |
| Runtime binding | Three runtimes agree with the pinned-compiler replay in six semantic projections; verifier self-mutation 18/18 |
| Independent reproduction | 23 vectors, 401 assertions reproduced by a program whose author was instructed to work from the specification alone |
| Certora | 4/4 named rules PASS with advanced sanity, exact nine-file input root, provider provenance, and the Partial adapter runtime of the anchor commit |
| SDK | 13 source tests plus a pack-install consumer smoke from the package root |
| TRUST 1.2 | Complete within the registered-execution scope at the anchor commit: kernel-checked registered executions of Native, Partial, and Hook bound to their exact compiled runtimes, one registered-scope central closure that names its retained assumptions, and a fresh independent assurance by an internal reviewer who took no part in building the runtime link (not a third-party audit); general runtime-to-model correspondence is deferred research |

The claim this supports is "mapped implementation evidence; end-to-end
refinement incomplete": no theorem states that the compiled runtime
implements the model for every declared execution, and no Full or
refinement-complete wording applies. TRUST 1.2 is complete within the registered-execution scope. That
statement is limited to the anchor commit; it is not evidence about later
source. Its scope, retained assumptions, and replay limits are stated in
[`evidence/trust12/release-notes.md`](evidence/trust12/release-notes.md). The
shipped candidate `0.1.0-candidate.2` keeps its own disposition as history in
the [verification summary](evidence/verification-summary.md); the exact runs,
hashes, harnesses, and replay commands of both are in that summary,
[`FORMAL_VERIFICATION.md`](FORMAL_VERIFICATION.md), and the
[release manifest](evidence/release-manifest.json).

The model of the current tree covers kernel version 3: a `RELEASE` to its
effective destination with the destination rules, the holder-judgment
declaration and its place in the binding hash, the typed holding operations
with their validation, effects, regulatory frame, consultations, replay keys,
and receipts, and the version 3 request shapes. Two properties of the
`IDENTITY` dependency are premises of those theorems, not theorems: that it
approves a consultation naming two accounts only when one holder holds both,
and that it keeps judging a replaced wallet as its holder's. The model does
not connect to the compiled code, does not state the end balances of an
arbitrary sequence of operations (it does state those of the procedure that
replaces a wallet a freeze or a restriction holds), does not state what each
holder holds in total over a whole run, does not fix which failure an
implementation reports first or its reason code, and does not state
properties of one transaction that bundles several calls. The obligation ledger of the current tree
(`evidence/end-to-end-refinement/obligation-ledger-v3-kernel-v3.json`) maps
each of those conditions to the code, tests, and mutations;
[`FORMAL_VERIFICATION.md`](FORMAL_VERIFICATION.md) states the scope.

These results do not establish:

- an independent security audit;
- production safety or fitness for a particular purpose;
- a machine-checked Isabelle-to-Solidity-to-EVM refinement theorem;
- a verified deployment, proxy, migration, address, chain, or key-management
  process;
- the truth of an external policy, identity, legal, settlement, proceeds,
  entitlement, or ownership assertion.

The official Isabelle/Solidity AFP framework was inspected and clean-built.
Its candidate disposition is
[NOT APPLICABLE](evidence/isabelle-solidity-applicability.md) because the
available shallow translation does not cover the implementation's principal
stateful, external-call, revert, compiled-route, and event-order risks. The
implementation-level TRUST-REF obligations were instead discharged within
their stated boundaries through Foundry, Certora, Kontrol, mutation testing,
deterministic builds, and provenance.

## Documentation

| Document | Use it for |
| --- | --- |
| [ERC-8546 pull request](https://github.com/ethereum/ERCs/pull/2318) | The submitted normative text, the proposal of record |
| [Pre-submission draft](docs/ERC-DRAFT.md) | The earlier draft of the normative interface that repository checks read |
| [Architecture](docs/ARCHITECTURE.md) | Components, ownership, flows, and trust boundaries |
| [Integration](docs/INTEGRATION.md) | Build, request lifecycle, receipt handling, and failure behavior |
| [Profiles](docs/PROFILES.md) | Native and ERC-3643 conformance declarations |
| [Formal verification](FORMAL_VERIFICATION.md) | Model ownership and model-to-implementation evidence |
| [Obligation ledger](evidence/end-to-end-refinement/obligation-ledger-v3-kernel-v3.json) | The abstract-condition-by-condition connection of the current native code |
| [Anchor obligation ledger](evidence/end-to-end-refinement/obligation-ledger-v3.json) | The same connection at the TRUST 1.2 anchor commit, including the rows of the ERC-3643 Partial adapter and governor of that commit |
| [TRUST-REF matrix](evidence/trust-ref-matrix.md) | The shipped candidate's obligation-by-obligation evidence (history) |
| [Public claim matrix](evidence/claim-matrix.md) | Allowed and forbidden claims |
| [Known limitations](evidence/known-limitations.md) | What the code, the evidence, and the documents do not establish |
| [Community review](docs/COMMUNITY-REVIEW.md) | Questions for standards and implementation reviewers |
| [Disclaimer](DISCLAIMER.md) | Plain-language use, legal, and deployment boundaries |
| [Security policy](SECURITY.md) | Private vulnerability reporting |

## Related research and formal artifacts

ERC-TRUST is proposed as ERC-8546. The resources below provide its broader
regulatory and formal-methods context.

- [Regulatory Compliance Protocol (RCP)](https://arxiv.org/abs/2603.29278)
  provides the regulatory-coverage benchmark from which the typed-action
  problem was distilled.
- [The Cross-Domain State Preservation Functor](https://arxiv.org/abs/2604.03844)
  develops the model-level state-preservation framework in Isabelle/HOL.
- [Oraclizer formal-verification](https://github.com/Oraclizer/formal-verification)
  publishes the reusable Isabelle/HOL artifacts that the formal work here
  builds on; the scope of each layer is recorded in FORMAL_VERIFICATION.md.

## Repository layout

| Path | Role |
| --- | --- |
| `spec/` | Normative kernel machine source, decision records, and generated renderings |
| `implementation/src/` | Native reference |
| `implementation/test/` | Unit, fuzz, invariant, and gas tests |
| `evidence/candidate-2/implementation/certora/` | Candidate 2 Certora Verification Language rules and configurations (history) |
| `implementation/kontrol/` | KEVM high-risk cross-checks |
| `sdk/` | Deterministic TypeScript request, receipt, and calldata helpers |
| `schemas/` | Canonical receipt schema generated from the kernel machine source |
| `vectors/` | Positive and negative conformance vectors |
| `evidence/` | Claim, provenance, mutation, proof, and release manifests |
| `formal/isabelle/ERC_TRUST/` | Abstract kernel version 3 model, the generated runtime bridge and obligation ledger theories |
| `pilot/` | Preserved Native FREEZE vertical slice |

### Tooling and language map

| Language or format | Purpose in this repository |
| --- | --- |
| Solidity | Immutable reference implementation and Foundry unit, fuzz, invariant, and gas tests |
| Isabelle/HOL | Abstract action semantics and model-level theorems, with their exact scope recorded in FORMAL_VERIFICATION.md |
| PowerShell | Windows orchestration for deterministic builds, mutation campaigns, and abstract-model evidence closure |
| JavaScript (Node.js `.mjs`) | Conformance vectors, manifests, hash binding, link checks, and public-surface/repository-health validation |
| TypeScript | Operator SDK for typed requests, identifiers, hashes, calldata, receipts, and associated tests |
| Certora Verification Language (`.spec`) | Candidate 2 and pilot rules, kept as history; excluded from GitHub's language bar because Linguist otherwise misidentifies this DSL as Python |
| K Framework (Kontrol/KEVM `.k`) | Selected bytecode-level, high-risk cross-check assertions |
| YAML, TOML, JSON, and LaTeX | CI, build configuration, schemas, evidence records, and generated formal documentation |

Generated build output, prover caches, mutation workspaces, private logs, and
local environment state do not belong in the tracked public tree.

## Version and release policy

`0.1.0-candidate.2` identifies the shipped unaudited reference candidate;
`0.3.0-candidate.1` is the working label of the successor on public `main`
(kernel version 3), which has no tag or release. The earlier working label
`0.2.0-candidate.1` (kernel version 2) was never tagged. The historical `v0.1.0-candidate.1` tag
remains immutable. A candidate 2 tag and a
GitHub Release are separate maintainer actions whose current state is shown by
the repository's tags and Releases pages; this README does not infer either.
Tags, releases, deployment claims, and a production designation require
separate maintainer approval and must bind an exact commit and manifest. The
ERC-8546 number does not retroactively make older implementation commits
audited or production-ready.

## Security, support, and contributions

- Report potential vulnerabilities through the private path in
  [SECURITY.md](SECURITY.md). Do not disclose exploit details in a public
  issue.
- Use [SUPPORT.md](SUPPORT.md) to distinguish usage questions from defects
  and security reports.
- Read [CONTRIBUTING.md](CONTRIBUTING.md) before proposing a specification,
  implementation, proof, or documentation change.
- Project decision and merge rules are documented in
  [GOVERNANCE.md](GOVERNANCE.md).
- Participation is governed by the
  [Code of Conduct](CODE_OF_CONDUCT.md).

## License, citation, and provenance

Copyright in first-party BSD-covered content is held by Oraclizer Labs, Inc.
Licensing follows the path:

- Code, tests, scripts, the SDK, and the formal artifacts:
  [BSD 3-Clause License](LICENSE), copyright Oraclizer Labs, Inc., except for the
  exact historical pilot sources listed below.
- The byte-bound pilot sources
  `pilot/src/TrustFreezePilot.sol`, `pilot/src/MockBoundPolicy.sol`,
  `pilot/test/TrustFreezePilot.t.sol`, and
  `pilot/kontrol/TrustFreezePilotTest.t.sol` retain their historical
  `MIT` SPDX headers. The scoped
  [MIT notice](#mit-license-for-four-historical-pilot-source-files) below
  controls those four files and does not change the BSD license of the current
  reference implementation.
- The proposed ERC text in [`docs/ERC-DRAFT.md`](docs/ERC-DRAFT.md):
  copyright and related rights waived under
  [CC0 1.0 Universal](docs/LICENSE-CC0.md), matching the public-domain
  requirement for EIP/ERC documents. The waiver does not change the license
  of the reference implementation.
- The accompanying TRUST paper: CC BY 4.0, published separately from this
  repository.

The BSD 3-Clause License includes warranty and liability limitations.
[DISCLAIMER.md](DISCLAIMER.md) provides a plain-language summary but does not
replace either license or waiver.

At the TRUST 1.2 anchor commit, the ERC-3643 compatibility declarations were
clean-room interface signatures, and no GPL implementation source was copied
or adapted. See the [provenance record](evidence/clean-room-provenance.md).

Academic and standards references can use [CITATION.cff](CITATION.cff).
Contributions use the license applicable to the changed path as described in
[CONTRIBUTING.md](CONTRIBUTING.md).

### MIT License for four historical pilot source files

The following byte-bound historical pilot source files are licensed under the
MIT License in this subsection instead of the BSD 3-Clause License:

- `pilot/src/TrustFreezePilot.sol`
- `pilot/src/MockBoundPolicy.sol`
- `pilot/test/TrustFreezePilot.t.sol`
- `pilot/kontrol/TrustFreezePilotTest.t.sol`

Copyright (c) 2026 Oraclizer Labs, Inc.

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.

The standalone [ERC-TRUST project mark](docs/assets/erc-trust-mark.svg)
identifies this independent project; it implies no endorsement by the
Ethereum Foundation, Ethereum core contributors, or EIP/ERC editors, and no
assigned ERC number.
