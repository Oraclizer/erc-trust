# ERC-TRUST verification summary

This summary states the exact checks behind the successor on public `main`
(kernel version 3, working label `0.3.0-candidate.1`; the anchor receipts
below were recorded for kernel version 2) and keeps the
shipped candidate `0.1.0-candidate.2` as history. Every number below is a
measurement of the named bytes and nothing else.

Binding: the Git commit containing `evidence/release-manifest.json`, that
manifest's `sourceTree.root`, and the runtime template hash of the native token
that it records.
The source-tree hash canonicalizes every listed UTF-8 text file to LF before
hashing, so Windows and Unix checkouts bind to the same committed content.

Research companion: [arXiv:2608.29134](https://arxiv.org/abs/2608.29134). Version 3
describes the kernel version 2 successor at commit
`a1cd93c8288b2a92655a9daf2e96d7f564cda614`; no version describes the TRUST 1.2 hook
profile or its registered-execution evidence.

Disposition: **all thirteen evidence lanes PASS at the TRUST 1.2 anchor commit
`af5a5c6ff96b6f41f6d5d232b9822840a8dc9da8` in successor-development mode;
unaudited and not for production**

TRUST 1.2 anchor: the results in the table below are the receipts recorded at
that commit, and TRUST 1.2 completion statements are limited to it
([`trust12-anchor-v1.json`](trust12-anchor-v1.json)). A later tree inherits a
lane only while that lane's inputs are byte-identical to the anchor inputs;
otherwise the lane index reports it as PENDING until the Last Call freeze
records evidence for the frozen source. Meanwhile the mutation campaign reruns
in continuous integration on every change that touches its inputs. For source that differs
from the anchor, the supported claims are an abstract model verified by the
Proofs workflow and bounded implementation evidence from the continuous
checks. The TRUST 1.2 gate is replayed on the anchor commit by
`scripts/replay-trust12-anchor.sh`; every change checks only that the anchor is
an ancestor and that the anchored records and receipts keep their bytes.

> No deployment, proxy, migration, end-to-end refinement, or external
> legal/factual truth is verified. The permitted claim is "mapped
> implementation evidence; end-to-end refinement incomplete".

## Successor (kernel version 2)

The lane index `evidence/current-profile-release-index-v3.json`, written and
checked by `scripts/verify-current-profile-release-v3.mjs` under
`evidence/evidence-mode.json`, is the machine-readable form of this table and
states, lane by lane, whether the current tree inherits the anchor receipt.

| Lane | Exact result | Receipt |
| --- | --- | --- |
| Foundry | 102/102 tests PASS across eight suites, including nine hook-adapter integration tests on the pinned upstream T-REX 4.1.3 bytecode; two fuzz properties at 256 runs; nine invariants at 256 runs and depth 500 (1,152,000 calls, zero reverts); `forge fmt --check`, `forge lint` (0 errors, eight intentional validity-window `block.timestamp` warnings), and `forge build --sizes` PASS | `foundry-results-v3.json` |
| Size | native runtime 20,043 bytes (EIP-170 margin 4,533); ERC-3643 adapter 19,480 (margin 5,096); profile governor 2,787 (margin 21,789) | `release-manifest.json`; `deterministic-build.json` |
| Determinism | two isolated clean builds of the three runtimes produced identical artifact, creation, and runtime hashes (schema v3) | `deterministic-build.json` |
| Runtime binding | Three runtimes agree with the pinned-compiler (solc 0.8.36) replay in ABI, semantic storage layout, creation bytecode, runtime bytecode, method identifiers, and immutable references; stored compiler inputs kept; verifier self-mutation 18/18 killed; stale receipts rejected | `runtime-binding-v3.json`; `runtime-binding-v3/` |
| Mutation | 121/121 declared faults killed, 0 survived; each fault names its detector and, where it removes a load-bearing consumer, its obligation ledger row | `mutation-results.json` |
| Kontrol/KEVM | 4/4 proofs PASS on the native runtime of the anchor commit (Kontrol 1.0.255, KEVM 1.0.678, CANCUN); no adapter symbolic lane | `kontrol-results-v3.json` |
| Isabelle/HOL | sessions `ERC_TRUST` (23 theories) and `TRUST12_Accounting_Obstruction` (11 theories), recorded clean build with `record_proofs`; proof audit 675 explicit roots, 693 qualified facts, 0 oracle dependencies, 0 banned source forms | `isabelle-results-v3.json` |
| Obligation ledger | 74 rows: 70 CLOSED, 2 SUCCESSOR-MANDATORY (the runtime link), 2 NOT-APPLICABLE, 0 CURRENT-MANDATORY; verifier PASS, closure CONDITIONAL | `end-to-end-refinement/obligation-ledger-summary-v3.json`; `central-closure-v3.json` |
| Runtime bridge | generated from the compiled artifacts of the three anchor runtimes; determinism checked by the anchor replay and, for the frozen source, by the candidate release workflow | `end-to-end-refinement/runtime-bridge-v2/` |
| Independent reproduction | 23 vectors, 401 assertions reproduced by a program whose author was instructed to read only the machine source, the generated prose and ABI, and the vectors; rerun and compared in continuous integration | `independent-reproduction-v3.json` |
| Certora | 4/4 named rules PASS with advanced sanity; exact nine-file input root `3cd3ece0bf234c1d295e90cd4ac1124cd6061f78217f6be9f02d0d61f8873faf`, Certora CLI/server 8.19.1, solc 0.8.36, provider run `60639df5f152420997b1ae09c5dc12a1`, and the adapter runtime of the anchor commit bound | `certora-results-v3.json`; `evidence-expectations-v3.json` |
| SDK | 13 source tests PASS plus a pack-install consumer smoke from the package root | continuous integration |

## Residual risks and non-claims

- No theorem states that the compiled runtime implements the abstract model;
  the runtime link is an undischarged locale assumption and the closure is
  conditional.
- The Kontrol proofs and Foundry executions are bounded instances of that
  link, not a proof of it; the adapter has no symbolic lane.
- The Certora rules are bounded source-level checks of the named descriptor,
  restriction, and observation helpers. They do not discharge the runtime link
  or the deployment boundary. Zero pending lanes does not switch the evidence
  mode from `successor-development` or authorize a release claim.
- This package has not received an independent security audit and is not a
  production recommendation.
- At the TRUST 1.2 anchor commit, the ERC-3643 result was a fixture-bound
  Partial reference that reported `profileKind = PARTIAL` and `full = false`.
  Declared import entries did not prove completeness, and the adapted frozen
  target had the inbound-growth window stated in `docs/PROFILES.md` at that commit.
  Forced transfers rechecked actual source and destination restriction flags,
  and receipts bound the actual restriction flags of subject, source, and
  destination.
- The T-REX 5.0.1 reference uses the kernel version 3 profiles and requires
  its own deployment-bound evidence, including the pinned artifacts, seal
  transaction, initial state, and roles. The profile guide states its
  deployment conditions. [T-REX 5.0.1 adapter profiles](../docs/ERC3643-V5.md)
- Dependency responses and recorded commitments do not establish legal,
  policy, identity, settlement, proceeds, entitlement, or ownership truth.
- Proxy, migration, deployed-address, chain, gas-economics, MEV, key
  management, and operational governance claims are outside this candidate.

The complete list, with the artifact that owns each entry, is
`known-limitations.md`.

## Shipped candidate `0.1.0-candidate.2` (history)

The receipts live under `candidate-2/`. These numbers measure candidate 2 and
are not measurements of the successor code.

| Layer | Exact result |
| --- | --- |
| Foundry | 31/31 tests PASS; two fuzz properties × 256 runs; three invariants × 256 runs × 500 calls = 384,000 calls |
| Size | `TrustToken` runtime 24,177 bytes; EIP-170 margin 399 bytes; initcode 27,683 bytes |
| Lint | 0 errors; six intentional validity-window `block.timestamp` warnings |
| Determinism | two isolated clean builds produced identical artifact, creation bytecode, and runtime bytecode |
| Mutation | 12/12 declared reference-candidate faults killed; 0 survived |
| Certora targeted | [run `2f7c362ce29d465e9fb8e3facb1320ad`](https://prover.certora.com/output/10491299/2f7c362ce29d465e9fb8e3facb1320ad): 2/2 production FREEZE-direction rules SUCCESS with advanced sanity |
| Certora exploratory | Full financial-core runs on 8.17.1 and 8.19.1 both UNKNOWN from provider internal error `4201170908`; no credit claimed |
| Kontrol/KEVM | 4/4 selected high-risk bytecode proofs PASS |
| Current profile | successor packages 7/7; Core 49/49; Supporting 24/24; optional backlog 0/6; no partial credit |
| Model regression | Isabelle closure/audit PASS; 18 TRUST rows and 35 foundation-model rows; independent reverse check PASS; 15/15 model mutations killed |
| Isabelle/Solidity applicability | Official AFP source inspected and clean session build PASS; **NOT APPLICABLE** to the security-critical reference-implementation kernel |
| Preserved pilot regression | current source/bytecode binding PASS and Foundry 13/13; Certora 13/13 and Kontrol 2/2 are historical provenance after public-label-only hash changes; 5/5 pilot mutations killed |
| SDK | 3/3 tests PASS; dry-run tarball contains only runtime declarations/code, README, license, and package metadata |

The deterministic candidate 2 `TrustToken` hashes are:

- artifact SHA-256:
  `a75570fa036ec10fa0896cdce03ff6cbdf7ad9c8d773a75f83e5468ae87bf78b`;
- creation-bytecode SHA-256:
  `fecca8fca7a3698d6cdab41a501789ecbf8bae21f6b28c562db565c78dbcfb28`;
- runtime-bytecode SHA-256:
  `aabc0bd11e517ba9b9b8dbd288bcee80ba29c58be7598708269d2ff79e7fcf9f`.

Machine-readable details are in `candidate-2/certora-financial-core-v2.json`,
`candidate-2/kontrol-results-v2.json`, `candidate-2/deterministic-build.json`,
`candidate-2/mutation-results.json`, `model-regression.json`, and
`pilot-regression.json`.

## Reproduction

Run the pinned Foundry, Kontrol, Isabelle, SDK, deterministic-build, mutation,
link, public-surface, and release-verification commands documented in
`FORMAL_VERIFICATION.md`, `README.md`, and `scripts/`. The release verifier
recomputes the manifest source root and the runtime template hash of the
native token;
the lane verifier passes a lane only when its receipt binds the current
identity and reports it as pending otherwise. The TRUST 1.2 gate replays on the
anchor commit with `bash scripts/replay-trust12-anchor.sh`.
