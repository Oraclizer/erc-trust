# Changelog

## Unreleased

- Update the SDK dependency `ethers` to 6.18.0. Its WebSocket dependency had a
  published denial-of-service advisory (GHSA-37g9-w4hg-h9qr). Otherwise its
  code changes only in comments and the version string, and every conformance
  vector reproduces as before.

- Introduce kernel version 4. Independent cases can freeze or restrict the
  same address. The current case target contributes to the address total,
  and the case authority controls amendments and reversals.
- Report the absolute Native ERC-7943 frozen amount with custody backing.
  A decrease in backing emits `Frozen` before `Transfer`. Fix the
  ERC-3643 adapter's reversal destination checks.
- Publish version 4 conformance vectors and the independent reproduction.
  The SDK root selects version 4. Version 3 remains available at `./v3`.

- Implement kernel version 3 (`spec/decisions/16-kernel-version-3.md`). The
  machine source is `spec/erc-trust-kernel-v3.json`: the domain is
  `keccak256("ERC-TRUST/v3")`, the kernel interface identifier `0xebfbf04b`,
  and the native route interface `0x6e88c14c`. The reversal request gains a
  `destination` (13 words, 420 bytes): a `RELEASE` returns the seized tokens to
  its effective destination, another account of the declared prior holder when
  the destination is nonzero, which must differ from the custodian and the
  prior holder and needs an `IDENTITY` binding that declares the holder
  judgment; `UNFREEZE` and `UNRESTRICT` carry zero (reason 6). The `IDENTITY`
  consultation of a `RELEASE` names the effective destination, and the receipt
  and the case keep naming the prior holder. The declaration
  (`ITrustHolderJudgment.judgesHolders()`, `0x2202353c`) is read once at bind
  time, counts only for the exact tag, is recorded only for `IDENTITY`, and is
  part of the binding hash. The optional extension `IERCTrustHolding`
  (`0x4d3937e7`) adds `ISSUE`, `REDEEM`, and `REKEY` under an issuer authority
  register kept apart from the command register, with holding nonces apart
  from command nonces, field and role rules (reason 6), state and amount rules
  (the new reasons 14 and 15), a whole-balance `REKEY`, and a seventeen-field
  holding receipt whose hash commits to the balances and the supply before and
  after and is emitted last by `HoldingOperationApplied`. Codes 1 to 49 of
  class 1 and x00 to x49 of every other class are reserved for the proposal.
  The native token implements all of it, offers no holder burn, and moves the
  domain, window, authority, and dependency-pair checks into functions the
  three request kinds share; its storage additions follow the existing slots.
  The native runtime is 23,631 bytes, 945 bytes below the EIP-170 limit. The
  kernel version 2 machine source and its generated ABI, prose, SDK module, and
  vectors are kept byte for byte as history and are no longer generated. The
  machine source also carries the definitions of the declared prior holder
  (the `SEIZE` effect of `CT-9`) and of custody backing from the proposal
  text, and the vector `NEG-HOLDING-TARGET` notes that a wallet whose custody
  backing comes from being a custodian is refused first by the role rule. The
  case table rows CT-3, CT-6, and CT-7 and step 5 of the validation order now
  carry the proposal text (a `FREEZE` or `RESTRICT` of another subject in an
  open case of its family is reason 10, a second `RESTRICT` of the subject in
  its own case is reason 13, and the authority epoch is checked before the
  registered account), which the machine source had transcribed incompletely
  since kernel version 2; the native token already behaved so. The preState
  and postState of a reversal receipt now observe the receipt's source and
  destination (the subject twice for `UNFREEZE` and `UNRESTRICT`, the
  custodian and the effective destination for `RELEASE`, also when the
  destination is zero), where kernel version 2 observed the reversed action's
  own source and destination; decision 08, item 8, states every observation
  and evidence preimage of the native token, including the holding receipt's
  `assessmentEvidence`, and a test recomputes the reversal observations.

- Change the SDK package root to kernel version 3 (version
  `0.3.0-candidate.1`). This is not compatible: the domain, the interface
  identifier, the reversal request, and the binding hash differ. The kernel
  version 2 helpers move to the explicit `@oraclizer/erc-trust-sdk/v2`
  subpath, so a consumer of the version 2 root changes its import to keep the
  earlier behavior; `./v1` is unchanged. The working label of `main` becomes
  `0.3.0-candidate.1` in the citation file, the evidence mode, and the release
  manifest; `0.2.0-candidate.1` was never tagged, and the receipts of the
  TRUST 1.2 anchor keep the label they were recorded under.

- Test kernel version 3: a unit suite with a positive and a negative case for
  every row of the test table, the encumbered-wallet procedure in one
  transaction through a contract registered in both registers, fuzz properties
  for the supply accounting and the whole-balance replacement, and a holding
  invariant suite that mirrors every balance, the supply, and the frozen
  target under interleaved holding operations, transfers, and freezes. The
  gas tests add the holder-judgment read of an `IDENTITY` rebind, assert that
  the dependencies they rely on are cold before and after every sweep, run the
  delegated command path against a token bound in setup so that the delegated
  account and its target are cold, and `foundry.toml` pins the test gas limit
  at 2^32. A separate author, instructed to read only the version 3 machine
  source, its generated prose and ABI, and the vectors, and not the
  implementation, the SDK, or the other scripts, wrote a specification-only
  program (`scripts/independent-reproduction-kernel-v3.mjs`); it reproduces
  the version 3 vectors in 878 assertions, and continuous integration reruns
  it and the version 2 program.

- Integrate a repair of the Isabelle model of kernel version 3. A typed
  holding operation is admitted only with the kernel domain and an operation
  identifier equal to its derivation (the model has no chain identifier, so
  the derivation quantifies it existentially), and, under the model's
  injective hash encoding, the identifier of an admitted operation differs
  from every command identifier; the
  field rule drops the nonzero identifier, which the derivation implies. The
  completeness assumption on a holder-judging `IDENTITY` dependency is
  required of the retired wallet of a `REKEY` only. A raw rebind records no
  holder judgment, so the judgment comes only from a bind that reads the
  declaration. The holding branch of the transaction abstraction carries no
  command receipt. FREEZE and RESTRICT commands of different chains are
  admitted in turn after a wallet replacement when each is admitted alone,
  by a general theorem of which the frozen and restricted control is an
  instance. The ledger follows: `NAT-HOLD-09` now covers the domain and the
  derived identifier, `NAT-RUN-01` the receipt-free holding branch,
  `NAT-HOLD-10` cites the general theorem, and `A-HOLDER-JUDGMENT-RETAINS`
  states the narrower assumption; the generated ledger theory is
  regenerated.
