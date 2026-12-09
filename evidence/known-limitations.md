# Known limitations

This file lists what the successor code, its evidence, and its documents do
not establish, so that no reader has to infer the boundary from the absence
of a claim. Each entry names the artifact that owns it. The list is part of
the public claim surface: a claim that contradicts an entry here is
forbidden by `claim-matrix.md`.

> **Unaudited. Not for production.** No deployment, proxy, migration, or
> external legal or factual truth is verified.

## Formal evidence

| Limitation | Owner |
| --- | --- |
| No theorem states that the compiled runtime implements the abstract model. The locale assumption `runtime_link` in `formal/isabelle/ERC_TRUST/TRUST_End_To_End_Composition.thy` is not discharged, and neither is `runtime_link_spec` in `formal/isabelle/ERC_TRUST/TRUST_Out_Of_Spec_Refinement.thy`, the locale assumption stated over `alpha_transaction_spec`, the conformance relation that also covers requests outside canonical form. The three general runtime-link obligation rows are deferred research, unproved and not required for TRUST 1.2 completion; the closure record is conditional. The permitted wording is "mapped implementation evidence; end-to-end refinement incomplete". | `spec/decisions/10-refinement-closure.md`; `evidence/end-to-end-refinement/central-closure-v3.json` |
| The four Kontrol proofs, run on the native runtime of the TRUST 1.2 anchor commit `af5a5c6ff96b6f41f6d5d232b9822840a8dc9da8`, and the Foundry executions are bounded instances of that link, not a proof of it. The ERC-3643 adapter of that commit had no symbolic lane. | `evidence/kontrol-results-v3.json`; `FORMAL_VERIFICATION.md` |
| Bytecode-level evidence (deterministic build, runtime bridge, runtime binding, Kontrol, Certora) and the TRUST 1.2 completion evidence bind the anchor commit. Source that differs from the anchor carries only an abstract model verified by the Proofs workflow and bounded implementation evidence from the continuous checks; its bytecode-level lanes stay PENDING until the Last Call freeze. | `evidence/trust12-anchor-v1.json`; `evidence/current-profile-release-index-v3.json` |
| The KEVM program has not been restarted for kernel version 2: `formal/kevm/` holds the regenerated bridge, the compile script, and the dependency lock only, and the KEVM claim specifications preserved under `evidence/candidate-2/formal/kevm/` describe the candidate 2 runtime. | `spec/decisions/10-refinement-closure.md`; `formal/kevm/README.md` |
| The Certora receipt of the TRUST 1.2 anchor commit proves four named rules on the exact ERC-3643 Partial adapter runtime and nine-file input root of that commit; this tree has no Certora configuration. It does not prove manifest completeness, the ordinary inbound hook, the runtime link to the abstract model, a deployment, or external truth. Candidate 2 Certora results remain historical evidence about different bytes. | `evidence/certora-results-v3.json`; `evidence/current-profile-release-index-v3.json` |
| The obligation ledger enumerates the load-bearing abstract conditions by review. A condition the review did not name has no row, and the verifier cannot detect its absence. | `evidence/end-to-end-refinement/obligation-ledger-v3-kernel-v3.json` (this tree); `evidence/end-to-end-refinement/obligation-ledger-v3.json` (the TRUST 1.2 anchor commit) |
| The mutation campaign establishes that each listed fault is detected by the named detector. It is detector evidence for the declared faults, not a completeness result. | `evidence/mutation-results.json`; `scripts/run-mutations.ps1` |
| The abstract model is verified within its declared semantic domain. Compiler correctness, EVM semantics, and the K-to-Isabelle correspondence of the composite decoder-guard result are trust seams, not proved objects. | `FORMAL_VERIFICATION.md` |
| The published research paper (arXiv version 3) describes the kernel version 2 successor at commit `a1cd93c8288b2a92655a9daf2e96d7f564cda614`. No arXiv version describes the TRUST 1.2 hook profile, its registered executions, or their independent assurance; for those the repository is the description. | `README.md` |

## TRUST 1.2 release evidence (unreleased)

