# Proof-bound historical identifiers

The public candidate retains a finite set of historical identifiers only where
renaming the file or token would change a verified source or an immutable
qualification record. These identifiers are development provenance, not current
workflow stages, approval gates, security roles, or external endorsements.

| Identifier family | Public meaning | Canonical source | Assurance boundary |
| --- | --- | --- | --- |
| `M4` and `TRUST_M4_*` | Historical label for the mandatory current-profile refinement campaign | Isabelle theories and immutable qualification records listed in the allowlist | The label adds no proof credit and must not appear in new source |
| `C0` through `C6` | Stable identifiers for the seven reusable verification packages | Package aggregate and K/Isabelle source | Each package is limited by its recorded assumptions and nonclaims |
| `ACT-*`, `STATE-*`, `BAL-*`, `REV-*`, `ABI-*`, `AUTH-*`, `FAIL-*`, `EXT-*`, `SEP-*`, `ART-*` | Stable row identifiers defined by the refinement inventory | Current-profile row index and named theorem source | A row identifier is not a deployment or legal-truth claim |

The machine-readable allowlist is
`evidence/public-release/proof-bound-identifiers-v1.json`. The public-tree
verifier rejects a new path, a new occurrence, an occurrence-count increase,
or a byte change in an allowlisted file. Its automated scan looks for the
identifiers that the allowlist records, as whole words. Longer names that
contain one, such as `TRUST_M4_*`, and the package and row identifier families
above are governed by reviews and this document rather than the automated scan.
Credentials, personal paths, and external secrets are never allowlisted.