- Retire five anchor faults of the mutation campaign, add 45, and start a new
  generation of the obligation ledger. The campaign retires the five anchor
  faults whose code moved into the shared checks, each with its reason, under
  the existing retirement rule, so the succession baseline read from the anchor
  commit does not change; it adds 45 faults: their four
  replacements on the shared checks, faults on the release destination, the
  holder judgment, and the holding operations, and faults on the native
  consultation rules that had none (the `IDENTITY` consultation of a
  `RELEASE`, the consultation gas floor and its call charges, the exact return
  length, and the `canTransfer` rule); 100 faults in all. The ledger of the
  current tree is `evidence/end-to-end-refinement/obligation-ledger-v3-kernel-v3.json`:
  it keeps every row and assumption of the post-anchor ledger, which stays
  byte for byte, declares the seven rows whose citations changed (among them
  `NAT-REV-06`, which now also cites
  `release_success_moves_custody_to_effective_destination`), and adds 18 rows
  and the two assumptions the model does not prove: that a holder-judging
  `IDENTITY` dependency approves two accounts only when one holder holds both,
  and that it keeps judging a replaced wallet as its holder's. The ledger
  verifier checks the chain of generations, accepts supporting facts from the
  child session `TRUST12_Accounting_Obstruction` by name, and imports into the
  generated theory every theory a row cites. `FORMAL_VERIFICATION.md` states
  what the model of kernel version 3 does and does not claim, and the current
  meaning of the linked-run names in the TRUST 1.2 anchor records.

- Remove the ERC-3643 references from `main`: the Partial adapter with its
  governor, the TRUST 1.2 hook development reference, their tests and
  fixtures, the Certora harness, the onboarding theory, the T-REX 4.1.3
  preparation and checks, the ERC-3643 profile architecture figure, and the
  machine table of the retired Hook route class record. They remain at the
  TRUST 1.2 anchor commit af5a5c6ff96b6f41f6d5d232b9822840a8dc9da8, whose
  records and receipts keep their bytes; the anchor replay rebuilds them
  there, reproduces their runtimes, and re-verifies their recorded receipts.
  The mutation campaign keeps its 60 native faults. The binding test and the
  release verifier compare the anchor receipt with the campaign of the anchor
  commit, require every fault the campaign keeps to equal its definition in
  that campaign (only new identifiers may be added), and allow an anchor
  fault to leave the campaign only when its target file is no longer tracked,
  or when its anchor text no longer occurs as its definition expects and the
  campaign lists it under `retired`; the release verifier compares a
  successor receipt with the current campaign. The obligation ledger of the
  current tree,
  `evidence/end-to-end-refinement/obligation-ledger-v3-post-anchor.json`,
  keeps the 53 native and shared rows of the anchor ledger, which stays
  unchanged as the anchor record. The ledger verifier requires every other
  anchor row to be a retired adapter or governor row, every kept row to equal
  its anchor row except for citations of the targets that the ledger lists as
  removed with the ERC-3643 references and the fields that the row declares
  as amended, each with its reason, and the assumptions to be those of the
  anchor ledger under the same rule. CONTRIBUTING describes how a change to
  code that a fault mutates retires the fault, and which changes need a new
  ledger or campaign generation. The link check reads
  the path names in the anchor records against the tree of the anchor commit,
  and the public-surface check requires that no source outside the generated
  kernel copy uses an ERC-3643 profile identifier by its name, its value, or
  the string it hashes. The kernel still defines the ERC-3643 profile
  identifiers; no endpoint in this tree reports them, and its status text now
  names only the native endpoint.

- Tighten the consultation gas floor of the native token. Binding a
  dependency now reads its code identifier before its configuration, as every
  consultation does, so the configuration call finds the address warm, and the
  floor checked before each call rises from 106,588 to 109,588 gas: the
  amount from which the 63/64 rule forwards the full 100,000, plus 8,000 for
  what the call charges first, which for a cold EIP-7702 delegated account
  and its cold delegation target is 5,200. Before this change a rebind to
  such an account could forward less than 100,000 gas and report a
  dependency fault. The gas tests now use a dependency calibrated to need
  exactly the documented gas, find the gas at which the shortfall error stops,
  and try every gas value around it for command execution, rebinding to a
  cold dependency, and rebinding to and executing through a delegated one.
  The `RELEASE` test binds an identity dependency that approves only the
  consultation about the prior holder under the reversal tag, and checks that
  the receipt chains the policy evidence before the identity evidence. The
  public draft's Reference Implementation section now limits bytecode-level
  evidence to the anchor commit, and the anchor check reads the draft with the
  other public claim documents. The ERC-7943 theorem for a source with nothing
  bound is renamed `erc7943_nothing_bound_leaves_balance_check_to_base_standard`,
  and `erc7943_bound_units_admit_an_amount_within_capacity` adds the other
  direction for bound units. The native runtime is 20,289 bytes; the ERC-3643
  adapters and governor are unchanged.

- Make the native token follow three rules of the ERC-8546 draft. `RELEASE`
  now consults the `IDENTITY` binding about the declared prior holder after
  `POLICY`, as every action that credits an account does, and its receipt
  evidence chains both answers. A dependency call is made only when the
  transaction can give it the full documented 100,000 gas; otherwise the
  endpoint reverts with `TrustConsultationGasShortfall` instead of reporting
  a dependency fault in class 200, and it copies no more return data than the
  32 or 128 bytes it expects. `canTransfer` compares the amount with the
  ordinary capacity only when the source has a stored frozen target or
  custody backing, and otherwise leaves the balance check to the base
  standard. The ERC-7943 view model in `Token_Compatibility.thy` states the
  same rule and proves both branches: with nothing bound and permission
  granted the view admits any amount, and with bound units it refuses an amount above the ordinary
  capacity and, when permission holds, admits one within it. Tests cover each
  rule, and removing any of the four fixes makes its test fail. The native
  runtime grows from 20,043 to 20,286 bytes. The ERC-3643 adapter and governor
  keep their anchor bytes; the bytecode-level lanes are pending until the Last
  Call freeze, as the policy below states.
  The mutation runner now joins paths with the platform separator, so the
  Mutation campaign job runs the tracked `scripts/run-mutations.ps1` on Linux
  instead of a normalized copy; definitions, detectors, and verdict rules are
  unchanged.