The 2026-09-13 release-scope reset and the 2026-09-25 completion direction are
historical. The current completion direction defines TRUST 1.2 completion at the
registered-execution scope. Its registered-scope central closure is closed: the
record `trust12/registered-central-closure/closure-v1.json` discharges the gate,
malformed-branch and central conditions with checkpoint records that the required
gate verifies, and it retains A-RUNTIME-LINK, A-RUNTIME-LINK-SPEC, A-COMPILER,
A-KECCAK, A-DEPLOYMENT, A-EXTERNAL, A-EVM, A-LAYOUT, A-MUTATION and
A-KEVM-TOOLCHAIN. The registered executions are not every declared execution: for
any other execution the `runtime_link` and `runtime_link_spec` locale assumptions
remain. TRUST 1.2 is complete within the registered-execution scope. Its independent assurance is an internal
review by a non-participant, not a third-party audit. It checked a clean CI replay of the public
product proof sessions without saved heaps, compared a rebuild of the registered gate sessions
and one cell session per profile over recorded ancestor heaps with their records, and checked
every other recorded kernel result for byte identity and freshness; it did not rebuild the
internal runtime-link proof chain in full from an empty heap store.
General runtime-to-model correspondence in each declared profile is deferred research and is not required for TRUST 1.2 completion.
General `runtime_link` discharge remains unproved. Scoped model and external-prover
evidence retain their recorded validity. The required
label remains "mapped implementation evidence; end-to-end refinement incomplete".
The 21 component entries have been scope-reviewed. Native, Partial and Hook each have
seven execution-test components. The weakest component makes all three profile rows
EXECUTION_TESTS. Existing tests and proofs retain only their original inputs, states
and claims. The exact Certora CLI and server version 8.19.1 came from the existing
receipt; no new run occurred. Native general symbolic FREEZE is closed within its
declared two-target domain: the assembled positive holds under the declared
A-KECCAK/A-LAYOUT assumptions and same-domain guard-removal negatives cover both
supply branches. The complete mutant transaction, compiler correctness and the
general runtime links are not claimed. Timeout is not proof, and a separately approved
shipping exception cannot be described as proof completion.

Existing Kontrol PASS records remain supplemental bounded evidence because their
receipt does not record the proof metadata required for proof-grade credit.

The registered cell theorems of the Partial and Hook profiles were first proved
with code evaluation for concrete computations: in their recorded-world,
decoding, external trace and retrieval stages about 1,600 concrete steps were
proved with Isabelle's `eval` method, and each of those eighteen cell theorems
depends on the oracle `Code_Generator.holds_by_evaluation`. Such a step is
checked by running code that Isabelle generates, not by the kernel inference
rules. The eighteen cells are now restated over the storage-reading manifests of
the two profiles and proved again without code evaluation: kernel audits find no
oracle in the restated cell theorems or in any theorem that they depend on, nor
in the listed theorems of the restatement, which include the reader theorems of
the recorded worlds that it adds and 142 supporting facts proved again with
statements identical to the earlier ones. The distinctness of the recorded
mapping locations of each profile is proved with `code_simp`, which rewrites
with code equations through the kernel inference rules and adds no oracle. Each
profile also defines a table function that satisfies every recorded hash
equation that the restated theorems assume, which shows that these equations can
hold together; that check still uses `eval`, and no restated theorem depends on
it. The Native cell stages use no evaluation step, and kernel audits found no
oracle in the Native SEIZE cell theorem and in the aligned malformed-gate
theorems. The kernel runs of the registered gate record build the Partial and
Hook cells of the gate from the restated relations of the registered
executions, and their audits find no oracle in the gate theorems or in any
theorem that these depend on, among them the Native cell relations. The earlier
cell theorems that rest on code evaluation stay in the session chain unchanged;
the restated theorems reuse the definitions of the registered executions from
those stages but none of their evaluated facts. The registered-scope central
closure takes the kernel facts of the Partial and Hook cells from its gate
record, which consumes the restated theorems and reports that every theorem it
consumes depends on no oracle; the certificate registry that the closure cites
for coverage and executed code still names the earlier stages as the kernel
results of those cells.

