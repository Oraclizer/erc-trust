# ERC-TRUST Isabelle/HOL entry

This directory contains the model-level formal verification package for
ERC-TRUST, Typed Regulatory Uniformity for Security Tokens.

## Ownership and dependency

`ERC_TRUST` is an independent, product-owned Isabelle session in the
`erc-trust` repository. It uses `Cross_Domain_State_Preservation` as its parent
session because the TRUST model depends on the regulatory state machine and
regulatory-action composition theory defined in the external
`formal-verification` repository. The dependency does not make ERC-TRUST part
of the CDSP entry or transfer product ownership.

## Theory order

The authoritative order is the session declaration in `ROOT`. The theories
of kernel version 2 come first: the base regulatory model and claim
boundary, the compositional state, the state ABI normal form, the generated
runtime bridge (`TRUST_Runtime_Bridge_Generated.thy`, written by
`scripts/generate-runtime-bridge-v2.mjs`), the C0 decoder slices and the
decoder guard word theorems, the bound dependency assume/guarantee theory, the
retrieve relation, the transaction refinement, the reusable summaries, the
end-to-end composition with its undischarged `runtime_link` locale assumption,
the out-of-specification refinement (`TRUST_Out_Of_Spec_Refinement.thy`) with
its undischarged `runtime_link_spec` locale assumption, the rendered obligation ledger
(`TRUST_Obligation_Ledger_Generated.thy`, written by
`scripts/verify-obligation-ledger-v3.mjs`), and the proof-bound row corollaries.
`Proof_Audit.thy` remains last. The candidate 2 bridge and current-profile
theories are preserved under `evidence/candidate-2/formal/isabelle/ERC_TRUST/`
and are not part of the session.

Three theories add kernel version 3: the request shapes of version 3, a
calldata layout (`TRUST_Kernel_V3_Abi.thy`), and two theories of rules over
the compositional state, the consultations of the bound dependencies with the
bind operation (`TRUST_Dependency_Consultation.thy`) and the typed holding
operations ISSUE, REDEEM, and REKEY with their domain and identifier checks
(`TRUST_Holding_Operations.thy`). The reversal rules in
`TRUST_Transaction_Refinement.thy` carry the RELEASE destination of version 3.
The same-holder judgment of an IDENTITY dependency is an assumption of the
theorems that use it; the session does not prove it. The generated runtime
bridge and the `runtime_link` assumptions still describe the version 2 anchor
runtime, and no theory links the version 3 rules to compiled code.

The child session `TRUST12_Accounting_Obstruction`
(`../TRUST12_OBSTRUCTIONS/`) proves the version 3 results that need the
state invariant. An admitted holding operation and a RELEASE to another
account preserve it. When a custody case could be released to its declared
prior holder, an admitted REKEY replaces that holder's wallet by a receivable
new wallet, and the holder judgment of the IDENTITY dependency is sound and keeps
judging the replaced wallet as its holder's, a RELEASE of the case to the new
wallet is admissible by the endpoint rules, its IDENTITY consultation is
approved, and the new wallet then holds its earlier balance, the replaced
wallet's balance, and the custody amount. The replacement of a wallet that a
freeze or a restriction holds is admitted request by request when each
request meets its own preparation conditions, and along a linked run from a
well-formed state that starts within the uint256 range the total supply and
every balance stay within it. Its concrete controls set each refused holding
request beside an admitted one that differs from it in one respect.

## Build

From the `erc-trust` repository root, first verify the pinned external
formal-foundation checkout and prepare a temporary compatibility session:

```bash
node scripts/verify-formal-foundation-supersession.mjs --foundation-root /path/to/formal-verification --prepare-overlay /temporary/path/formal-foundation-overlay
isabelle build -d /path/to/ADS_Functor -d /temporary/path/formal-foundation-overlay -d formal/isabelle ERC_TRUST
isabelle build -o document=pdf -d /path/to/ADS_Functor -d /temporary/path/formal-foundation-overlay -d formal/isabelle ERC_TRUST
```

The tracked release PDF is `release/ERC_TRUST.pdf`. Generated
`document.pdf` files outside that release path are build outputs and are not
the release artifact. The existing release manifest preserves the original
build provenance from before the ownership relocation.

## Evidence lifecycle

`evidence/model-verification/` tracks the claim matrix and replay scripts.
Running those scripts produces `evidence/model-verification/out/`, which is ignored because timestamped
exports, mutation workspaces, and console logs are generated artifacts. The
preserved closure and release hashes are recorded in the immutable historical
`formal-dependencies.lock.json`. The current public foundation and temporary
session procedure are recorded in `formal-dependencies-public-v1.lock.json`.

Public verification packages should expose the source, scripts, claim
boundary, final report, and sealed artifact hashes. Raw run bundles belong in
release/CI artifacts or a private provenance archive, not in the canonical
source tree.

## Claim boundary

The session establishes mechanically verified regulatory dynamics over the
declared abstract domain. It does not establish legal title, judicial
validity, off-chain evidence truth, Solidity-bytecode conformance, or
deployment correctness.