- Bind TRUST 1.2 to its anchor commit and change the continuous-integration
  policy. TRUST 1.2 completion evidence binds commit
  af5a5c6ff96b6f41f6d5d232b9822840a8dc9da8, recorded with its pinned files in
  evidence/trust12-anchor-v1.json. Every pull request and main push now runs
  format, build and size, tests, lint, mutation anchors, the full mutation
  campaign when a change touches its inputs, SDK, vector, and kernel
  determinism, the specification-only reproduction, the obligation ledger and
  its rendered summary, the Isabelle session catalog, the lane index, the
  public surface checks, and a light anchor check: the anchor is an ancestor,
  every file under evidence/trust12 and evidence/runtime-binding-v3, together
  with the anchor lane receipts, keeps its anchor bytes, and the public claim
  documents name the anchor commit and the claim boundary for later source.
  The TRUST 1.2 gate itself is replayed on the anchor commit with that
  commit's own scripts by scripts/replay-trust12-anchor.sh, on manual dispatch
  and on candidate release tags. The runtime bridge, runtime binding,
  deterministic build, Kontrol, and Certora evidence, and a committed mutation
  campaign receipt, are recorded once, for the source frozen before Last Call,
  after the recorders and verifiers are extended to write and read successor
  receipts; until then the lane index reports a lane whose inputs differ from
  the anchor as pending instead of failing. No implementation, test, theory,
  TRUST 1.2 record, or anchor receipt changed. The public documents limit
  TRUST 1.2 statements to the anchor commit and name the ERC-8546 pull request
  and discussion thread.

- Download the pinned Isabelle archive from the versioned Isabelle2025-2
  release site and remove the weekly scheduled proof replay. The archive and
  its SHA-256 are unchanged, and no theory, proof, implementation, ABI or
  runtime input changed. The Proofs workflow and its policy test are inputs
  of the formal identity, so the formal root changed; a local clean rebuild
  of both proof sessions on the new commit produced proof exports
  byte-identical to those of the admitted build. The admitted build
  constants, the registered closure records that bind the formal root and
  the derived records are updated, and
  evidence/trust12/assurance/trust12-runtime-link-assurance-seal-v2-final-assurance-rebinding-v1.json
  binds the 2026-10-05 assurance verdict to the updated final identities and
  lists what changed, what stayed byte-identical, what was run again and
  what was not rerun. The 2026-10-05 assurance was not repeated, and the
  public status statements are unchanged.

- Record the fresh independent assurance of TRUST 1.2. A reviewer who took no
  part in building the runtime link checked the final inputs frozen by the
  published seal and recorded a PASS verdict in
  evidence/trust12/assurance/trust12-runtime-link-assurance-seal-v2-final-assurance.json
  within the replay scope of the seal: the product build, tests and malformed
  input probes on the sealed commit, the mutation campaign of its first attempt
  on byte-identical implementation sources, the saved-mode recomputations, a
  clean CI replay of the public proof sessions, and a comparison of a rebuild
  of the registered gate sessions and one cell session per profile over the
  recorded ancestor heaps with their records. This was an internal review by a
  non-participant, not a third-party audit, and the full runtime-link proof
  chain was not rebuilt from an empty heap store. The ledger records the
  assurance, the central closure is complete at the registered-execution
  scope and the release assessment reports EVIDENCE_READY. TRUST 1.2 is
  complete within the registered-execution scope; the general runtime links
  remain deferred research, and no release or deployment is made.

- Publish the seals of the assurance inputs in evidence/trust12/assurance/.
  The assurance on the first seal returned the work to building because the
  kernel replay comparison did not mask the wall-clock values that audit code
  binds in ML; the replay kit now masks that binding form, and the second seal
  binds the corrected kit. The seal tool records input lists and a kernel
  replay kit, and the independent assurance condition accepts a PASS verdict
  within the replay scope that the seal declares.

- Close the registered-scope central closure of TRUST 1.2 in
  registered-central-closure/closure-v1.json, with its positive, negative and
  compiled-consumer records in the same directory. For each of the ten
  conditions of the reviewed conditions list other than the independent
  assurance, the record cites passing checkpoint records that the required
  gate verifies and names, for every acceptance criterion, the fields of those
  records that show it, with the limit of each where one applies. It resolves
  the four recorded findings with cited evidence and retains A-RUNTIME-LINK,
  A-RUNTIME-LINK-SPEC, A-COMPILER, A-KECCAK, A-DEPLOYMENT, A-EXTERNAL, A-EVM,
  A-LAYOUT, A-MUTATION and A-KEVM-TOOLCHAIN. The kernel facts of the Partial
  and Hook cells come from the gate record, which consumes the cell theorems
  over the storage-reading manifests; the certificate registry, cited for
  coverage and executed code, still names the earlier cell stages. The ledger
  row REGISTERED-CENTRAL-CLOSURE is closed and the release assessment reports
  ASSURANCE_PENDING. The fresh independent assurance remains open, so
  TRUST 1.2 completion is not claimed, and the general runtime links remain
  deferred research. A public verifier runs in the required gate and checks
  every cited record, quoted criterion, named field, finding, retained
  assumption and role record against the tracked files.

- Restate the eighteen registered cells of the Partial and Hook profiles over
  the storage-reading manifests and prove them again without code evaluation.
  Kernel audits find no oracle in the restated cell theorems or in any theorem
  that they depend on, nor in the listed theorems of the restatement, among
  them 142 supporting facts proved again with statements identical to the
  earlier ones. The earlier cell theorems that rest on code evaluation stay in
  the session chain, and the certificate registry still names them; the known
  limitations now state both and count the evaluated steps by stage.

- Record the kernel runs that instantiate the twenty-seven-cell gate of the
  runtime link over the three profiles in registered-gate-checkpoint-v1.json.
  The accepted set of each profile is defined as the image of its registered
  certificates, and the certificate list of the gate is the list of the
  certificate registry, 96 certificates (Native 34, Partial 31, Hook 31).
  Kernel theorems state the gate for the storage-reading manifests of the three
  profiles, that removing any one of the 96 certificates makes the gate false,
  and that the accepted set partitions over the whole registry; each profile
  part also states that every accepted execution runs the code that the profile
  manifest pins and that the accepted set refines the product specification.
  The Partial and Hook cells are built from the restated relations of their
  registered executions. Kernel audits find no oracle and no skipped proof in
  the audited theorems of the three runs. The theorems hold in a locale whose
  assumptions include the recorded hash equations (A-KECCAK), and the
  certificate registry record still names the earlier cell stages. The public
  verifier runs in the required gate and recomputes every criterion from the
  quoted statements; its saved mode rereads every quoted statement and kernel
  marker from the session database that stored it and rehashes the recorded
  input files of every run.

