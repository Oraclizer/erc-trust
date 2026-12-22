# Contributing to ERC-TRUST

ERC-TRUST is proposed as ERC-8546, and this repository holds its reference
implementation and verification evidence. Contributions that improve technical
correctness, interoperability, verification, reproducibility, and clarity are
welcome. Submission does not guarantee acceptance or a response within a
particular period.

Read the [Code of Conduct](CODE_OF_CONDUCT.md), [Security
policy](SECURITY.md), and [Governance](GOVERNANCE.md) before contributing.

## Choose the right channel

| Contribution | Channel |
| --- | --- |
| Reproducible implementation defect | Bug issue form |
| Specification, conformance, or evidence challenge | Specification issue form |
| Documentation defect | Documentation issue form |
| Potential vulnerability | Private path in `SECURITY.md`, never a public issue |
| Usage or integration question | `SUPPORT.md` |
| Large interface or architecture proposal | Issue-first design discussion |
| Comment on the normative text of the proposal | The [ERC-8546 discussion thread](https://ethereum-magicians.org/t/erc-8546-typed-regulatory-uniformity-for-security-tokens/30634) |

Search open and closed issues before creating a new one. Keep reports narrowly
scoped and include the exact commit and reproduction.

## Discuss first

Open an issue before work that changes:

- public interfaces, events, errors, storage layout, or receipt schema;
- regulatory-action or reversal semantics;
- authorization, policy, epoch, nonce, validity, or replay behavior;
- ERC-7943 or ERC-3643 conformance;
- Foundry, Certora, Kontrol, KEVM, Isabelle, mutation, or deterministic-build
  assumptions;
- claim boundaries, evidence interpretation, or release metadata.

Early discussion avoids work that conflicts with frozen semantics or
verification boundaries. The maintainer may close proposals that duplicate
existing work, broaden the standard without demonstrated interoperability
value, or cannot be verified within the project boundary.

## Development setup

Use the versions pinned in
[`evidence/release-manifest.json`](evidence/release-manifest.json): Foundry
`1.7.1` (Solidity `0.8.36` through `foundry.toml`), Node.js `24.14.0` with pnpm
`11.9.0`, Python 3.12 or later, and PowerShell for the mutation runner.
Isabelle2025-2 is needed only to rebuild the proofs locally; the `Proofs`
workflow builds them on every pull request. Clone with the full Git history:
several checks read the TRUST 1.2 anchor commit
`af5a5c6ff96b6f41f6d5d232b9822840a8dc9da8` (the anchor check and the lane
index and obligation ledger verifiers that run it, the link check, the
mutation-definition binding test, and the release verifier). No other tool,
account, or private service is needed to reproduce the required checks.

### Checks every pull request runs

The `required` check aggregates the jobs below, and `Proofs` builds the
Isabelle session catalog. From the repository root, the Foundry job is:

```bash
forge fmt --check
forge build --sizes
FOUNDRY_FUZZ_RUNS=256 FOUNDRY_INVARIANT_RUNS=256 FOUNDRY_INVARIANT_DEPTH=500 forge test -vv
forge lint
pwsh ./scripts/run-mutations.ps1 -PreflightOnly
node scripts/test-mutation-definition-binding.mjs
```

The SDK, generated-artifact, and repository jobs are:

```bash
corepack enable
corepack prepare pnpm@11.9.0 --activate
pnpm --dir sdk install --frozen-lockfile --ignore-scripts
pnpm --dir sdk test
pnpm --dir sdk smoke:package
node scripts/generate-vectors.mjs
git diff --exit-code -- vectors/conformance-v1.json
node scripts/generate-normative-kernel.mjs --check
node scripts/verify-receipt-schema.mjs
node scripts/independent-reproduction-kernel-v4.mjs --vectors vectors/conformance-v4.json --ethers sdk/node_modules/ethers --schema spec/erc-trust-kernel-v4.json --abi spec/generated/kernel-v4-abi.json --out /tmp/independent-reproduction-kernel-v4.json
diff -q /tmp/independent-reproduction-kernel-v4.json evidence/independent-reproduction-kernel-v4.json
node scripts/independent-reproduction-kernel-v3.mjs --vectors vectors/conformance-v3.json --ethers sdk/node_modules/ethers --schema spec/erc-trust-kernel-v3.json --abi spec/generated/kernel-v3-abi.json --out /tmp/independent-reproduction-kernel-v3.json
diff -q /tmp/independent-reproduction-kernel-v3.json evidence/independent-reproduction-kernel-v3.json
node scripts/independent-reproduction-v3.mjs --vectors vectors/conformance-v2.json --ethers sdk/node_modules/ethers --schema spec/erc-trust-kernel-v2.json --abi spec/generated/kernel-v2-abi.json --out /tmp/independent-reproduction-v3.json
diff -q /tmp/independent-reproduction-v3.json evidence/independent-reproduction-v3.json
forge build
node scripts/verify-normative-kernel-solidity.mjs
node scripts/generate-release-manifest.mjs
node scripts/verify-release.mjs --mode=pr
git diff --exit-code -- evidence/release-manifest.json
node scripts/verify-current-profile-release-v3.mjs
node scripts/verify-current-profile-release-v3.mjs --self-test
node scripts/verify-obligation-ledger-v3.mjs
node scripts/verify-links.mjs
node scripts/verify-public-surface.mjs
node scripts/verify-repository-health.mjs
node scripts/test-proof-ci.mjs
node scripts/verify-public-release-tree.mjs
node scripts/verify-trust12-anchor.mjs
node scripts/verify-trust12-anchor.mjs --self-test
```

The complete Windows current-profile replay is:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/replay-current-profile-release.ps1
```

On the GitHub-hosted `ubuntu-24.04` runner, the implementation and package
jobs normally complete in a few minutes. The Foundry lane uses 256 fuzz runs
and 256 invariant runs at depth 500. The `Proofs` job downloads digest-pinned
Isabelle2025-2 and ADS_Functor, checks out the public commit-pinned formal
foundation, verifies its recorded fourteen-file succession, prepares the
temporary compatibility session, builds every declared session, and audits the
exported proof-trust reports for zero oracle dependencies. Local timing varies
with CPU, disk, and solver availability; each replay reports the exact gate
that fails.

### The TRUST 1.2 anchor

TRUST 1.2 completion evidence binds commit
`af5a5c6ff96b6f41f6d5d232b9822840a8dc9da8`, recorded in
[`evidence/trust12-anchor-v1.json`](evidence/trust12-anchor-v1.json). Do not
edit, add, or remove anything under `evidence/trust12/` or
`evidence/runtime-binding-v3/`, or the anchor lane receipts listed in that record;
`node scripts/verify-trust12-anchor.mjs` fails on any such change, on a
history in which the anchor is not an ancestor, and when a public claim
document stops naming the anchor commit or its claim boundary. The TRUST 1.2 scripts
(`scripts/verify-trust12-required.mjs`, `scripts/test-trust12-required.mjs`,
`scripts/verify-trust12-evidence.py`, and `scripts/trust12/`) validate the
anchor commit and are not expected to pass on a later tree. To replay them,
run `bash scripts/replay-trust12-anchor.sh`, which checks the anchor out into a
temporary worktree and requires its runtimes and TRUST 1.2 checks to be
reproduced. Maintainers run the same replay with the `TRUST 1.2 anchor replay`
workflow, and every candidate release tag runs it.

### The mutation campaign and the obligation ledger

Every pull request checks the mutation anchors. When a change touches the
mutation inputs (`implementation/src`, `implementation/test`, `foundry.toml`,
`vectors/`, `scripts/run-mutations.ps1`, `scripts/mutation-campaign-v1.json`, or
`scripts/lib/mutation-campaign.mjs`), the Mutation campaign job also runs every
declared mutation and fails if any of them survives. It keeps its receipt
as a workflow artifact and never writes the anchor receipt. One mutant build
takes about a minute on a current workstation, so a full run takes about an
hour. The committed receipt `evidence/mutation-results.json` is the receipt
of the TRUST 1.2 anchor commit, so the binding test compares it with the
campaign of that commit. Every fault that the current campaign keeps from
that campaign must equal its anchor definition, and new faults take new
identifiers. An anchor fault that the current campaign no longer declares
must target a file that is no longer tracked, or its anchor text must no
longer occur in its target as often as its definition expects, in which case
the campaign lists it under `retired` with the reason. To run it locally on Windows with Foundry in WSL, use
`powershell -NoProfile -ExecutionPolicy Bypass -File scripts/run-mutations.ps1 -UseWslForge -OutputPath <path outside the repository>`;
on Linux with PowerShell 7, run
`pwsh -NoProfile -File scripts/run-mutations.ps1 -OutputPath <path outside the repository>`,
as the Mutation campaign job does.

When a change touches implementation sources, tests, or anything the
obligation ledger cites, re-render the ledger summary and the central closure
record with `node scripts/verify-obligation-ledger-v3.mjs --write` and commit
them in the same pull request; `node scripts/verify-obligation-ledger-v3.mjs`
checks them on every change. The ledger of this tree is
`evidence/end-to-end-refinement/obligation-ledger-v3-kernel-v3.json`, the
generation of kernel version 3. It replaces the post-anchor ledger
`evidence/end-to-end-refinement/obligation-ledger-v3-post-anchor.json`, which
keeps its bytes as the record of the kernel version 2 tree, and the ledger of
the anchor commit keeps its bytes too. The verifier checks the chain. The rows
of the post-anchor ledger are the anchor rows without the retired rows of the
ERC-3643 Partial adapter and profile governor; each kept row equals its anchor
row except for citations of the targets listed under `removedTargets`, which
records what was removed together with the ERC-3643 references, and any other
difference is listed in that row's `amended` field with the field path and the
reason. The current ledger names the ledger it replaces with its sha256 and
keeps every row and assumption of it, each equal to the replaced entry except
for the fields listed in its own `generationAmended` field, and lists every
row and assumption it adds, with its reason, under `generation`. The
assumptions follow the same rules as the rows.

A change that rewrites code a declared fault mutates, so that the fault's
anchor text no longer occurs as its definition expects, retires the fault in
three steps: it removes the definition from `scripts/mutation-campaign-v1.json`
and lists the fault's identifier with the reason under `retired` in the same
file, adds the replacement fault under a new identifier and recomputes
`campaignDefinitionSha256`, and updates every ledger row that cites the retired
fault, or whose source snippet the change rewrote, through that row's `amended`
field (`generationAmended` in the current generation). A fault whose anchor
text is still in its target cannot be changed or retired this way.

Three kinds of change need a new generation of the ledger or the campaign,
because the succession checks compare both with the records of the TRUST 1.2
anchor commit: adding an obligation row or an assumption, retiring a native or
shared row, and changing or retiring a fault whose anchor text is still in its
target. A new ledger generation is a new ledger file that
`scripts/verify-obligation-ledger-v3.mjs` compares with the ledger it replaces,
as it compares the kernel version 3 generation with the post-anchor ledger;
the same change points the verifier at the new file, keeps the replaced file
byte for byte, and updates the ledger path that
`scripts/verify-current-profile-release-v3.mjs` requires and the documents that
name the ledger. A row may name supporting facts of the child session
`TRUST12_Accounting_Obstruction`; the verifier checks them by name and does not
render them into the generated theory, which belongs to the parent session. A new campaign generation changes the succession baseline that
`scripts/test-mutation-definition-binding.mjs` and `scripts/verify-release.mjs`
read from the anchor commit and pass to `scripts/lib/mutation-campaign.mjs`.

### Bytecode-level evidence

The deterministic build receipt, the runtime bridge and its generated theory,
the two-layer runtime binding, and Kontrol bind exact compiled bytes, and so
does the Certora receipt of the anchor commit; this tree has no Certora
configuration. A pull request does not regenerate them. While a change leaves a lane's inputs
identical to the anchor inputs, the lane inherits the anchor receipt;
otherwise the lane index `evidence/current-profile-release-index-v3.json`
reports it as PENDING. When your change moves a lane, rewrite the index with
`node scripts/verify-current-profile-release-v3.mjs --write`. The ERC-3643
references of the TRUST 1.2 anchor commit are not part of this tree; the
anchor replay rebuilds them from that commit and checks their runtimes against
the anchor records.

This layer is recorded once, for the source frozen before Last Call. The
recorders and verifiers do not write or read successor receipts yet: only the
lane index and the release verifier look in a `successor/` folder under
`evidence/`. At the freeze the maintainers first extend the receipt recorders,
the runtime binding generator and verifier, the obligation ledger verifier,
and the frozen expectations to that folder, and replace the ERC-3643 adapter
and governor subjects those tools still name with the endpoints of the frozen
source, then record the receipts, including a committed mutation campaign
receipt. Only then does the candidate
release workflow require every lane to pass. Describe the evidence for a
change whose source differs from the anchor as an abstract model verified and
bounded implementation evidence.

Several of the every-change checks compare regenerated files against the committed ones, so
when your change touches a protected release input, commit the regenerated
outputs of the kernel generator (`spec/generated/`, `sdk/src/kernel-v3.ts`,
`vectors/conformance-v3.json`, `schemas/receipt.schema.json`,
`schemas/holding-receipt.schema.json`), the independent reproduction receipts,
the lane index when a lane moves, and
`evidence/release-manifest.json` in the same pull request; otherwise the determinism checks fail with a diff showing
exactly what moved. Protected inputs include implementation and verification
source, replay evidence, schemas, vectors, toolchain locks, SDK source and
dependency locks, and release scripts. Ordinary documentation, community
files, and workflow metadata remain subject to the public-surface and
repository-health checks but do not change the release-input root.

Pull Requests run `verify-release.mjs --mode=pr` over the protected inputs and
built runtime. Main and candidate-release workflows run `--mode=full`, which
also checks the protected source-tree root. A dependency bot change to a
protected lock file therefore needs a maintainer regeneration commit before
merge; the bot branch is not granted a manifest bypass.

The repository scanners also refuse project-internal lifecycle identifiers
(milestone identifiers of the shape `M<n>`, `G<n>`, or `FV<n>`, and process
identifiers of the shape `RL-<n>`) in tracked text and file names, and report the exact file, line, and token when they
match. Note that this pattern currently collides with common legitimate
terms, most notably the standard one-letter-one-digit short names of the
two BLS12-381 pairing source groups and of Apple silicon chips: if your
change needs such a term, say so in the pull request so the scanner can
learn the exception explicitly rather than rewording the mathematics.

Three further mechanical rules are enforced by the release-tree check and
are easy to trip without knowing them:

- Markdown files must not contain em or en dashes; the check fails with
  `dash punctuation: <path>`. Use a comma, a colon, or parentheses.
- Adding or removing any tracked file changes the retained-path count, and
  the count is pinned: update `retainedFiles` in
  `evidence/public-release/diet-manifest-v2.json` in the same pull request,
  or the check fails with `retained path count drift`.
- The README badge row is pinned to its exact badge count for the same
  reason; changing the badges means updating the pin in
  `scripts/verify-public-release-tree.mjs` alongside.

The proof lane (`Proofs`) is a required check. Every pull request builds the
complete session catalog with Isabelle's native freshness checks, reusing
state saved by `main` only when it is valid, and audits the exported proof
reports. A change that touches no proof input still runs the build, which
finds the sessions current when valid saved state is available.

Changes to Certora Verification Language rules or K assertions must identify:

1. the property that changes;
2. why the prior property was insufficient;
3. the positive evidence that passes;
4. a negative mutation or counterexample that detects regression.

The candidate 2 Certora entrypoints are preserved as history under
`evidence/candidate-2/implementation/certora/` (`TrustToken.conf` and
`TrustToken.inventory.conf`); the Certora configuration of the TRUST 1.2
anchor commit is
[ERC3643Partial.conf at that commit](https://github.com/Oraclizer/erc-trust/blob/af5a5c6ff96b6f41f6d5d232b9822840a8dc9da8/implementation/certora/ERC3643Partial.conf),
and this tree has no Certora configuration. The KEVM harness is
`implementation/kontrol/TrustTokenKontrolTest.t.sol`. No workflow runs
Certora or the KEVM harness, and the Certora and Kontrol receipts in this
tree are those of the anchor commit.

## Pull Request requirements

A Pull Request should:

- solve one reviewable problem;
- link the issue for non-trivial work;
- explain public claim and compatibility impact;
- add or update tests before changing behavior;
- update architecture, profile, integration, schema, vector, and evidence
  documents when affected;
- preserve exact toolchain and dependency pins unless the change is an
  intentional upgrade;
- include command results or links to Continuous Integration checks;
- contain no credentials, absolute local paths, caches, generated prover
  output, mutation workspace, or raw private logs;
- retain the mandatory unaudited and not-for-production warning where
  applicable.

Maintainers may request a smaller change, additional evidence, or a separate
proposal for normative work. Pull Requests are normally squash-merged after
required checks and review. The public `main` signing baseline starts with the
2026-09-01 launch commit. Earlier history may be unsigned; later `main` commits
must display a verified platform signature.

## Formal verification

The product-specific Isabelle/HOL source is owned by this repository under
`formal/isabelle/ERC_TRUST/`. A regulatory semantic change must update the
model, implementation mapping, claim boundary, and relevant implementation
evidence together.

Do not copy the external Cross-Domain State Preservation foundation into this
repository. `formal-dependencies.lock.json` is the immutable historical proof
closure record. A public foundation successor must be issued as a new lock,
currently `formal-dependencies-public-v1.lock.json`, only after the file map,
theory-source comparison, compatibility-session mutations, and
cross-repository Isabelle build have passed.

Keep authoritative formal sources, claim matrices, replay scripts, dependency
locks, curated final reports, and release manifests in Git. Do not commit:

- pre-mechanization sketches or scratch theories containing `sorry`;
- timestamped build and export directories;
- generated prover caches or mutation workspaces;
- raw console logs that duplicate a curated report;
- local absolute paths, credentials, or private workspace state.

Historical evidence must not be rewritten to appear current. Its hash,
candidate, and disposition belong in the dependency or provenance record.

## Contribution rights and license

Licensing follows the changed path:

- contributions to `docs/ERC-DRAFT.md` are dedicated under
  [CC0 1.0 Universal](docs/LICENSE-CC0.md);
- the four byte-bound historical pilot sources identified in the README retain
  their file-level [MIT license](README.md#mit-license-for-four-historical-pilot-source-files)
  and are not an open contribution surface;
- contributions to `CODE_OF_CONDUCT.md` remain under the Creative Commons
  Attribution 4.0 terms stated in that file, and license legal-code files are
  not an open contribution surface;
- contributions to the implementation, SDK, tooling, project assets, and all
  other first-party repository content without a file-level exception are
  licensed under the repository's
  [BSD 3-Clause License](LICENSE).

By submitting a contribution, you represent that:

- you have the right to submit it;
- it does not knowingly include confidential information or code copied under
  incompatible terms;
- you agree to provide the contribution under the license or waiver that
  applies to the changed path above.

Meaningful contributions may be credited through Git history, release notes,
or a security advisory. Please state a preferred credit name if it differs
from your GitHub identity.

No contribution creates employment, agency, partnership, support, or
acceptance obligations.
