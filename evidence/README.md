# Evidence

This directory holds the machine-checkable evidence that backs the claims in
the top-level README and `FORMAL_VERIFICATION.md`. Every file here is either
an input a verifier consumes or a summary that points at one.

Start with:

- [`claim-matrix.md`](claim-matrix.md): which claim is backed by which
  artifact, tool, and command.
- [`verification-summary.md`](verification-summary.md): the successor results
  lane by lane, with the candidate 2 results kept as history.
- [`known-limitations.md`](known-limitations.md): what the code, the evidence,
  and the documents do not establish, with the artifact that owns each entry.
- [`trust12/README.md`](https://github.com/Oraclizer/erc-trust/blob/af5a5c6ff96b6f41f6d5d232b9822840a8dc9da8/evidence/trust12/README.md):
  the TRUST 1.2 records of the anchor commit: its hook profile, its
  registered-execution evidence, and its independent assurance. The link opens
  the file at that commit, which also has the scripts that check the records.
- [`trust12-anchor-v1.json`](trust12-anchor-v1.json): the TRUST 1.2 anchor
  commit, the files kept at their anchor bytes, and the checks that hold them
  there. TRUST 1.2 completion evidence is limited to that commit.
- [`trust-ref-matrix.md`](trust-ref-matrix.md): the candidate 2 obligation
  matrix, kept as history; the successor map is the obligation ledger under
  `end-to-end-refinement/`.

Contents:

| Path | What it is |
| --- | --- |
| `release-manifest.json` | Hash binding over the protected release inputs; regenerated and diff-checked in CI |
| `evidence-mode.json` | Whether pending evidence lanes are acceptable (successor development) or not (release) |
| `current-profile-release-index-v3.json` | Lane-by-lane evidence index of the successor code, written and checked by `scripts/verify-current-profile-release-v3.mjs` |
| `trust12-anchor-v1.json` | The TRUST 1.2 anchor record: commit, anchor identities, pinned files, and the every-change and anchor-replay checks |
| `deterministic-build.json`, `foundry-results-v3.json`, `mutation-results.json`, `isabelle-results-v3.json`, `kontrol-results-v3.json` | Lane receipts recorded at the TRUST 1.2 anchor commit by `scripts/check-deterministic-build.ps1`, `scripts/record-foundry-results-v3.mjs`, `scripts/run-mutations.ps1`, `scripts/record-isabelle-results-v3.mjs`, and `scripts/record-kontrol-results-v3.mjs`, kept byte for byte. Receipts for later source go under `successor/` at the Last Call freeze, after the recorders and verifiers are extended to write and read that folder; until then a lane without a receipt for the current identity is pending in `current-profile-release-index-v3.json`, and the mutation campaign reruns in continuous integration whenever its inputs change |
| `end-to-end-refinement/` | The obligation ledger of this tree (`obligation-ledger-v3-kernel-v3.json`), the post-anchor ledger it replaces (`obligation-ledger-v3-post-anchor.json`), and the unchanged ledger of the TRUST 1.2 anchor commit (`obligation-ledger-v3.json`), the rendered summary and central closure record, and the runtime bridge schema and manifest generated from the three runtimes of the anchor commit (decision 10) |
| `runtime-binding-v3.json`, `runtime-binding-v3/` | The two-layer runtime binding of the three runtimes of the TRUST 1.2 anchor commit: artifact template identity and pinned-compiler replay with the exact compiler inputs (decision 11) |
| `independent-reproduction-kernel-v3.json` | The specification-only reproduction of the kernel version 3 conformance vectors, by a separate author instructed to read only the definition and the vectors and not the implementation; rerun and compared in continuous integration |
| `independent-reproduction-v3.json` | The specification-only reproduction of the kernel version 2 conformance vectors, by a separate author instructed in the same way; rerun and compared in continuous integration |
| `candidate-2/` | The candidate 2 receipts, proof inputs, and superseded formal artifacts, preserved byte for byte (see its own README) |
| `mutator-inventory.md`, `pilot-*`, `clean-room-provenance.md` | Mutation inventory, the byte-bound pilot, and the clean-room provenance record |
| `model-regression.json`, `isabelle-solidity-applicability.md` | Model-level regression and applicability notes |
| `public-release/` | Release identity records: supersession manifests, the proof-bound identifier allowlist, and terminal receipts |
| `trust12/` | TRUST 1.2 evidence of the anchor commit: its hook profile, the registered-execution runtime link, the registered-scope central closure, the independent assurance report and its input seals, the obligation ledger, and the release policy; start with its README |

To replay the binding checks locally, follow the quickstart in the top-level
README; `scripts/verify-release.mjs` and
`scripts/verify-current-profile-release-v3.mjs` read these files directly.
