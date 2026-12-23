# ERC-TRUST verification and refinement map

This is the repository-level entry point for the verification package of the
successor (kernel version 4, working label `0.4.0-candidate.1`) and for the shipped candidate `0.1.0-candidate.2`, whose
evidence is preserved as history. It covers the abstract Isabelle model, the
native and T-REX 5.0.1 reference implementations, and the preserved FREEZE
pilot. The earlier adapter and governor are documented with the TRUST 1.2
anchor evidence. A PASS below applies to the named source, build,
rule, and harness boundary; what none of it establishes is listed in
`evidence/known-limitations.md`.

The accompanying [research paper](https://arxiv.org/abs/2608.29134) explains
the domain semantics and evidence taxonomy. This repository remains the exact
executable artifact and release-identity SSOT.

> **Unaudited. Not for production. No deployment, proxy, migration, or
> external legal/factual truth is verified.**

## Verification architecture

<div align="center">
  <picture>
    <source media="(max-width: 900px)" srcset="docs/assets/verification-architecture-mobile.svg">
    <img src="docs/assets/verification-architecture.svg" alt="ERC-TRUST verification architecture separating the Isabelle abstract model, Solidity and Certora checks, compiled EVM bytecode, Kontrol and KEVM proofs, the unclaimed full refinement theorem, and the separate deployment boundary" width="900">
  </picture>
</div>

Solid paths show actual artifact or verification inputs. The coral obligation
boundary marks a relationship that still requires a complete refinement
theorem; it is not a discharged theorem. Deployment identity, chain, roles,
and operations require separate evidence.

## Ownership and canonical locations

| Role | Canonical location |
| --- | --- |
| Abstract model | `formal/isabelle/ERC_TRUST/` |
| Incremental proof CI and cache validation | `.github/workflows/proofs.yml`; `scripts/run-proof-ci.sh`; `scripts/proof-ci.mjs`; `scripts/test-proof-ci.mjs` |
| Model replay and claim matrix | `formal/isabelle/ERC_TRUST/evidence/model-verification/` |
| Native reference implementation | `implementation/src/TrustToken.sol` |
| T-REX 5.0.1 model and reference profiles | `formal/isabelle/ERC_TRUST/TRUST_ERC3643_*.thy`, `formal/isabelle/TRUST12_OBSTRUCTIONS/TRUST_ERC3643_*.thy`, [profile guide](docs/ERC3643-V5.md) |
| ERC-3643 Partial reference profile (TRUST 1.2 anchor commit only) | [implementation/src/profiles at the anchor commit](https://github.com/Oraclizer/erc-trust/tree/af5a5c6ff96b6f41f6d5d232b9822840a8dc9da8/implementation/src/profiles) |
| Unit, fuzz, and invariant evidence | `implementation/test/` |
| Bounded CVL rules (candidate 2, history) | `evidence/candidate-2/implementation/certora/` |
| KEVM high-risk cross-checks | `implementation/kontrol/` |
| Preserved FREEZE pilot | `pilot/` |
| Exact result and release bindings | `evidence/` |
| Isabelle/Solidity applicability | `evidence/isabelle-solidity-applicability.md` |
| Successor obligation ledger (kernel version 4) | `evidence/end-to-end-refinement/obligation-ledger-v3-kernel-v4.json` for this tree, replacing the version 3 ledger; rendered `obligation-ledger-summary-v3.json`, `central-closure-v3.json`, and `formal/isabelle/ERC_TRUST/TRUST_Obligation_Ledger_Generated.thy` |
| Obligation ledger of the TRUST 1.2 anchor commit | `evidence/end-to-end-refinement/obligation-ledger-v3.json`, kept byte for byte; it also has the rows of the ERC-3643 Partial adapter and governor of that commit |
| Runtime bridge generated from the three runtimes of the TRUST 1.2 anchor commit | `evidence/end-to-end-refinement/runtime-bridge-v2/`; `formal/isabelle/ERC_TRUST/TRUST_Runtime_Bridge_Generated.thy`; `formal/kevm/generated/trust-runtime-bridge.k`; regenerated for the frozen source at the Last Call freeze |
| Successor lane index | `evidence/current-profile-release-index-v3.json` under `evidence/evidence-mode.json`, written and checked by `scripts/verify-current-profile-release-v3.mjs` |
| TRUST 1.2 anchor | `evidence/trust12-anchor-v1.json`; every change runs `scripts/verify-trust12-anchor.mjs`; the TRUST 1.2 gate is replayed on the anchor commit by `scripts/replay-trust12-anchor.sh` |
| TRUST 1.2 anchor receipts (Foundry, mutation, Isabelle, Kontrol) | `evidence/foundry-results-v3.json`, `evidence/mutation-results.json`, `evidence/isabelle-results-v3.json`, `evidence/kontrol-results-v3.json`, recorded at the anchor commit by the tracked recorder scripts and kept byte for byte; receipts for later source go into a `successor/` folder under `evidence/` |
| Superseded candidate 2 formal artifacts | `evidence/candidate-2/formal/` |
| Runtime binding of the TRUST 1.2 anchor commit (two layers, three runtimes) | `evidence/runtime-binding-v3.json` and `evidence/runtime-binding-v3/`, kept byte for byte; written and checked by `scripts/generate-runtime-binding-v3.mjs` and `scripts/verify-runtime-binding-v3.mjs`, which run on the anchor commit through the anchor replay and, for the frozen source, at the Last Call freeze |
| Deterministic build of the TRUST 1.2 anchor commit (three runtimes) | `evidence/deterministic-build.json` (schema v3), kept byte for byte; a receipt for later source goes into a `successor/` folder under `evidence/` |
| Independent specification-only reproduction | `evidence/independent-reproduction-kernel-v3.json`; `scripts/independent-reproduction-kernel-v3.mjs` (kernel version 3); `evidence/independent-reproduction-v3.json`; `scripts/independent-reproduction-v3.mjs` (kernel version 2) |
| Historical candidate 2 end-to-end evidence map | `evidence/candidate-2/end-to-end-refinement/README.md` |
| Historical candidate 2 semantic decision | `evidence/candidate-2/end-to-end-refinement/semantic-alignment-decision.md` |
| Historical candidate 2 theorem obligations | `evidence/candidate-2/end-to-end-refinement/theorem-obligations.md` |
| Historical candidate 2 release index | `evidence/candidate-2/current-profile-release-index-v2.json` |
| Historical candidate 2 package qualification | `evidence/candidate-2/end-to-end-refinement/c-series-terminal-qualification-v2.json` |
| Historical candidate 2 row qualification | `evidence/candidate-2/end-to-end-refinement/current-profile-row-qualifications-v2.json` |
| Historical candidate 2 row qualification index | `evidence/candidate-2/end-to-end-refinement/m4-current-profile-row-qualifications-v1.json` |
| Historical candidate 2 two-layer runtime binding | `evidence/candidate-2/end-to-end-refinement/runtime-binding-current-profile-qualification-v3.json` |
| Public archive separation | `evidence/public-release/diet-manifest-v2.json`; historical removal set in `diet-manifest-v1.json`; `evidence/public-release/supersession-manifest-v1.json` |

The product repository owns the ERC-TRUST model and implementation. The
external `Cross_Domain_State_Preservation` session supplies reusable
regulatory state-machine foundations; that dependency does not transfer model
or implementation ownership.

The historical closure remains bound to the byte-exact
`formal-dependencies.lock.json`. Its pinned commit is no longer reachable from
the public foundation repository, so the public build uses the versioned
`formal-dependencies-public-v1.lock.json`. The successor maps all fourteen
historical foundation files to the reachable public revision. Ten theory files
and one bibliography input are byte-exact. The regulatory-action theory differs
only in its title comment and qualified import path; its theorem statements and
bodies are otherwise byte-exact. The remaining two mappings record the
session and non-proof document split.

Continuous Integration copies the mapped regulatory-action theory into a
temporary foundation session and registers it for that build only. The
compatibility session does not modify this repository's proof source or create
new proof credit. `scripts/verify-formal-foundation-supersession.mjs` rejects
foundation-commit drift, any mapped-file drift, a missing registration, a
wrong import, and a wrong overlay commit. The temporary session is removed
when a stable public foundation commit directly provides the same qualified
theory and the same succession verification passes.

### Continuous proof verification

Every pull request and main push runs Isabelle over the complete session
catalog with `record_proofs=1`. The native build checks source, options, and
transitive heap/database freshness and recalculates invalidated sessions.
Every run exports and validates the current nonempty proof audit, including
zero oracle dependencies. Cache hits and skipped jobs cannot satisfy `Proofs`.
Topic pushes retain the implementation, package, and repository checks without
starting a duplicate Isabelle build.

Only successful main builds write shared heap/database caches. Reuse verifies
the pinned tools and dependencies, OS/architecture, build driver, source
inventory, and each state file's digest. Main can also consume the exact
matching artifact from its merged same-repository PR, after checking the
successful Proofs run and a writer with current repository write permission.
Fork artifacts are excluded. Missing, expired, corrupt, or incompatible state
and unavailable GitHub lookups fall back to a normal native build; export
auditing still runs. An I/O failure that leaves a partially copied heap
directory stops the job before building, so partial state cannot be consumed.

Release validation calls and manual `clean: true` runs perform a full replay
without restoring saved archives or project state; the workflow has no
scheduled trigger. The pinned Isabelle archive is downloaded from the versioned
Isabelle2025-2 release site and checked against its SHA-256. The
Proofs workflow has a 120-minute limit; maintainers inspect failures and can
use the explicit clean run to investigate reuse defects. The first compatible
run pays the initial build cost. Build logs report actual rebuilt/current
sessions; no speedup is assumed before a warm run is observed.

### Evidence levels and the TRUST 1.2 anchor

The rule for code changes during standardization is that the abstract model
and the inexpensive implementation evidence follow every change, while the
exact bytecode connection is rebuilt once, for the source frozen before Last
Call (or before a product release or an external audit). Evidence is
therefore kept at three levels:

| Level | Checks | When |
| --- | --- | --- |
| Every change | Format, build and EIP-170 size gate, unit, fuzz, and invariant tests, lint, mutation anchors and definition binding, the full mutation campaign when a change touches its inputs, SDK, vector, kernel, and receipt-schema determinism, the specification-only reproduction, the obligation ledger and its rendered summary, the Isabelle session catalog (this workflow), the lane index, and the public surface, link, and hygiene checks | Every pull request and main push; `required` and `Proofs` are the merge-blocking checks, and the license and release identity checks run in the separate Release identity workflow |
| TRUST 1.2 anchor | `scripts/replay-trust12-anchor.sh` checks out commit `af5a5c6ff96b6f41f6d5d232b9822840a8dc9da8` into a detached worktree and runs that commit's own scripts: the build must reproduce the anchor runtimes (native runtime SHA-256 `b82010913d2b6f1f7778c48d05a63e73c7498b62f8829f0ed33a86783c0667c1`, 20,043 bytes), and the TRUST 1.2 ledger, policy, runtime binding replay, obligation ledger, lane index, and required evidence controls must pass unchanged | Manual dispatch of `.github/workflows/trust12-anchor.yml` and every candidate release tag |
| Last Call freeze | Deterministic build receipt, runtime bridge and its generated theory, two-layer runtime binding, Kontrol, and a committed mutation campaign receipt for the frozen source, written as successor receipts into a `successor/` folder under `evidence/`; this tree has no Certora configuration, and the committed Certora receipt is that of the anchor commit | Once per freeze. Only the lane index and the release verifier read that folder today; the receipt recorders, the runtime binding generator and verifier, the obligation ledger verifier, and the frozen expectations are first extended to write and read it. The candidate release workflow then requires every lane to pass |

Every change also runs `scripts/verify-trust12-anchor.mjs`: the anchor commit
must be an ancestor of `HEAD`, and every file under `evidence/trust12/` and
`evidence/runtime-binding-v3/`, together with the lane receipts the anchor
recorded, must keep its anchor bytes, with nothing added or removed
(`evidence/trust12-anchor-v1.json` lists them). The same check requires the
public claim documents to name the anchor commit and to state the claim
boundary below, and the claim matrix and known limitations to keep the
disclosure sentences the TRUST 1.2 policy requires. TRUST 1.2 records cite other
files by hash as they were at the anchor commit; to follow such a citation,
read the file at that commit.

When the source differs from the anchor, the claim for the current source is
limited to "abstract model verified" (the Proofs workflow) and "bounded
implementation evidence" (the continuous checks). TRUST 1.2 completion,
registered-execution, and runtime-binding statements remain statements about
the anchor commit.

## Kernel version 4 verification

| Check | Scope |
| --- | --- |
| Isabelle/HOL | The case model checks independent overlays and releases, authority scope, replay of an applied overlay, bounded ordinary capacity and custody accounting under the new views. The transaction model binds the affected case and aggregate to the pre-state and post-state observations. |
| Foundry | 109 tests in the local pinned-compiler run, including Native and ERC-3643 case effects, custody reporting, validation order, and release destination. |
| Specification-only reproduction | 703 assertions against the version 4 schema, ABI and vectors. The checks cover hashes and encodings, data mutations and the arithmetic of the supplied overlay cases. |
| Mutation testing | 106 declared faults in the current campaign. CI runs the campaign when its inputs change. |
| Compiled runtime | The exact-runtime connection for version 4 is pending. The prior anchor retains the bounded Kontrol and Certora results and the recorded execution evidence. The bytecode layer will be replayed on the source frozen before Last Call. |

## Successor refinement closure (kernel version 3, history)

The successor code under `implementation/` is connected to the abstract model by
the central obligation ledger described in `spec/decisions/10-refinement-closure.md`.
The Isabelle session models kernel version 3 directly; the runtime bridge was
generated at the TRUST 1.2 anchor commit from the compiled artifacts of the
native token, the ERC-3643 profile adapter, and the profile governor of that
commit; and every closed ledger row names
the exact source consumer, the positive activation test, the declared negative
detector, and the compiled or downstream consumer of one abstract condition.
The negative is a killed consumer-removal mutation when one source consumer can
be removed; otherwise it is a bounded behavioral negative whose scope the row
states. The verifier checks every anchor against the current tree
and renders the ledger into the Isabelle session, so a cited fact cannot
disappear without failing the build.

At the TRUST 1.2 anchor commit, the ERC-3643 partial adapter runtime was
classified `PARTIAL/full=false`. Its onboarding theory proved declared-entry
behavior, not manifest completeness or a fresh zero state. The runtime added
actual source and destination restriction post-state checks and actual
restriction values in receipt observations, while the ordinary inbound-growth
window and absence of a same-transaction transfer hook remained explicit
reasons that no Verified Full claim was made. This tree contains neither the
adapter nor its onboarding theory, and its ledger keeps only the native and
shared rows of the anchor ledger.

The claim this establishes is "mapped implementation evidence; end-to-end
refinement incomplete". The locale assumption `runtime_link` in
`TRUST_End_To_End_Composition.thy` is not discharged: no theorem states that
the compiled runtime implements the model. The conformance relation that also
covers requests outside canonical form, `alpha_transaction_spec` in
`TRUST_Out_Of_Spec_Refinement.thy`, rests on a second locale assumption,
`runtime_link_spec`, which is not discharged either; that assumption yields
`runtime_link` only for executions in canonical form that the bridge decodes. The four Kontrol proofs, run on the
native runtime of the TRUST 1.2 anchor commit, and the Foundry executions are bounded instances of
that link. The ledger row that names the link is open, the closure record is conditional, and no Full or
refinement-complete wording applies to the successor. Replay from the
repository root:

```bash
node scripts/verify-obligation-ledger-v3.mjs
```

This command verifies the anchors and the rendered artifacts. The ledger
verifier runs on every change: it requires every anchor the ledger cites to
resolve in the current tree and the rendered summary and closure record to
match the current receipts, so a change to implementation sources re-renders
them with `node scripts/verify-obligation-ledger-v3.mjs --write` in the same
change. The runtime bridge check (`node scripts/generate-runtime-bridge-v2.mjs --check`
after `forge build`) belongs to the bytecode-level layer and also reads the
ERC-3643 profile contracts of the anchor commit, which are not in this tree: the
anchor replay (`scripts/replay-trust12-anchor.sh`) runs it on the TRUST 1.2 anchor
commit, and the candidate release workflow runs it on the source frozen for
Last Call. Between freezes the generated bridge theory describes the anchor
runtime and is not regenerated; the Proofs workflow builds it, and the
generated ledger theory, with every session.
Consumer-removal mutations are established by the mutation campaign
(`scripts/run-mutations.ps1`); bounded behavioral negatives are established by
their named tests or invariants. The symbolic lane is established by the
Kontrol run. The ledger verifier requires the applicable receipts once they
exist and reports pending rows until then.

The runtime identity of the successor is bound by three receipts
(`spec/decisions/11-runtime-assurance.md`): the deterministic build, the
release manifest, and the two-layer runtime binding
`evidence/runtime-binding-v3.json`, whose second layer recompiles the exact
sources under the pinned compiler and requires the six semantic projections to
match the artifacts. The committed deterministic build and runtime binding are
the receipts of the TRUST 1.2 anchor commit and cover its three runtimes; the
release manifest binds the native runtime of this tree. A specification-only program, whose author was
instructed to read only the kernel definition and the vectors and not the implementation, reproduces the
conformance vectors of each kernel version (`evidence/independent-reproduction-kernel-v3.json`,
`evidence/independent-reproduction-v3.json`); how the program was written is the author's report, not a property the program checks.
None of this discharges the runtime link; it fixes which bytes the open
obligation is about.

The disposition recorded at the TRUST 1.2 anchor commit
`af5a5c6ff96b6f41f6d5d232b9822840a8dc9da8`, lane by lane. A later tree
inherits a row only while that lane's inputs are byte-identical to the anchor
inputs; otherwise the lane index reports it as PENDING until the Last Call
freeze:

| Lane | Result | Receipt |
| --- | --- | --- |
| Foundry | 102/102 tests across eight suites, including nine hook-adapter integration tests on the pinned upstream T-REX 4.1.3 bytecode; two fuzz properties at 256 runs; nine invariants at 256 runs and depth 500 (1,152,000 calls, zero reverts); format, lint, and size gates PASS | `evidence/foundry-results-v3.json` |
| Mutation | 121/121 declared faults killed; every fault names its detector and, where it removes a load-bearing consumer, the obligation ledger row it serves | `evidence/mutation-results.json` |
| Kontrol and KEVM | 4/4 proofs on the native runtime of the anchor commit under Kontrol 1.0.255 and KEVM 1.0.678; the adapter has no symbolic lane | `evidence/kontrol-results-v3.json` |
| Isabelle/HOL | Sessions `ERC_TRUST` (23 theories) and `TRUST12_Accounting_Obstruction` (11 theories); recorded clean build and proof audit with 675 explicit roots, 693 qualified facts, zero oracle dependencies, zero banned source forms | `evidence/isabelle-results-v3.json` |
| Obligation ledger | 74 rows: 70 closed, 2 open (the runtime link), 2 not applicable; closure conditional | `evidence/end-to-end-refinement/obligation-ledger-summary-v3.json` |
| Deterministic build | Two isolated clean builds of the native token (20,043 bytes), the adapter (19,480), and the governor (2,787), byte-identical | `evidence/deterministic-build.json` |
| Runtime binding | Three runtimes agree with the pinned-compiler replay in ABI, semantic storage layout, creation and runtime bytecode, method identifiers, and immutable references; verifier self-mutation 18/18; stale receipts rejected | `evidence/runtime-binding-v3.json` |
| Independent reproduction | 23 vectors, 401 assertions, reproduced by a program whose author was instructed to read only the machine source, the generated prose and ABI, and the vectors | `evidence/independent-reproduction-v3.json` |
| Certora | 4/4 named ERC-3643 Partial rules PASS with advanced sanity; receipt binds the exact nine-file input root, provider run, toolchain, terminal result, and the adapter runtime of the anchor commit; evidence mode remains `successor-development` | [implementation/certora at the anchor commit](https://github.com/Oraclizer/erc-trust/tree/af5a5c6ff96b6f41f6d5d232b9822840a8dc9da8/implementation/certora); `evidence/certora-results-v3.json`; `evidence/current-profile-release-index-v3.json` |

Replay of the anchor-era reproduction (kernel version 2), and of the kernel
historical version 3 reproduction
(`evidence/independent-reproduction-kernel-v3.json`, 878 assertions; its
author was instructed to read only the version 3 definition and the vectors):

```bash
node scripts/independent-reproduction-v3.mjs --vectors vectors/conformance-v2.json --ethers sdk/node_modules/ethers --schema spec/erc-trust-kernel-v2.json --abi spec/generated/kernel-v2-abi.json --out independent.json
node scripts/independent-reproduction-kernel-v3.mjs --vectors vectors/conformance-v3.json --ethers sdk/node_modules/ethers --schema spec/erc-trust-kernel-v3.json --abi spec/generated/kernel-v3-abi.json --out independent-kernel-v3.json
```

The runtime binding replay (`node scripts/verify-runtime-binding-v3.mjs --replay`)
also reads the compiled ERC-3643 profile contracts of the anchor commit, which
are not in this tree; it runs on the anchor commit through
`bash scripts/replay-trust12-anchor.sh` and, for the frozen source, at the Last
Call freeze.

The full replay of the successor from a clean checkout is:

```text
forge fmt --check
forge build --sizes
FOUNDRY_FUZZ_RUNS=256 FOUNDRY_INVARIANT_RUNS=256 \
  FOUNDRY_INVARIANT_DEPTH=500 forge test
forge lint

FOUNDRY_PROFILE=kontrol kontrol build --foundry-project-root . --regen --rekompile
FOUNDRY_PROFILE=kontrol kontrol prove --foundry-project-root . --schedule CANCUN \
  --match-test <exact-proof-name>

node scripts/generate-normative-kernel.mjs --check
node scripts/verify-obligation-ledger-v3.mjs
node scripts/verify-current-profile-release-v3.mjs
node scripts/verify-release.mjs
```

The bytecode-level commands below also read the ERC-3643 profile contracts of
the anchor commit, which are not in this tree. They are Last Call freeze
commands: they run on the anchor commit through the anchor replay and, for the
frozen source, at the freeze.

```text
node scripts/generate-runtime-bridge-v2.mjs --check
node scripts/generate-runtime-binding-v3.mjs --check
node scripts/verify-runtime-binding-v3.mjs --replay
```

The mutation campaign (`scripts/run-mutations.ps1`) runs on Windows with a WSL
Foundry or on Linux with PowerShell 7 and writes its receipt from the committed
tree; the Isabelle receipt is written from the Proofs workflow run by
`scripts/record-isabelle-results-v3.mjs`. The deterministic build recorder
(`scripts/check-deterministic-build.ps1`) also reads the compiled ERC-3643
profile contracts of the anchor commit, which are not in this tree, so it is a
Last Call freeze command, run after the freeze procedure in `CONTRIBUTING.md`
replaces the subjects it names.

The sections that follow describe the shipped `0.1.0-candidate.2` package and
its historical evidence; their numbers are candidate 2 measurements, not
measurements of the successor.

### Kernel version 3 in the model

Kernel version 3 (`spec/decisions/16-kernel-version-3.md`) adds three things,
and the model states each of them:

- the release destination: a `RELEASE` moves the exact active custody from the
  custodian to its effective destination, the request's destination when it is
  nonzero and the declared prior holder otherwise, closes the custody record
  and the case, and names the prior holder as the receipt subject and the
  effective destination as the receipt destination
  (`release_success_moves_custody_to_effective_destination`,
  `release_receipt_names_the_effective_destination`); a nonzero destination is
  admitted only on `RELEASE`, differs from the custodian and the prior holder,
  and needs a holder-judging `IDENTITY` binding
  (`release_destination_rule_is_exact`);
- the holder judgment: the declaration is read when an `IDENTITY` dependency is
  bound, counts only for the exact tag, is recorded for no other kind, and is
  part of the binding hash, so a change of it is a rebind that changes the
  root; whether the read received its gas is an abstract observation of the
  model, which reverts the bind when it did not
  (`TRUST_Dependency_Consultation.thy`). The consultation gas rule itself, the
  floor checked before each call and what a call charges, is outside the
  model and is checked by the gas tests (`TrustConsultationGas.t.sol`);
- the typed holding operations: the issuer register and its separation from
  the command register, the domain and the derived operation identifier (a
  holding operation is admitted only with the kernel domain and an identifier
  equal to its derivation from the domain, the tag, the endpoint address, a
  chain identifier, and the request, so the identifier of an admitted
  operation never equals a command identifier;
  `admitted_holding_carries_the_domain_and_a_derived_identifier`,
  `identified_holding_identifier_is_apart_from_every_command_identifier`),
  the identifier and nonce replay keys, the field, role, state, and amount
  rules, the exact effects with the whole-balance
  replacement, the regulatory frame (no case, head, frozen target, restriction
  flag, custody record, custody backing, action record, or command receipt
  changes, and every reversal stays admissible exactly when it was), the
  consultations, and the receipt and state commitment
  (`TRUST_Holding_Operations.thy`); the well-formedness invariant is preserved
  by a holding operation and by a release to another account
  (`TRUST_Holding_Preservation.thy` and `TRUST_Release_Preservation.thy` in
  `TRUST12_Accounting_Obstruction`); and the version 3 request shapes, 13
  words for a reversal and 14 for a holding request, with dirty high bits and
  other lengths rejected (`TRUST_Kernel_V3_Abi.thy`).

Two properties of the `IDENTITY` dependency are premises of those theorems and
are not proved: that a dependency that declares the holder judgment approves a
consultation naming two accounts only when one holder holds both
(`identity_holder_judgment_sound`), and that, for a retired account (the old
wallet of a `REKEY`), it keeps approving a consultation whose subject is that
account and whose destination is an account of the same holder, so that a
release can reach the new wallet (`identity_holder_judgment_keeps_retired`).
The second is required of the retired account only, not of every pair of
accounts of one holder. The obligation ledger records them as the assumptions
`A-HOLDER-JUDGMENT-SOUND` and `A-HOLDER-JUDGMENT-RETAINS`.

The model does not claim:

- the chain identifier of a holding operation identifier: the model has none,
  so its derivation quantifies the chain identifier existentially; that an
  identifier derived for another chain at the same endpoint address is
  rejected rests on the native derivation, which the conformance vectors pin
  under their chain identifier, and on the identifier check that the tests
  exercise (reason 2);
- a link to the compiled code: as for kernel version 2, `runtime_link` is not
  discharged, and the runtime bridge still describes the runtimes of the
  TRUST 1.2 anchor commit;
- the end balances of an arbitrary sequence of operations: the theorem that
  a holding operation moves no tokens between holders
  (`holding_moves_no_tokens_between_holders`) states one operation, a
  sequence such as a redemption followed by an issuance can reach another
  holder's account, and the model does not
  claim to prevent the end balances that an issuer authority reaches by
  chaining operations (`redeem_then_issue_reaches_the_balances_of_a_rekey`
  shows such a sequence reaching the balances of a replacement). The end
  balances of the procedure for replacing a wallet that a freeze or a
  restriction holds are stated: its general theorem
  (`encumbered_wallet_replacement_imposes_the_effects_again_in_turn`)
  concludes that the new wallet holds both balances and the old wallet none,
  with the effects imposed again on the new wallet, and it takes each
  request's own preparation conditions (freshness, authority, root, window)
  as premises rather than deriving them from the first state;
- what each holder holds in total over a whole run: the theorems about which
  holder a `RELEASE` reaches take its consultation as a premise and state a
  single `RELEASE`, and the reversal step of a linked run carries no
  consultation answers, as in kernel version 2;
- which failure an implementation reports first when a request fails several
  rules, or the reason code it reports; the order and the codes are fixed by
  the specification and checked by the tests, not by the model;
- properties of one transaction that bundles several calls: a run is a
  sequence of steps, and its atomicity is the EVM's;
- the consultation gas rule: the gas a consultation needs and the floor the
  endpoint checks before it calls are checked by the gas tests, and the model
  only records, as an abstract observation, whether a read received its gas.

The obligation ledger of the current tree is a new generation
(`evidence/end-to-end-refinement/obligation-ledger-v3-kernel-v3.json`). It
keeps every row and assumption of the post-anchor ledger it replaces, which
stays byte for byte, declares each changed field with its reason, and adds the
rows and assumptions of kernel version 3. Its row `NAT-REV-06` cites both
`release_success_returns_custody_and_closes_case`, which now carries the
premise that the destination is zero and so states the zero-destination case,
and `release_success_moves_custody_to_effective_destination`, the statement
for any effective destination.

The TRUST 1.2 anchor records name `model_transaction_step`, `linked_run`, and
`run_observations` and three linked-run theorems
(`evidence/trust12/obligation-ledger.json`, `evidence/trust12/model-results.json`,
`evidence/trust12/README.md`, and `scripts/record-trust12-model-results.mjs`).
Those names still resolve in this tree, but the step relation and the linked
run now take the endpoint address as an argument, and every such theorem holds
for every address; the step also has the holding branch, exclusive of the
command branches (`kernel_and_holding_branches_are_exclusive`). The anchor
records keep their bytes and describe the anchor commit; the ledger row
`NAT-RUN-01` records the current meaning.

## Native Full financial-core refinement scope

The complete 79-row registry remains a historical assurance inventory. It is
not executed as 79 independent whole-transaction KEVM claims. The mandatory
Native Full current profile is tracked separately:

- Core Refinement: `49/49` current-profile qualified;
- Core Supporting: six legacy-closed, `24/24` current-profile qualified;
- optional Full/Profile backlog: `0/6`, nonblocking and still OPEN.

All 49 Core rows remain row-specific statements and distinguishing negatives,
but their expensive runtime reasoning is provided by 22 reusable universal
claims in seven C0-C6 parser batches. Certora supplies bounded source-level
rules, Foundry and mutation tests provide concrete falsification evidence,
and KEVM is restricted to exact ABI, call, revert, rollback, log,
receipt, sparse-frame composition, and final row-corollary seams. Tool results
placed side by side are layered assurance; an explicit Isabelle/K bridge and
row corollary are required for formal refinement credit.

ACT-01 is a Native FREEZE corollary of the reusable State/ABI,
Authorization/Replay, Dependency, Exact-use Route, Forward Effect, and
Commit/Rollback/Receipt packages. Its concrete two-segment PASS is preserved as
a topology canary and is not extended manually. The reusable C0-C6 campaign is
now terminal `7/7`; each package is bound to a positive proof, distinguishing
negative or executable mutant, baseline restore, frame, assumptions, and
nonclaims in the historical v1 receipts. Candidate 2 reissues all seven
packages in `c-series-terminal-qualification-v2.json`: C0 is rebound to the
current runtime evidence, while C1-C6 carry forward only through the verifier's
exact two-guard production delta and named current evidence. This does not
claim seven fresh whole-runtime proofs.
The row qualification index now also binds the `STATE-04` theorem that FREEZE
and RESTRICT retain separate observations, a typed coexistence inhabitant, and
a same-state conflation negative. The successor row index binds it to the
repaired source and package root rather than treating the historical runtime
as unchanged.
`STATE-05` similarly binds case-scoped terminality. The first batch fans the
same immutable package layer out to the remaining eight action-success and
three reversal-success statements, while preserving one distinguishing
negative and one current product inhabitant for every row.
All 24 mandatory Supporting rows are current-profile qualified through their
existing retrieve/ABI/artifact/nonclaim theorems or checked properties and
fail-closed row negatives. For `STATE-02`, `STATE-03`, and `ART-01`, the
two-layer runtime-binding package preserves the historical
whole-file Foundry hashes while separately checking ABI, semantic storage
layout, creation bytecode, runtime bytecode, method identifiers, and immutable
reference positions against pinned-solc replay. All seven current artifacts
are semantic-payload exact with packaging drift. The verifier kills all 42
subject-by-semantic mutations, classifies all seven packaging-only mutations
as drift-PASS, and fails closed on all seven expected-hash overwrite
mutations. The repaired runtime is 24,177 bytes: the deterministic artifact
template and pure immutable-resolved runtime have distinct hashes but the same
length. `runtime-binding-current-profile-qualification-v3.json` binds the new
identity, and the pure-fixture checker recomputes all seven subjects. Historical
runtime receipts remain scoped to their original bytes.

### Composite proof for fixed-width decoder guards

The fixed-width decoder checks are proved with a deliberately explicit
two-kernel composition. KEVM proves the exact runtime reachability claim under
two bounds on the result of the bitwise mask. Isabelle/HOL independently proves
that both bounds hold for every 256-bit word, using the standard unsigned-word
projection and standard word-library lemmas. A hash-bound correspondence record
states how the nonnegative K integer domain, K bitwise AND, Isabelle 256-bit
words, and Isabelle word AND denote the same masked unsigned value.

This composition preserves the full accepted/rejected input partition, and a
branch-flip mutation changes the observed runtime result as required. It is not
reported as an independently unconditional KEVM theorem: no single proof kernel
checks the K-to-Isabelle correspondence itself, and the result is not a complete
Isabelle-to-EVM refinement theorem.

| Term | Meaning in this package |
| --- | --- |
| Conditional reachability claim | A KEVM theorem whose runtime conclusion is proved from explicitly listed premises |
| Redundant premise | A premise proved by Isabelle/HOL to hold for every value in the frozen 256-bit input domain, so it removes no input from the stated coverage |
| Correspondence record | The hash-bound declaration relating K integer bit operations to Isabelle fixed-width word operations; it is an explicit trust seam, not a cross-kernel proof object |
| Composite fixed-width result | The conditional KEVM theorem, Isabelle redundancy theorem, exact correspondence record, and mutation witnesses considered together |

The trusted computing base for this composite result includes the pinned K and
KEVM semantics, Kore backend and solver behavior, the Isabelle kernel and HOL
word library, and review of the explicit K/Isabelle correspondence. Repository
verifiers freeze the exact claims, theorem source, approved premises, compiled
definition, and correspondence hashes; they reject extra premises, carrier
changes, local semantic rules, and forbidden computation-reflection shortcuts.

## Model-to-implementation refinement map

This table is the candidate 2 map. The successor map is the obligation ledger
of this tree (`evidence/end-to-end-refinement/obligation-ledger-v3-kernel-v3.json`,
which replaces `obligation-ledger-v3-post-anchor.json`); the ledger of the TRUST 1.2 anchor commit is
`evidence/end-to-end-refinement/obligation-ledger-v3.json`.

| Obligation | Abstract anchor | Reference-implementation anchor | Current evidence boundary |
| --- | --- | --- | --- |
| Six typed actions | `Regulatory_Execution_Semantics.thy`; `RCP_Action_Mapping.thy` | `ActionKind`; `executeRegulatoryAction` | All six concrete effects are covered by unit/fuzz tests; terminality and supply preservation are bounded CVL obligations |
| Three separate reversals | execution lifecycle theories | `ReversalKind`; `executeRegulatoryReversal` | UNFREEZE, RELEASE, and UNRESTRICT are concrete tests; successful lifecycle/supply behavior is a bounded CVL obligation |
| Rejected versus operational failure | canonical assessment outcomes | `TrustDecision`; bound dependency calls | Full-storage stutter is checked in unit tests, CVL, and the KEVM operational-failure cross-check |
| Replay and authorization binding | nonce, epoch, and command lifecycle | action/reversal IDs, authority/delegation epochs, nonce keys | Replay/fixed-field tests, CVL structural stutter, and negative mutations |
| Exact action effects and receipts | transition frames and observables | action records, typed effect storage, canonical receipts | Unit/fuzz checks plus the KEVM LIQUIDATE exact-delta and final-log proof |
| Ordinary transfer relation | token compatibility theories | ERC-20 paths and ERC-7943 frozen floor | Unit/fuzz/invariant checks and bounded CVL exact-delta/failure-stutter rules |
| Exact-use compatibility route | token compatibility theories | same-transaction route ticket | Raw selector KEVM proof, route invariant, and mutation detector |
| ERC-3643 profile | optional compatibility profile | sealed `ProfileGovernor` and `ERC3643TrustAdapter` | Clean-room fixture-bound tests only; arbitrary deployments require a new exact runtime inventory |
| External truth boundary | `Claim_Boundary.thy` | codehash/config/schema/epoch bindings and commitments | The implementation records and checks bindings; it does not establish legal, policy, identity, settlement, proceeds, or entitlement truth |

This evidence does not establish a machine-checked end-to-end refinement
theorem from Isabelle to EVM bytecode. The detailed row disposition is in
`evidence/trust-ref-matrix.md`.

The approved semantic alignment and theorem registry are recorded under
`evidence/candidate-2/end-to-end-refinement/`. In the historical candidate 1 registry,
six rows were discharged and the other 73 were open; those dispositions remain
historical facts only. Candidate 2's successor profile rebinds all 49 Core and
24 mandatory Supporting rows through
`current-profile-row-qualifications-v2.json`, using named current evidence or
the verifier-enforced exact two-guard delta. This repository qualification is
not a claim that the former open rows became 73 independent unconditional
compiler-to-EVM theorems.

The pinned Isabelle/EVM candidate passed an isolated Isabelle2025-2
compatibility build, but its root theory-source license is not stated. It is
therefore not adopted or vendored, and implementation is stopped at the
dependency gate. Exact identity, hashes, replay command, semantic limits, and
resume alternatives were recorded in the candidate 2 feasibility note, which the
public tree does not carry (it is listed in
`evidence/public-release/diet-manifest-v1.json`); the dependency-gate
disposition stands as history.

The official Isabelle/Solidity AFP framework was source-inspected and its
selected session was clean-built successfully. Its candidate disposition is
**NOT APPLICABLE**: the only easy translations are non-stateful helpers, while
the principal risks depend on low-level calls and decoding, revert stutter,
compiled exact-use routes, storage closure, and event order that the evaluated
shallow embedding does not connect to the Solidity compiler or EVM bytecode.
The exact source binding and non-claims are in
`evidence/isabelle-solidity-applicability.md`.

## Exact reference-candidate verification disposition (candidate 2, history)

### Foundry

The pinned Foundry 1.7.1 / Solidity 0.8.36 build of candidate 2 passed:

- 31 tests, 0 failures, 0 skipped;
- two fuzz properties at 256 runs each;
- three invariants at 256 runs × 500 calls each, or 384,000 calls total;
- runtime size 24,177 bytes, leaving 399 bytes below the EIP-170 limit;
- six intentional `block.timestamp` validity-window warnings and no lint
  errors.

The invariant campaign checks supply conservation, absence of a persistent
route ticket, and interface truth. The profile suite includes a negative
unsealed/non-exclusive topology case.

### Certora

Certora CLI/server 8.19.1 completed the two targeted current-candidate rules:

| Configuration | Run | Result |
| --- | --- | --- |
| `TrustFreezeDirection.conf` | [`2f7c362ce29d465e9fb8e3facb1320ad`](https://prover.certora.com/output/10491299/2f7c362ce29d465e9fb8e3facb1320ad) | 2/2 rules SUCCESS; advanced sanity nonvacuity witnesses present; 0 fail, timeout, or unknown |

The verification-only harness inherits the production `TrustToken` and calls
its internal `_validateActionShape` without copying the guard. It proves that a
strictly increasing FREEZE target is accepted and that an equal or decreasing
target reverts with complete inherited-storage rollback in the wrapper
transaction. It does not prove the complete external action entrypoint,
authorization, dependency, receipt, event, or whole-runtime behavior.

Two exploratory full financial-core jobs, on CLI/server 8.17.1 and 8.19.1,
both ended UNKNOWN because of provider internal error `4201170908`. They grant
no proof credit. The targeted PASS and both provider-defect dispositions are
recorded in `evidence/candidate-2/certora-financial-core-v2.json`.

The former `TrustToken.conf` 7/7 and inventory 12/12 runs remain historical
candidate 1 evidence in `evidence/candidate-2/certora-results.json`; they are not presented
as fresh candidate 2 proofs.

#### Policy-binding classifier inputs

`TrustPolicyBindingHarness.sol` isolates the fail-closed classification of a
bound dependency observation. Its CVL specification checks the complete result
partition, evidence clearing for malformed observations, evidence preservation
for canonical observations, and an inhabitant for every declared result class.
The paired mutation removes the binding-echo check and is evaluated against the
same partition rule. Foundry unit tests independently cover the canonical and
malformed branches.

This verification-only boundary does not prove that a low-level call occurred,
that return data was copied correctly, or that the token consumed the result in
a complete action transaction. Those compiled-EVM and full-transaction
relationships remain separate refinement work.

### Kontrol/KEVM

Kontrol 1.0.255 with KEVM 1.0.678 rebuilt the exact CANCUN bytecode and passed
all four selected proofs:

| Proof | Result |
| --- | --- |
| `testKontrol_RawSensitiveSelectorsStayClosed():0` | PASS |
| `testKontrol_OperationalFailureStuttersProjection():0` | PASS |
| `testKontrol_NonincreasingFreezeStuttersProjection():0` | PASS |
| `testKontrol_LiquidateExactDeltaReceiptAndFinalLog():1` | PASS |

The final proof imports `erc-trust-log-assertions.k` to check the final
canonical receipt log. Exact proof IDs and timings are in
`evidence/candidate-2/kontrol-results-v2.json`.

### Deterministic build and mutation

Two isolated clean builds produced byte-for-byte identical `TrustToken`
artifact, creation bytecode, and runtime bytecode. The machine-readable result
is `evidence/candidate-2/deterministic-build.json`.

Twelve temporary negative mutations were killed. In addition to
frozen-floor, route-ticket, receipt-order, fail-closed, fixed-action, nonce,
and ERC-3643 bypass faults, the campaign covers FREEZE direction, case
terminality, custody closure, current-policy reversal, and ERC-3643
FREEZE-direction checks. The
machine-readable result is `evidence/candidate-2/mutation-results.json`.

### Abstract model and preserved pilot

The unchanged Isabelle2025-2 `ERC_TRUST` session passed proof audit and closure.
The generated manifest contains 18 TRUST rows and 35 foundation-model rows; the
independent Node reverse checker re-enumerated the same unique key sets. The model negative
mutation campaign remains a model-level gate and does not prove Solidity.

The preserved pilot is byte-for-byte bound by `pilot/evidence/hashes-v2.json`.
Its current local Foundry replay remains 13/13 PASS at 256 fuzz runs. The
previous Certora 13/13 and Kontrol 2/2 results remain historical provenance.
Public-label-only edits changed source/harness file hashes while leaving the
compiled pilot bytecode and CVL rule logic unchanged, so no fresh remote or
symbolic proof run is claimed and those results are not reused as
reference-candidate proof.

## Replaying candidate 2 (history)

The candidate 2 receipts under `evidence/candidate-2/` are replayed against
their own bytes by the candidate 2 tooling, which is kept in the tree:

```text
(cd evidence/candidate-2/implementation && certoraRun certora/TrustFreezeDirection.conf \
  --rule strict_increase_is_the_only_accepted_freeze_shape \
         nonincreasing_freeze_shape_reverts_and_restores_storage)

node scripts/generate-pure-runtime-fixture.mjs --check
node scripts/verify-runtime-binding.mjs --check-receipt
node scripts/verify-current-profile-release-v2.mjs
```

These commands measure candidate 2; the successor replay is the block in
"Successor refinement closure" above.

## Change discipline

A change to a model file, mapped Solidity symbol, verification specification,
dependency commit, compiler setting, evidence hash, or claim disposition must
update this map and regenerate the release manifest in the same change.
Bytecode-level evidence is not regenerated per change: it is recorded once for
the frozen source at the Last Call freeze, and until then the lane index
reports the affected lanes as PENDING. The TRUST 1.2 records and the anchor
receipts are never edited. Historical raw runs and generated directories are
not canonical source.

## TRUST 1.2 registered-execution evidence

The fresh T-REX hook reference of the TRUST 1.2 anchor commit and additional
model invariants are tracked in
[evidence/trust12 at that commit](https://github.com/Oraclizer/erc-trust/blob/af5a5c6ff96b6f41f6d5d232b9822840a8dc9da8/evidence/trust12/README.md).
This tree keeps the same records byte for byte, but not the hook reference
itself. At the anchor commit the published baseline runtimes remained byte-exact, and the new profile and new
formal source had separate validation.
Under the 2026-10-04 completion direction
([decision 13](spec/decisions/13-trust12-completion-scope.md)), TRUST 1.2
completion is defined at the registered-execution scope; general runtime-to-model
correspondence is deferred research and is not a completion requirement.
TRUST 1.2 is complete within the registered-execution scope. The registered-scope central closure is closed, and its fresh
independent assurance, an internal review by a reviewer who took no part in
building the runtime link and not a third-party audit, passed on the sealed
final inputs (`evidence/trust12/assurance/trust12-runtime-link-assurance-seal-v2-final-assurance.json`).
The child session `TRUST12_Accounting_Obstruction` preserves the accounting-only
obstruction and now defines the stronger `state_wf`. Canonical source contains
initial, ordinary-transfer, authority/dependency-change and failure preservation,
and preservation for all six forward and three reversal actions. The nine
regulatory preservation results and linked-run controls have a local kernel
build with 219 declared roots, 236 qualified facts and no oracle dependencies.
The preservation and linked-run/control source reviews passed. The actual
committed-source clean build binds all 48 inputs, both named sessions, and the
fixed foundation and ADS bytes. `model-results.json` records the admitted scope.

`TRUST_Linked_Run.thy` provides the checked run-level extension. Its step predicate
uses the existing admitted success-state function and failure stutters. A run
requires every post-state to be the next pre-state and retains every outcome.
Only Applied observations carry a success receipt. The concrete-run corollary
remains conditional on the runtime link and connected concrete configurations.
The general runtime link remains undischarged. A symbolic harness or a live Full
profile descriptor does not establish end-to-end refinement.

The required TRUST 1.2 gate is
[`verify-trust12-required.mjs` at the anchor commit](https://github.com/Oraclizer/erc-trust/blob/af5a5c6ff96b6f41f6d5d232b9822840a8dc9da8/scripts/verify-trust12-required.mjs),
where all three v3 aggregate entrypoints consume it. Later trees do not contain
this gate. The anchor replay (`scripts/replay-trust12-anchor.sh`,
manual dispatch and candidate release tags) runs it with the anchor's own
scripts, and every change checks only the anchor pins
(`scripts/verify-trust12-anchor.mjs`). `formal-build-replay.json` binds the complete
parent/child source and session graph, the actual foundation and ADS input bytes,
and both recursive proof-audit exports. Its admitted digest is fixed only after
execution and independent review; a new input must reopen that admission.
`aggregate-evidence-audit.md` records the bounded independent review and repairs.
At the anchor commit, a passing aggregate keeps Native, Partial and the pinned fresh Hook feature
results separate from the registered-scope central closure, which is closed and
has passed its fresh independent assurance, and from the three deferred general runtime links.