TRUST 1.2 profile row grades: Native EXECUTION_TESTS; Partial EXECUTION_TESTS; Hook EXECUTION_TESTS.

TRUST 1.2 shipping exceptions: none.

Policy: `evidence/trust12/release-policy.json`. Scope inventory:
`evidence/trust12/profile-implementation-evidence-review.json`. Native probe:
`evidence/trust12/native-alternative-probe.json`. Current release notes:
`evidence/trust12/release-notes.md`. No deployment or public release is approved.

## Runtime identity

| Limitation | Owner |
| --- | --- |
| The deterministic build and the two-layer runtime binding show that the exact sources reproduce the exact bytes under the pinned compiler and that the compiled bytes agree with a pinned-compiler replay in six semantic projections. They do not verify the compiler, a deployment, an address, a chain, or constructor inputs. | `spec/decisions/11-runtime-assurance.md`; `evidence/runtime-binding-v3.json` |
| Receipts that bind code identity are rejected when stale; the Isabelle receipt binds the formal root, the independent reproduction binds the vectors, and the model regression record binds neither. | `evidence/claim-matrix.md` |
| The independent specification-only reproductions cover the conformance vectors of kernel versions 3 and 2. They are not second implementations of the endpoints and say nothing about their state transitions beyond the rules the vectors exercise. | `evidence/independent-reproduction-kernel-v3.json`; `evidence/independent-reproduction-v3.json` |

## Kernel and native profile

| Limitation | Owner |
| --- | --- |
| A receipt proves the onchain transition and the committed inputs. It does not prove that the authority had legal power or that any policy, identity, settlement, proceeds, entitlement, ownership, or legal assertion is true. | `spec/erc-trust-kernel-v3.json` (nonclaims) |
| The kernel has no delegation surface. A registered authority that is a contract carries its own access control, which the kernel does not inspect; a compromised authority can issue any command its epoch permits until it is rotated. | `spec/decisions/01-delegation-and-cancellation.md` |
| `block.timestamp` validity windows are subject to ordinary validator timestamp tolerance. | `docs/ERC-DRAFT.md` (Security Considerations) |
| `getFrozenTokens` reports the stored target saturated at the balance; the ordinary capacity of an account that carries custody backing is only available through `canTransfer`. | `spec/decisions/08-native-wiring.md` |
| A subject has at most one live head per overlay family across all cases: a second open case cannot freeze or restrict a subject whose live `FREEZE` or `RESTRICT` head belongs to another open case (rules CT-3 and CT-7, reason 10). Two regulatory matters that need concurrent overlays on one subject must share a case or wait for the head to be lifted. | `spec/decisions/02-case-transitions.md` |
| Proxy and migration profiles are unsupported; every reference endpoint reports `proxySupported = false`. | `docs/PROFILES.md` |
| The endpoint cannot check that two accounts belong to one holder. A `RELEASE` to another account and a `REKEY` rely on the `IDENTITY` dependency that declares the holder judgment; the model assumes, and does not prove, that it approves two accounts only when one holder holds both and that it keeps judging a replaced wallet as its holder's. A dependency that forgets the old wallet blocks the release of a custody case opened against it, and the custody remains. | `spec/decisions/16-kernel-version-3.md`; `FORMAL_VERIFICATION.md` |
| The model has no chain identifier: it admits a holding operation only with the kernel domain and an identifier equal to its derivation for some chain identifier. That an identifier derived for another chain at the same endpoint address is rejected rests on the native derivation, which the conformance vectors pin under their chain identifier, and on the identifier check (reason 2) that the tests exercise. The completeness assumption on a holder-judging `IDENTITY` dependency is required of the retired wallet of a `REKEY` only. | `FORMAL_VERIFICATION.md` |
| The theorems about which holder a `RELEASE` reaches take its consultation as a premise and state a single step. The reversal step of a linked run carries no consultation answers, so the model does not state what each holder holds in total over a whole run. | `FORMAL_VERIFICATION.md` |
| A holding receipt proves the onchain holding change and the committed instruction. It does not prove that an issuance or a redemption is lawful, paid, or settled, or that two wallets belong to one holder. | `spec/erc-trust-kernel-v3.json` (`nonclaims`) |
| A wallet that a freeze or a restriction holds cannot be replaced alone: the effect is lifted, the wallet replaced, and the effect imposed again on the new wallet, in a new case, in one transaction from an account registered as both a command and an issuer authority. A frozen target is absolute, so imposing the same target on a new wallet also binds tokens the new wallet already held. | `spec/decisions/16-kernel-version-3.md` |