- Resolve the open item of the state and receipt crosswalk that waited for a
  formal reader of storage in the reviewed dispositions: it names the storage
  reader record. The reflection scan accepts the resolved form, and its record
  is written again from the stored build information with the updated
  dispositions; no classification, layout or storage disposition changes.

- Record the storage readers of the three profile manifests in
  storage-reader-checkpoint-v1.json, with the reader tool storage_reader.py.
  For every abstract state field and every crosswalk runtime, the account,
  base slot, mapping depth, key, word and value decoding of the manifests that
  the Native cell theorems and the restated Partial and Hook cell theorems of
  the registered executions use agree with the state and receipt crosswalk: 49
  storage columns agree slot for slot, among them the fifteen Hook adapter
  columns that the crosswalk derives from the Partial layout, no reader reads
  the governor columns, and the other adapter columns are constants of the
  profile or are read from the upstream token. The struct readers read the
  crosswalk sub-records in order and at the member locations of the compiled
  layouts, and kernel theorems state the reader values for the sixteen
  recorded worlds of each adapter profile. The open item of the crosswalk that
  waited for a formal reader is closed by the record. The agreement is between
  definitions and does not show the values of a general execution. The public
  verifier runs in the required gate, and its saved mode rereads every reader
  source from the kernel session database that stored it.

- Record the bounded word guard mutants of the typed entrypoints in
  malformed-word-guard-mutants-checkpoint-v1.json. The product sources hold no
  statement that checks a bounded word; the compiler checks every read of an
  address, uint64, uint48 or enum field of a request in calldata. Each of seven
  mutants weakens one kind of that check in an isolated copy of the product,
  and a new probe runs the same witnesses on the unmodified copy and on each
  mutant. Reading the address, uint64, uint48, action kind or reversal kind
  words truncated to their width, or accepting every action kind word below
  256, turns every witness of that kind on every profile into an execution
  that is accepted or that emits a log, makes an external call or changes
  state. Accepting every reversal kind word below 256 changes no observed
  outcome, because the reversal pairing rule rejects each such witness first,
  while reading that word truncated to eight bits is detected. In the
  unmodified copy the malformed probe also reruns all 305 catalogued recipes on
  the frozen sources: every recipe outside canonical form fails quietly and
  every well-formed control is detected. The witnesses are concrete requests on
  the malformed probe deployments, not the registered certificates; the public
  verifier runs in the required gate and its saved mode rehashes the receipts.

- Record the reflection scan of the typed command paths in
  reflection-scan-checkpoint-v1.json, with the reviewed dispositions in
  reflection-dispositions-v1.json. The scan reads the stored solc build
  information of the exact sources and lists every state write and guard that
  the typed commands of the three endpoints reach (59, 60 and 61 guards and
  17, 12 and 12 written state variables). Every one is classified by the
  state and receipt crosswalk, a consumer snippet of the central ledger or a
  reviewed disposition, none is unclassified, and the compiled layouts of the
  seven profile runtimes agree with the crosswalk. Each of the twelve storage
  variables that the crosswalk left open has a reviewed reason and named
  ledger rows. A classification does not prove a guard sound or a reason
  true, checks that the compiler generates are not listed, and no removal
  negative targets the domain and identifier checks of a reversal request.
  The public verifier runs in the required gate, and its saved mode reruns
  the scan on the stored build information.

- Record the call frames of the registered requests outside canonical form
  in call-trace-checkpoint-v1.json. For each of the 42 registered requests
  (Native 16, Partial 13, Hook 13), the stored KEVM proof graph of its
  certificate enters no call frame between the command entry and the return to
  the calling frame, and the kernel stages supply an empty external call list
  for each of them, so the supplied list equals the list read from the graph.
  The kernel still takes the call list as a supplied field; reading the graph
  relies on the pinned K, KEVM and Kontrol tools recording every call as a
  graph node. The public verifier runs in the required gate, and its saved
  mode rebuilds the private report from the stored graphs and stage sources.

- Bind the state and receipt crosswalk to the central ledger and the earlier
  central closure by the members it reads (the state and receipt identity
  lists and the runtime-only reflection list) instead of by the hash of each
  whole file, so that a regenerated row elsewhere in those files no longer
  makes the crosswalk stale. A test checks that unread members leave the
  binding unchanged and that every read member changes it.

- Add the typed failure probe of the runtime link and its public record
  typed-failure-checkpoint-v1.json. The probe drives all six typed failures
  through an action and a reversal entrypoint of each profile endpoint, 52
  typed failure cases and 8 accepted controls; every case reverts with the
  expected selector and a payload of the exact length that the fixed ABI
  reading of the gate accepts, and its report binds to the request and the
  sender as the gate defines. Four declared mutants each change one revert
  site and unbind the named cases. A build of the frozen sources in an
  isolated copy produces every profile runtime equal to its template, and the
  selector loads of each endpoint runtime are recomputed from that build. The
  public verifier pins the reviewed record and runs in the required gate; its
  saved mode recomputes every receipt and the load scan from the private run
  records and compiled artifacts. Neither mode reruns Foundry or the compiler.

- Add the version 2 route inventory of the runtime link and its public record
  route-inventory-checkpoint-v1.json. Decision 14 classifies the 48 selectors
  of the four Hook runtimes, and decision 15 states the behavior of the eight
  state-changing routes that no closed obligation row names. Each of the 20
  state-changing routes outside the typed commands of the seven profile
  runtimes has a disposition record that a closed obligation row or an
  accepted decision record of its own runtime justifies and that a passed
  test executes on that runtime. The disposition tests run in an isolated
  copy, and their receipt binds the route test files and the implementation
  sources and tests by their hashes. The public verifier pins the reviewed
  record and runs in the required gate; its saved mode rebuilds the inventory
  from the private test and probe receipts. It does not rerun Foundry.

