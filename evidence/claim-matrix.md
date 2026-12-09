# Public claim matrix

> Status note: the first section describes the successor code on public `main`;
> the sections that follow it describe the shipped candidate `0.1.0-candidate.2`,
> whose receipts live under `evidence/candidate-2/`. The boundary of every claim is
> also stated, entry by entry, in `known-limitations.md`.

## Successor claims (kernel version 3, public main)

The successor code under `implementation/` is described by the lane index
`evidence/current-profile-release-index-v3.json` under `evidence/evidence-mode.json`.
Each claim below names the receipt that backs it and the qualifier it must carry.

TRUST 1.2 anchor: the receipts named below were recorded at the TRUST 1.2 anchor
commit `af5a5c6ff96b6f41f6d5d232b9822840a8dc9da8` (`trust12-anchor-v1.json`), and
every claim that rests on them must name that commit. A later tree may repeat such a
claim only for a lane whose inputs are byte-identical to the anchor inputs, as the
lane index records it; for source that differs from the anchor, the permitted claims
are "abstract model verified" and "bounded implementation evidence" until the Last
Call freeze records bytecode-level evidence for the frozen source.

| Claim | Required qualifier | Evidence |
| --- | --- | --- |
| "The native token implements kernel version 3 of the ERC-TRUST wire format, including the typed holding operations, within its documented scope." | Name the commit and release manifest; the committed Foundry receipt is that of the anchor commit (kernel version 2), and the current tests run in continuous integration on every change; unaudited, not for production | `spec/erc-trust-kernel-v3.json`; `evidence/release-manifest.json`; `implementation/test/`; `vectors/conformance-v3.json` |
| "At the TRUST 1.2 anchor commit, the ERC-3643 Partial profile adapter and governor implemented kernel version 2 of the ERC-TRUST wire format within their documented scopes." | Name commit `af5a5c6ff96b6f41f6d5d232b9822840a8dc9da8`; say the ERC-3643 descriptor was `PARTIAL/full=false`; the current tree contains neither contract; unaudited, not for production | `evidence/foundry-results-v3.json`; `evidence/deterministic-build.json`; [the profile sources at the anchor commit](https://github.com/Oraclizer/erc-trust/tree/af5a5c6ff96b6f41f6d5d232b9822840a8dc9da8/implementation/src/profiles) |
| "At the TRUST 1.2 anchor commit, the ERC-3643 reference failed closed when a forced transfer changed either touched account's actual restriction flag, and its receipt observation bound actual restriction flags for subject, source, and destination." | Anchor commit, reference-runtime, and fixture scope only; this does not prove manifest completeness or close the ordinary inbound-growth window | [ERC3643TrustAdapter.sol at the anchor commit](https://github.com/Oraclizer/erc-trust/blob/af5a5c6ff96b6f41f6d5d232b9822840a8dc9da8/implementation/src/profiles/ERC3643TrustAdapter.sol); [ERC3643Profile.unit.t.sol at the anchor commit](https://github.com/Oraclizer/erc-trust/blob/af5a5c6ff96b6f41f6d5d232b9822840a8dc9da8/implementation/test/ERC3643Profile.unit.t.sol); `evidence/mutation-results.json` |
| "The Isabelle session models kernel version 3 and builds clean with no oracle dependency." | Say "abstract model"; the runtime link is an undischarged assumption; two properties of the holder-judging `IDENTITY` dependency are premises, not theorems; the committed Isabelle receipt is that of the anchor commit (kernel version 2), and the Proofs job rebuilds and audits the current sessions on every change | `formal/isabelle/ERC_TRUST/Proof_Audit.thy`; `.github/workflows/proofs.yml`; `evidence/isabelle-results-v3.json` (anchor) |
| "Every load-bearing abstract condition the obligation ledger names is connected to the final code by a source consumer, a positive test, a declared negative detector, and a compiled or downstream consumer." | Say "mapped implementation evidence; end-to-end refinement incomplete"; a negative is a killed consumer-removal mutation when one source consumer can be removed, otherwise a bounded behavioral negative whose scope the ledger states; the enumeration is limited to conditions the review identified | `evidence/end-to-end-refinement/obligation-ledger-v3-kernel-v3.json` (it replaces `evidence/end-to-end-refinement/obligation-ledger-v3-post-anchor.json`; the ledger of the anchor commit is `evidence/end-to-end-refinement/obligation-ledger-v3.json`), `obligation-ledger-summary-v3.json`, `central-closure-v3.json`; `evidence/mutation-results.json`; `evidence/kontrol-results-v3.json` |
| "At the TRUST 1.2 anchor commit, the three runtime templates (the native token, the ERC-3643 profile adapter, and the profile governor) are byte-for-byte reproducible from the exact sources under the pinned compiler, and the compiled bytes agree with the pinned-compiler replay in ABI, storage layout, creation and runtime bytecode, method identifiers, and immutable references." | Name commit `af5a5c6ff96b6f41f6d5d232b9822840a8dc9da8`; reproducibility and semantic identity, not compiler correctness; no deployment identity; the current tree contains the native token only | `evidence/deterministic-build.json` (schema v3, three subjects); `evidence/runtime-binding-v3.json` and `evidence/runtime-binding-v3/`; `scripts/verify-runtime-binding-v3.mjs --replay`, run on the anchor commit by the anchor replay |
| "An implementer who reads only the specification and the vectors reproduces every identifier, hash, calldata, and receipt hash of the conformance vectors." | Specification-only reproduction of the vectors; not a second implementation of the endpoints; that the author read only the definition and the vectors is the author's report of how the program was written, not a property the program checks | `evidence/independent-reproduction-kernel-v3.json`; `scripts/independent-reproduction-kernel-v3.mjs` (kernel version 3); `evidence/independent-reproduction-v3.json`; `scripts/independent-reproduction-v3.mjs` (kernel version 2) |
| "At the TRUST 1.2 anchor commit, four named Certora rules passed with advanced sanity on the ERC-3643 Partial adapter runtime: the descriptor remained Partial and never Full, the restriction predicate was exact, and subject and role observations consumed actual upstream restriction flags." | Anchor commit and bounded rule scope only; not manifest completeness, ordinary-transfer hook closure, deployment identity, or end-to-end refinement | `evidence/certora-results-v3.json`; `evidence/evidence-expectations-v3.json`; [ERC3643Partial.spec at the anchor commit](https://github.com/Oraclizer/erc-trust/blob/af5a5c6ff96b6f41f6d5d232b9822840a8dc9da8/implementation/certora/ERC3643Partial.spec) |
| "Every receipt that binds code identity (deterministic build, Foundry, mutation, Kontrol, runtime binding, and Certora when present) binds a source root or runtime template; a lane passes only when that identity is the current one, a stale anchor receipt leaves its lane pending, and a stale successor receipt is rejected; the Isabelle receipt binds the formal root, the independent reproduction binds the vectors, and the model regression record binds neither." | Receipts are bound to the identity of the artifact they are about, not to time; anchor receipts describe the anchor commit | `scripts/verify-current-profile-release-v3.mjs`; `scripts/verify-runtime-binding-v3.mjs` (stale evidence rejection) |

At the anchor commit all thirteen evidence lanes, including the TRUST 1.2
required-evidence lane, are PASS and the pending-lane set is empty; a later tree reports
its own lane set in the lane index. The
evidence mode stays `successor-development`: recording every lane does not by itself
authorize a release-mode claim, a tag, a deployment assertion, or a complete refinement
claim.

Forbidden for the successor, in addition to the list above: "end-to-end refinement
complete", "Native Full complete", "Verified Full complete", "implementation conforms
to the model", any wording that presents the four Kontrol proofs as a proof of the
runtime link rather than bounded instances of it, and any wording that presents a TRUST
1.2 receipt or completion statement as evidence about source that differs from the
anchor commit.

## TRUST 1.2 completion scope (unreleased)

This section describes the TRUST 1.2 anchor commit
`af5a5c6ff96b6f41f6d5d232b9822840a8dc9da8`. Its Partial and Hook profiles are
the ERC-3643 references of that commit, which are not in the current tree.

The 2026-09-13 release-scope reset and the 2026-09-25 completion direction are
historical. The current 2026-10-04 completion direction defines TRUST 1.2
completion at the registered-execution scope: the verified Isabelle abstract model, kernel-checked
registered executions of the three declared profiles bound to their exact compiled
runtimes, one registered-scope central closure that names its remaining
assumptions, and fresh independent assurance.
Of these, the abstract model, the kernel-checked registered executions and the
registered-scope central closure are recorded. The closure record
`trust12/registered-central-closure/closure-v1.json` discharges every gate,
malformed-branch and central condition recorded in
`trust12/runtime-link/tail-preparation/tail-obligations-v1.json` other than the
independent assurance and names the assumptions that remain. A reviewer who took no
part in building the runtime link checked the final inputs frozen by the seal
`trust12/assurance/trust12-runtime-link-assurance-seal-v2.json` and recorded a PASS verdict in
`trust12/assurance/trust12-runtime-link-assurance-seal-v2-final-assurance.json`. This was an
internal review within the replay scope of its seal, not a third-party audit; the full
runtime-link proof chain was not rebuilt from an empty heap store.
TRUST 1.2 is complete within the registered-execution scope.
General runtime-to-model correspondence in each declared profile is deferred research and is not required for TRUST 1.2 completion.
The verified Isabelle abstract model and profile-specific compiled-code evidence
remain valid only within their recorded scopes. The general `runtime_link`
discharge remains unproved. The current label remains
"mapped implementation evidence; end-to-end refinement incomplete".

Each of seven components in each profile records its exact input/state scope,
pinned tools, positive and negative evidence, artifact bindings and scope review.
The profile grade is its weakest component: full declared-scope proof, limited-scope
proof, execution tests/fuzz, or unverified. A test result never becomes a general
proof by aggregation. The 21 components have been scope-reviewed. Native, Partial and
Hook each contain seven execution-test components. The weakest component makes every
profile row EXECUTION_TESTS. No test or bounded proof was upgraded beyond its
original scope. The three profile implementation-evidence rows are closed within
those declared scopes, while all three general `runtime_link` research obligations
remain unproved. Existing Kontrol PASS records remain supplemental bounded evidence
because their receipt does not record the proof metadata required for proof-grade credit.

TRUST 1.2 profile row grades: Native EXECUTION_TESTS; Partial EXECUTION_TESTS; Hook EXECUTION_TESTS.

Native symbolic FREEZE retains its original general input domain, including first
targets above supply. Its assembled general positive is complete under the declared
A-KECCAK/A-LAYOUT assumptions, and same-domain guard-removal negatives cover both
complementary supply branches, so this obligation is closed. The complete mutant
transaction is not claimed. The earlier bounded alternative-decomposition probe that
stopped after two standard single-step timeouts is retained as history. Any
shipping exception requires a separate row-specific Jay approval, retained unproven
scope, carryover duties and matching disclosures. No public release is authorized here.

TRUST 1.2 shipping exceptions: none.

See `evidence/trust12/release-policy.json`, `obligation-ledger.json` and
`release-notes.md` for the current completion decision and validator contract.

## Allowed exact claims (candidate 2)

| Claim | Required qualifier | Evidence |
| --- | --- | --- |
| `pilot conjunct VERIFIED` | Applies only to the preserved FREEZE pilot | `pilot/evidence/proof-report-v2.md` |
| “The ERC-TRUST abstract regulatory-action model has been mechanically verified in Isabelle/HOL within its declared semantic domain.” | Must retain “abstract,” “within,” and “declared semantic domain” | `formal/isabelle/ERC_TRUST/` and model-verification manifest |
| “The reference candidate passed the published bounded Foundry, Certora, Kontrol, deterministic-build, and mutation checks.” | Name the exact candidate commit and manifest; say unaudited/not for production | `evidence/verification-summary.md` and release manifest |
| “The native candidate implements the six typed actions and three separate reversals.” | Candidate/source scope only | implementation and tests |
| “Historical candidate 2 passed the then-named ERC-3643 Verified Full topology fixture tests.” | Historical wording only; the current reference is corrected to Partial and no arbitrary deployment or current Full claim follows | historical candidate 2 profile tests and current `docs/PROFILES.md` |

## Forbidden or unsupported claims

- `ERC-TRUST is formally verified`
- `implementation fully verified`
- `the Solidity implementation is proven correct`
- `end-to-end refinement is complete`
- `production-ready`
- `audited`
- `deployment verified`
- `proxy/migration verified`
- `all TRUST-REF discharged` without the candidate and bounded-evidence
  qualifier
- any assertion that a policy, identity, settlement, proceeds, entitlement,
  ownership, or legal response is true merely because its commitment was
  recorded

## Mandatory warning

README, draft, opening post, release notes, and package metadata must say:

> Unaudited. Not for production. No deployment, proxy, migration, or external
> legal/factual truth is verified.