## ERC-3643 Partial reference profile (TRUST 1.2 anchor commit)

The rows below describe the ERC-3643 Partial reference and the Verified Full
development reference of the TRUST 1.2 anchor commit
`af5a5c6ff96b6f41f6d5d232b9822840a8dc9da8`. The current tree contains neither
and no endpoint that reports an ERC-3643 profile.

| Limitation | Owner |
| --- | --- |
| The import manifest verifies included entries only. It cannot prove that no frozen or restricted legacy account was omitted, and an empty manifest is not a fresh-zero-state proof. | `spec/decisions/09-erc3643-profile-wiring.md` |
| The token holds a frozen amount while the kernel holds a frozen target. Tokens received by an ordinary inbound transfer between two adapter touches stay transferable until the next touch or a call to `resynchroniseFrozen(account)`; closing that window atomically needs a same-transaction token or Compliance hook, which the partial reference does not use. | `spec/decisions/09-erc3643-profile-wiring.md` |
| Forced transfers now fail with reason 401 if the actual source or destination restriction flag differs from adapter-owned state after balance and frozen synchronization, and receipt observations bind the actual restriction flags of subject, source, and destination. This closes the previously identified touched-command gap but does not solve manifest completeness or ordinary inbound enforcement. | [ERC3643TrustAdapter.sol at the anchor commit](https://github.com/Oraclizer/erc-trust/blob/af5a5c6ff96b6f41f6d5d232b9822840a8dc9da8/implementation/src/profiles/ERC3643TrustAdapter.sol) |
| The seal binds a declared token code identity to the live code. It does not audit the token; any claim about the token's behaviour comes from deployment evidence, not from the seal. | `spec/decisions/09-erc3643-profile-wiring.md` |
| Custody is confined to the adapter, so the Identity Registry must report the adapter as verified for seizures to execute. A deployment that needs another custodian requires a redesign of the custody backing rule and the Agent topology. | `spec/decisions/09-erc3643-profile-wiring.md` |
| The reference governor seals exactly once and offers no reseal, Agent management, registry rebinding, or authority rotation; a unit that needs any of these is a different profile with its own epoch increments and evidence. | `spec/decisions/09-erc3643-profile-wiring.md` |
| A token that unfreezes or moves tokens outside its Agent surface cannot satisfy the ownership precondition and is Partial or Unsupported. | `docs/PROFILES.md` |
| The profile suite runs against two clean-room fixtures. Compatibility with them is not evidence that an external ERC-3643 token satisfies the Partial reference. | `docs/ARCHITECTURE.md` |
| The Verified Full identifier is reserved for a TRUST 1.2 atomic fresh deployment with a complete initial-state gate and same-transaction transfer or Compliance hook. Existing T-REX imports do not qualify without an enumerable state root, account count, and completeness proof. | `docs/PROFILES.md` |

## Process

| Limitation | Owner |
| --- | --- |
| Continuous integration checks determinism, receipts, links, and the public surface, and its mutation job runs the whole mutation campaign when a change touches the mutation inputs; it does not run the Kontrol proofs or a cloud prover. The committed receipts are those of the TRUST 1.2 anchor commit, recorded by the tracked recorder scripts, and are stale-checked, not re-executed, in CI. | `evidence/README.md`; `.github/workflows/ci.yml` |
| The successor carries the working label `0.3.0-candidate.1` (kernel version 3; the earlier working label `0.2.0-candidate.1` was never tagged). No tag, release, audit, or production designation exists for it; the shipped candidate remains `0.1.0-candidate.2`. | `GOVERNANCE.md`; `SECURITY.md` |