- Disclose in the known limitations that the registered cell theorems of the
  Partial and Hook profiles rest on Isabelle code evaluation (the eval method)
  for concrete computations and depend on the oracle
  Code_Generator.holds_by_evaluation, while the Native cell stages use no
  evaluation step.

- Add the version 2 certificate registry of the runtime link and its public
  record certificate-registry-checkpoint-v1.json. The registry names one
  applied and one not-applied checked certificate for each of the twenty-seven
  profile and operation cells and one checked certificate for each catalogued
  request outside canonical form (Native 16, Partial 13, Hook 13), 96 in all,
  keys the requests outside canonical form by request, and binds each
  certificate to the endpoint code that its recorded world holds outside the
  immutable ranges. The public verifier pins the reviewed record and runs in
  the required gate; its saved mode rebuilds the registry in closure mode from
  the private evidence. The registry reads recorded acceptance; it does not
  rerun the prover or replay kernel sessions.

- Alias private process folder names and omit private maintainer tool paths in
  the Partial RELEASE and Hook closure manifests and the tail preparation
  manifest. Every recorded hash and byte count is unchanged; a private alias
  map, named in each record by hash, restores the names. The public surface
  and repository health scans now reject process step numbers and private
  maintainer tool paths in public text.
- Record the aligned gate relation for the registered requests outside
  canonical form. For the 16 Native, 13 Partial and 13 Hook registered requests,
  prove the gate relation that follows decision 12 (a request whose
  value-reading command does not decode is a full-state stutter with a returned
  malformed result, a model phase label for a call that reverts, whatever its
  revert data) together with the product relation.
  Prove that the earlier gate relation holds only for the requests with empty
  revert output that the bridge does not decode and admits no abstraction for a
  typed revert output or for the nonzero-value request, which the bridge
  decodes. Bind the six saved stages in aligned-gate-checkpoint-v1.json.
  Record the length-guard mutants of the malformed probe in
  malformed-guard-mutants-checkpoint-v1.json: removing one exact calldata
  length guard of each profile endpoint, in an isolated copy, turns the probe's
  requests longer than canonical form into executions with logs, storage writes
  and external accesses. The twenty-seven-cell gate instantiation, the
  registered-scope central closure, the general runtime links and final
  Assurance remain open; the Hook stages retain five conditional reader facts.

- Set the TRUST 1.2 completion scope to registered executions (decision 13).
  Record the 2026-10-04 completion direction and keep the 2026-09-25
  direction as history, move the three general runtime links to deferred
  research rows that keep their declared scopes and closure contracts, and add
  the mandatory registered-scope central closure row. The policy check now
  separates TRUST 1.2 completion from full end-to-end refinement, binds a
  registered closure to the final runtimes, sources, ABI, formal root and
  per-condition evidence, and requires the deferral disclosure. No proof,
  runtime or claim label changes.

- Record the rejected second FREEZE of the Native symbolic test as a
  transaction received from raw texts at the received valuation point. Receive
  the entry frame cells, the second amount binding, the revert status and the
  calldata and revert output through end of input, use the received post-call
  world of the first FREEZE before and after the call, and set the external call
  list empty; decode the calldata and evaluate the output to the typed rejection
  with reason 12. Prove the product rejected relation and the gate bound
  relation with the report bound to the decoded command, the reason pinned to
  FREEZE_DIRECTION and the abstract model's own rejection of the command. Engine
  equivalence, the general runtime links and final Assurance remain open.

- Record dependency-call provenance for the first Native FREEZE. Receive the
  assess target and selector, the configuration call data and, from an exact
  replay of the recorded caller-side prefix, the configuration target and
  static flag. Lex, parse and type the original assess input text, and produce
  both calls with every field taken from received raw texts. Give the thirteen
  original path conditions a hook-gated partial-set meaning with zero-block,
  negative mix hash and bound-removal controls. Record this checkpoint and the
  previously published original-binding-meaning and assess-call-reception
  checkpoints under the Native runtime-link obligation. Engine equivalence, the
  general runtime links and final Assurance remain open.

- Close the Native symbolic FREEZE obligation. Bind same-domain
  direction-guard removal controls on both supply branches of the declared
  two-target domain, the exact rejoin of each original branch and a compiled
  copy without the guard that fails the replayed rejection assertions above
  supply. Receive seven saved Isabelle stages for actual observations, status
  and assess-output typing and call consumption. The complete mutant
  transaction, operational call provenance, the three general runtime links
  and final Assurance remain open.

- Record reception of the fourteen current product model theories and all
  353 explicitly named model roots in one saved captured-source lineage.
  Add source-specific database, namespace, heap and current-input verification
  with public integrity controls. Preserve model declarations and conditional
  runtime-link assumptions; general refinement and final Assurance remain open.

- Record the captured full-source admission checkpoint: raw EOF, complete
  typed substitution, checked declarations, ground query identities and the
  receiver's two decoded observations. Preserve strict native normal,
  number-zero and same-assignment condition-removal results. Add a saved-
  artifact checker and public metadata controls without promoting general
  runtime refinement, independent Assurance or release readiness.

- Replace internal process identifiers in two tracked process-result records
  and the tail preparation tool with descriptive names, and let the
  public-surface scan refuse identifiers of the shape `RL-<n>`.

- Measure requests outside canonical form on the three reference endpoints
  with two probes. The malformed-input probe accepts any revert data and
  requires that the call fails without an external account access, a log,
  or a committed storage write, and the new derived-identifier probe feeds
  each endpoint's own `deriveActionId` or `deriveReversalId` output into the
  typed command functions. The remaining runtime-link conditions follow the
  same rule, and the two preparation findings that this change resolves are
  recorded as resolved.

- Specify requests to the typed command functions that are outside canonical
  form: a wrong calldata length, dirty high bits, an enum out of range, or a
  nonzero call value. Such a request reverts as a full-state stutter that
  changes no state, emits no event, and makes no external call. The proposal
  specifies neither the revert data of that rejection nor which defect of such
  a request is detected first. A reentrant call, made while an earlier call to
  the same endpoint has not returned, may be rejected before any other check.
  Every rule that names an error or a reason, including the validation order,
  applies to a typed command only when the request is in canonical form and the
  call is not rejected as reentrant. `deriveActionId` and `deriveReversalId` are
  specified only for a zero-value call with canonical calldata, and an
  identifier they return does not relax the canonical-form requirement. The
  formal model adds the conformance relation `alpha_transaction_spec`. It
  defines canonical form from the canonical decoders of the kernel, whatever
  the bridge decoder accepts, keeps `alpha_transaction` for a canonical request
  that the bridge decodes, and relates every other request to a full-state
  stutter with unspecified revert data. Both branches are inhabited: the
  out-of-specification branch by a call with a typed command selector and a
  nonzero call value and by a zero-value call whose calldata is only that
  selector, and the decoded branch by a rejected request in canonical form
  under a witness bridge. The runtime bridge is regenerated for the new kernel
  schema text. No contract source, selector, or identifier changes.

