# Clean-room and dependency provenance

The Solidity reference is BSD-3-Clause. All production source files carry an
SPDX identifier.

The ERC-3643 compatibility work uses only publicly documented function
signatures and behavioral descriptions. No GPL ERC-3643 implementation file
was copied, translated, or adapted. The repository's
`IERC3643External.sol` contains narrow interface declarations; the
`MockERC3643Token` is an independently written test-only conformance fixture
and explicitly is not an ERC-3643 implementation.

Current status: the paragraph above describes the TRUST 1.2 anchor commit
`af5a5c6ff96b6f41f6d5d232b9822840a8dc9da8`. The ERC-3643 compatibility work,
including those two files, was removed from `main` after that commit and
remains there.

SDK runtime dependency:

- `ethers@6.18.0`, MIT

SDK development dependencies:

- `typescript@7.1.2`, Apache-2.0
- `@types/node@26.6.12`, MIT
- `ajv@8.20.0`, MIT

Exact transitive versions and integrity hashes are in `sdk/pnpm-lock.yaml`.
The installed transitive license inventory contains only MIT, Apache-2.0,
BSD-3-Clause, and 0BSD packages. `pnpm audit` reported no known vulnerabilities
for the locked graph on 22 December 2026. This is a time-bound registry result,
not a continuing security guarantee.
Foundry, Solidity, Certora, Kontrol, KEVM, and Isabelle versions are recorded
in `evidence/release-manifest.json`; they are build/proof tools, not linked
runtime dependencies of the Solidity contracts.