- Name the three endpoints under `implementation/` in the kernel status text,
  in the Verified Full profile entry, and in the proposal, the integration
  guide, the architecture overview, the README, the SDK README, decision 06,
  and the known limitations: the ERC-3643 hook adapter reports Verified Full
  as a constructor-sealed development reference, and the profile is no longer
  described as a future class. The
  kernel file states no verification status; the conformance of each endpoint
  is established only by the evidence bound to it.

- Align the validation order of the kernel, the proposal, and decision 08
  with the order that every reference endpoint follows. After the seven common
  checks come the rule on `provenanceCommitment`, `subject`, and `caseId` and
  then a `TERMINAL` case; the field and state rules of an action follow in an
  implementation-defined order; a reversal checks the lifecycle of the
  referenced action, the pairing, and then the current effect; a restriction
  of the route comes last; and the checks of the unencumbered balance of a
  source and of a custody record that an action consumes may follow the
  dependency assessment. The previous text placed the field rules before the
  `TERMINAL` check and the current effect before the pairing, which no
  reference endpoint did. A replayed or stale command is still reported before
  any state-dependent rule.

- Let reasons 6 and 7 of the kernel also name the rejections of the exact-use
  ERC-7943 route (an action or a reversal kind that the route does not carry),
  which the native route text already assigned to them.

- Reuse validated Isabelle heaps and session databases while selecting the
  complete proof catalog on every PR and main push. Always consume every
  current proof audit export; remove duplicate topic-push proof builds;
  preserve weekly, manual clean, and release full replays. Main accepts
  matching state only from its own successful builds or an eligible successful
  merged PR.

- Repair the TRUST 1.2 required-control mutation harness so compiler-bundle
  removals exercise the exact bundle verifier and false mandatory closure
  targets the currently open Native symbolic obligation. Rebind the input seal
  and successor public-tree accounting to the corrected controls. Use the
  actual last-change commit for legacy profile-source preservation, regenerate
  runtime bridge artifacts, and add a theory-only bootstrap that breaks the
  generated-ledger/proof-receipt refresh cycle without promoting a new proof.
  Give the implementation job full Git history for that preservation check,
  and reserve full-release verification for `main` while topic branches use
  the development pull-request boundary. In that boundary, leave historical
  mutation source currency to the separately verified successor lane index.
  Run the heavy implementation and proof workflows once per pull request and
  on `main`, while retaining the fast identity and repository-health checks on
  every branch push.

- Reset TRUST 1.2 release scope to the verified abstract model plus explicitly
  graded profile implementation evidence under declared external tools. Preserve
  general runtime-to-model correspondence as unproved research residuals. Keep
  Native symbolic FREEZE open and require separate Jay approval for any shipping
  exception; add shared validator controls and limited-claim disclosures.

- Add a direct-strict case20 frame theorem for the exact Native CHECK expression
  under the original symbolic word conditions. Preserve an exact structural
  node148 substitution as an unconsumed candidate, record a phase-three branch
  control, and keep both full-node timeouts without inventing a graph edge.

- Resolve the first pending Native storage read with checked finite-map
  definedness helpers and actual SLOAD, push and PC-increment execution under
  the original symbolic domain. Preserve both dependency CSEs and record the
  bounded continuation at node148. A separate abstract case-branch edge has a
  strict post-state cover, while its proxy fallback definedness boundary and
  actual Native consumer remain incomplete.
  Bind exact queries, normalized responses and local proof files without
  claiming symbolic FREEZE completion or EVM-to-Isabelle refinement.

- Prove the TRUST 1.2 structural and accounting invariant across all six
  forward actions and three reversals, with initial, ordinary-transfer,
  governance and failure preservation. Connected abstract runs retain every
  transaction outcome and expose success receipts only for Applied results.
  Typed controls cover disconnected steps, erased outcomes, post-state
  substitution, shared custody, below/above-supply freezes and repeated pops.
  The local 219-root audit reports 236 facts and no oracle dependencies.
  Bind the committed-source clean build and reviewed model results to required
  development admission. The symbolic FREEZE and three general runtime producer
  obligations remain incomplete; 49 admission negatives reject false promotion.

- Record the separate identical-input Booster comparison without reusing a
  no-Booster certificate. It reaches deployed Native calls, then times out at
  900 seconds with no target cover. Required evidence rejects a fabricated PASS;
  the symbolic and runtime obligations remain open. Document the checked producer still
  missing for constructor/storage, command admission, effects and observations.

- Connect the TRUST 1.2 development evidence to every v3 aggregate entrypoint.
  Local Foundry and deterministic receipts retain their actual execution identity;
  a fresh local Isabelle build binds both named sessions and the exact dependency
  inputs captured before and after execution. Pinned-compiler replay covers the
  three preserved runtimes and four Hook runtimes in six semantic projections.
  Thirty-two admission controls and the independent audit's counterexamples check
  missing evidence, paired metadata changes and release promotion. The aggregate
  is consistent in development mode; the open proof obligations and general
  runtime refinement remain explicit. The legacy adapter stays Partial.

- Correct the current ERC-3643 reference from Verified Full to the exact
  `ERC-TRUST/v2/erc3643-partial` profile with `profileKind = PARTIAL` and
  `full = false`. `sealedTopologyLive()` now reports only the narrower one-way
  seal and dependency-code condition. Import manifests verify declared entries
  without claiming completeness; ordinary inbound growth remains a documented
  Partial limitation. Forced transfers now recheck the actual source and
  destination restriction flags after balance and frozen-target synchronization,
  and receipt observations bind actual restriction flags for subject, source,
  and destination. The Verified Full identifier is retained as a TRUST 1.2
  candidate requiring atomic fresh deployment, a complete initial-state gate,
  and a same-transaction token or Compliance hook; it is not implemented here.
- Align the installable SDK, receipt schema, evidence gates, and pre-ERC draft
  with kernel version 2. The package root now exports version 2 while the
  historical helper remains at `./v1`; continuous integration packs and
  installs the actual tarball before checking identifiers, calldata, and both
  receipt kinds. The 17-field receipt schema is generated from the kernel
  machine source and consumed against the generated Solidity struct and all
  action and reversal vectors. Kontrol and Certora receipts require nonzero
  exact proof or rule sets, exact inputs, and run provenance. The mutation
  receipt is bound to the normalized definitions and their exact source hash,
  with the historical run reused only after byte-equality of its definition
  source was established. Ledger claims distinguish killed consumer-removal
  mutations from bounded behavioral negatives, independent reproduction
  separates resolved historical findings from current limits, and repository
  documents describe the successor `main` branch and successor-development evidence without
  a release or refinement-complete claim.
- Rewrite the public packet for kernel version 2. The proposal text
  `docs/ERC-DRAFT.md` is rewritten in EIP-1 form from the kernel machine source
  and the decision records: the types and interface with their identifiers, the
  hash preimages, authorization and replay, the validation order and field
  rules, the outcomes with the definition of a full-state stutter, the case
  transition table, the reversal effects, the receipt with the sourcing of every
  field, the dependency root and epoch, the bound dependency boundary, the two
  reference profiles including onboarding and owned upstream state, the ERC-7943
  route, and the rationale, compatibility, test cases, reference, and security
  sections. The kernel machine source states in prose what the independent
  reproduction had to infer (full-state stutter, the profile interface identifier
  rule, the meaning of `same` in the field rules, the sourcing of reversal receipt
  fields and the external commitment, the per-kind binding epoch), with no value,
  selector, vector, or generated Solidity byte changing. README,
  FORMAL_VERIFICATION, PROFILES, INTEGRATION, ARCHITECTURE, SECURITY,
  COMMUNITY-REVIEW, CITATION.cff, CONTRIBUTING, GOVERNANCE, the specification
  README, the evidence README, the verification summary, and the SDK README
  describe the successor as current and keep the candidate 2 measurements as
  history; `evidence/known-limitations.md` lists what the code, the evidence, and
  the documents do not establish, each entry with its owner. The link checker
  classifies every link (repository, EIP repository, allowlisted external host,
  mailto) and checks that every backtick path names a file or directory in the
  tree. No completion, release, or Full claim is made; the Certora lanes stay
  pending by decision.
- Bind the runtime identity of the three successor endpoints to their evidence. The
  deterministic build receipt records two isolated clean builds of the native token, the
  ERC-3643 profile adapter, and the profile governor; the release manifest binds all three
  creation and runtime hashes; a two-layer runtime binding (`scripts/generate-runtime-binding-v3.mjs`,
  `scripts/verify-runtime-binding-v3.mjs`) records the template identity of the artifacts and
  replays the exact sources under the pinned compiler, requiring the six semantic projections
  to match, rejecting stale receipts, and proving its own classifier against deliberate
  mutants; an independent, specification-only implementation
  (`scripts/independent-reproduction-v3.mjs`) reproduces every identifier, hash, calldata, and
  receipt hash of the conformance vectors and its receipt is checked in continuous
  integration; the claim matrix gains a successor section; and the generated kernel prose
  renders string-valued shape rule entries as text (decision 11). The Certora lanes stay
  pending by decision, so the evidence mode stays successor-development.
- Connect both kernel version 2 endpoints to the abstract model through a central
  obligation ledger (`evidence/end-to-end-refinement/obligation-ledger-v3.json`, checked
  and rendered by `scripts/verify-obligation-ledger-v3.mjs` in CI). The Isabelle session is
  rewritten for kernel version 2: typed commands, the case transition table, the ordered
  dependency root with the global epoch, the unified receipt, custody backing and floor
  arithmetic, the ordinary transfer relation, and the ERC-3643 profile onboarding with the
  import manifest and the single immutable authority. The runtime bridge is regenerated for
  the three successor runtimes by `scripts/generate-runtime-bridge-v2.mjs` (checked in CI)
  and binds runtime hashes, every selector with its route class, storage layouts, error
  selectors, event topics, and the fixed-width guard positions. The candidate 2 bridge
  theories, current-profile theories, and KEVM claim inputs move byte for byte under
  `evidence/candidate-2/formal/`. The four Kontrol proofs are rerun on the successor native
  runtime, and the deterministic build, Foundry, mutation, Isabelle, and Kontrol receipts
  are recorded from the committed tree by the tracked recorder scripts. Every closed ledger row names its source consumer, positive test,
  consumer-removal mutation or behavioral negative (the campaign grows from fifty-one to
  one hundred and eleven faults), and compiled consumer; the two rows that name the undischarged runtime link stay
  open, so the closure is conditional and the claim is "mapped implementation evidence;
  end-to-end refinement incomplete". The unused effect hash of the effect head and effect
  record is removed from both endpoints (decision 10); the storage slots are unchanged. No
  completion, Full, or refinement-complete claim is made.
- Previously wire the adapter then named ERC-3643 Verified Full to kernel version 2. The
  adapter and its governor consume the same generated kernel copy as the native
  token, report the kernel interface identifier, and feed the dependency root
  from the sealed topology (Compliance as the policy binding, the Identity
  Registry as the identity binding, zero settlement and entitlement bindings).
  Onboarding accepts an empty declared-entry list or an import manifest that the
  seal verifies entry by entry against the live upstream state; declared frozen
  amounts and address freezes become imported cases with a live head, so they are
  reversible under the case transition table. Before consuming any command the
  adapter checks that the upstream frozen amount and address freeze flag of each
  account it acts on are exactly the state it declared or applied, and fails
  closed with the new class 300 reason 304 otherwise; upstream state is never
  overwritten or silently adopted. Custody is confined to the adapter, upstream
  execution and views are typed (reasons 400 to 403), topology drift is reason
  300 and dependency code drift reason 200, and the frozen amount of both
  accounts is resynchronised to the owned target after every forced transfer.
  Because an ERC-3643 token freezes an amount rather than a target, balance
  growth between two adapter touches stays transferable until the next touch;
  the profile surface adds `resynchroniseFrozen`, which anyone may call and
  which only raises the upstream frozen amount toward the owned target, and
  `ownedState` for indexers and keepers. The kernel version 1 profile interface, types, decision helpers,
  and error set are removed. The suite runs against two fixtures (a clean-room
  fixture and an independent one that unfreezes on forced transfers and keeps the
  full owner and Agent surface), a stateful campaign drives the adapter through
  freezes, seizures, releases, and custody confiscations, and the mutation
  campaign gains twenty-one adapter and governor faults. No completion, release,
  or current Verified Full claim is made; the profile's runtime identity is bound in the
  runtime assurance change.
- Wire the native token to kernel version 2. The token consumes a generated
  copy of the normative kernel types and interfaces, reports the kernel
  interface identifier and the native route identifier, and implements the
  ordered dependency root with a global dependency epoch, the case transition
  table with its terminal-case guard, the unified action and reversal receipt
  with its kind tag, the reason classes, and the single profile descriptor.
  Delegation, cancellation, the caller-supplied scope hash, and the version 1
  convenience getters are removed. Actions and reversals share one validation
  order (stale and replayed commands are reported before any state-dependent
  rule), a malformed dependency response is reason 202 and only an echo
  mismatch is reason 203, the exact-use route ticket is enforced field by
  field with no stored key, and the stateful campaign drives freeze, unfreeze,
  seizure, release, and custody confiscation through the kernel. The schema
  text gains the custody-case overlay rule (CT-16), the direct-path custody
  backing rule, the dependency failure code mapping, and the statement that
  non-canonical calldata is a decoding failure; no value, selector, or
  identifier changes. The candidate 2 receipts and proof inputs
  move byte for byte to `evidence/candidate-2/`; the successor evidence is
  tracked lane by lane in `evidence/current-profile-release-index-v3.json`
  under `evidence/evidence-mode.json`, where lanes without a receipt for the
  current identity are pending and owned by later changes. The ERC-3643 profile
  adapter still implements kernel version 1. The working label of the successor
  is `0.2.0-candidate.1`; no release, tag, or completion claim is made.
- Add the normative kernel machine source for wire-format version 2 under
  `spec/`, with a generator that emits the Solidity interface, the JSON ABI
  and interface identifier, a human-readable rendering, the TypeScript kernel
  helpers, and six-action, three-reversal conformance vectors. The decision
  records under `spec/decisions/` fix delegation and cancellation removal, the
  case transition table, the ordered dependency root and global epoch, the
  unified receipt preimage, reason classes, the single profile descriptor and
  kernel interface, and the exact interface identity. The SDK tests reproduce
  every vector, recompute every identifier and receipt hash word by word
  without the ABI coder, and consume the negative vectors; a new check
  compiles the generated interface with the pinned compiler and compares its
  method identifiers and interface identifier with the generator's. The
  Solidity candidate under `implementation/` still implements version 1;
  nothing here changes its evidence or its claims.

Candidate 2 repairs the FREEZE-direction mismatch found during independent
pre-publication review and rebinds the implementation, formal model, evidence,
and release tooling to one successor identity. Development history before the
public tree was assembled remains preserved rather than replayed entry by
entry.

- Require every successful `FREEZE` to set a strictly greater absolute target.
  Equal or decreasing forward requests revert without consuming authorization;
  a decrease requires a separately authorized `UNFREEZE` reversal.
- Add two current targeted Certora rules over the production internal shape
  guard, four selected Kontrol proofs, a 12-fault mutation campaign, and a
  seven-subject runtime successor. Two exploratory full Certora jobs remain
  recorded as provider-error UNKNOWN and receive no proof credit.
- Reissue all seven packages and all 49 Core and 24 mandatory Supporting rows
  through current evidence or a verifier-enforced exact two-guard delta. This
  is a successor qualification, not a claim that 73 independent whole-runtime
  proofs were rerun.
- Add the accompanying
  [arXiv paper](https://arxiv.org/abs/2608.29134) and document its versioned
  artifact binding: v1 remains candidate 1 history, while candidate 2 is the
  corrected successor for the replacement line.
- Align the BSD-covered copyright notice with company ownership by naming
  Oraclizer Labs, Inc., while preserving the four byte-bound pilot sources
  under their historical MIT headers. The proposed ERC text remains separately
  dedicated under CC0.
- Establish the public `main` signature baseline at launch. Earlier candidate
  history may be unsigned; later `main` commits must be GitHub-verified squash
  merges.
- Keep the root license machine-detectable as BSD-3-Clause and place the
  complete scoped MIT notice for the four historical pilot sources in the
  README without changing those byte-bound files.

- Established the public release candidate: the immutable Solidity reference
  implementation with compatibility profiles, the TypeScript SDK, the
  specification drafts, and the machine-checkable evidence package.
- Completed the current verification profile: 49 of 49 core refinement rows
  and 24 of 24 supporting rows qualified against seven successor verification
  packages for the repaired source and runtime.
- Implemented the two-layer runtime-binding qualification without changing
  any historical expected hash. Pinned-solc replay and all six semantic
  projections pass for seven subjects; hostile validation kills 42 of 42
  semantic mutations, classifies 7 of 7 packaging-only mutations as
  drift-PASS, and rejects 7 of 7 expected-hash overwrites.
- Kept the Foundry lane green: 31 tests across five suites, two fuzz
  properties at 256 runs each, and three invariants totaling 384,000 calls
  with zero reverts.
- Superseded the publicly unreachable formal-foundation commit with the
  reachable public revision through a new versioned lock. Every ERC proof
  source, statement, qualification receipt, and expected hash is unchanged;
  a fourteen-file mapping verifies the succession, and hostile validation
  rejects all fourteen mapped-file mutations plus missing-registration,
  wrong-import, and wrong-commit overlay mutations. The temporary
  sibling-session overlay clean-builds `ERC_TRUST` with proof audit PASS and
  zero oracle dependencies.
- Limited the release manifest to protected implementation, proof, evidence,
  schema, vector, SDK, lock, and replay inputs. Pull requests verify the
  protected-input mode, while main and candidate-release runs additionally
  verify the protected source-tree root, so documentation changes do not
  force unrelated manifest churn.
- Named the active maintainer, fixed the public tag families to
  `vX.Y.Z-candidate.N` and `vX.Y.Z`, and set the public citation identity to
  `Jinwook Kim` with ORCID `0009-0004-4993-8005`.

The historical `v0.1.0-candidate.1` tag remains immutable. Candidate 2 tagging
and GitHub Release publication are separate maintainer actions; this changelog
does not assert their current presence or absence.
