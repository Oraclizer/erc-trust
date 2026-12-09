# Normative kernel machine source

This directory holds the single machine-readable source of the ERC-TRUST kernel
wire format: the domain constant, enums, request and receipt structs, hash
preimages, the kernel interface and its ERC-165 identifier, shape rules, the
case transition table, reason classes, and profile descriptors.

> **Unaudited. Not for production.** The kernel described here is version 3 of
> the wire format (`decisions/16-kernel-version-3.md`): version 2 with a
> destination in the reversal request, by which a `RELEASE` returns seized
> tokens to another account of the declared prior holder, a holder-judgment
> declaration of the `IDENTITY` dependency, and the optional extension
> `IERCTrustHolding` for typed holding operations. The native token under
> `implementation/` consumes the generated copy of this kernel
> (`decisions/08-native-wiring.md`); at the TRUST 1.2 anchor commit the
> ERC-3643 partial adapter (`decisions/09-erc3643-profile-wiring.md`) and the
> ERC-3643 hook adapter consumed kernel version 2 as well. The abstract model
> and the obligation ledger connect the native token
> (`decisions/10-refinement-closure.md`); the runtime identity of the successor
> code is bound by the runtime assurance change
> (`decisions/11-runtime-assurance.md`). Conformance of an endpoint is
> established only by the evidence lanes in
> `../evidence/current-profile-release-index-v3.json`, never by this directory.

## Layout

| Path | Role |
| --- | --- |
| `erc-trust-kernel-v3.json` | The normative machine source. Edit this file and regenerate; never edit generated files. |
| `decisions/` | Decision records that explain why the kernel has the shape it has, what was rejected, and what would reopen each decision. |
| `generated/IERCTrustKernel.sol` | Generated Solidity types and interfaces. |
| `../implementation/src/generated/IERCTrustKernel.sol` | Byte-identical copy consumed by the native token; the check mode rejects any drift between the two. |
| `generated/kernel-v3-abi.json` | Generated JSON ABI, selectors, calldata lengths, and interface identifiers of the kernel and of each profile interface. |
| `generated/kernel-v3.md` | Generated human-readable rendering of the schema. |
| `../sdk/src/kernel-v3.ts` | Generated TypeScript types and hash helpers. |
| `../vectors/conformance-v3.json` | Generated conformance vectors for the six actions, four reversals (one to another account of the holder), and three holding operations. |
| `../schemas/receipt.schema.json` | Generated canonical JSON schema for the 17-field action and reversal receipt. |
| `../schemas/holding-receipt.schema.json` | Generated canonical JSON schema for the 17-field holding receipt. |

The kernel version 2 machine source `erc-trust-kernel-v2.json` and its
generated artifacts (`generated/kernel-v2-abi.json`, `generated/kernel-v2.md`,
`../sdk/src/kernel-v2.ts`, `../vectors/conformance-v2.json`) are kept byte for
byte as history. The generator no longer writes them, and the SDK exposes the
version 2 helpers under its `./v2` subpath.

## Regenerate and check

```bash
pnpm --dir sdk install --frozen-lockfile --ignore-scripts
node scripts/generate-normative-kernel.mjs
node scripts/generate-normative-kernel.mjs --check
pnpm --dir sdk test
```

The generator recomputes the domain, tag, profile, and interface identifiers
from their strings and function signatures and refuses to run when a literal in
the schema disagrees with the recomputation. Continuous Integration runs the
check mode, so a schema edit without regeneration, or a hand edit of a
generated file, fails the build.

## Independent reproduction

An implementer or indexer should be able to reproduce every value in
`vectors/conformance-v3.json` from `erc-trust-kernel-v3.json` and the decision
records alone, without reading the generator, the SDK, or the Solidity under
`implementation/`. The reproduction needs keccak-256, the ABI encoding of
static tuples, and the ABI rule for function selectors, all of which the
schema restates under `hashes.encoding`; nothing else. If a value cannot be
reproduced from the schema text, that is a defect in the schema, not in the
reproduction. Such a reproduction exists for each version:
`scripts/independent-reproduction-kernel-v3.mjs`, whose author was instructed
to read only the version 3 machine source, the generated prose and ABI, and
the vectors, and not the implementation, the SDK, or the other scripts,
records `evidence/independent-reproduction-kernel-v3.json`, and
`scripts/independent-reproduction-v3.mjs` records
`evidence/independent-reproduction-v3.json` for version 2. Continuous
integration reruns both. How each program was written is its author's
report, not a property the program checks. The specification corrections the
version 2 program produced are recorded in `decisions/11-runtime-assurance.md`;
the version 3 program's findings, now all resolved in the machine source, are
in its receipt.

## Relationship to the release manifest

The successor release manifest (`evidence/release-manifest.json`) protects
`spec/` as one of its roots, so the schema, the decision records, and the
generated renderings are bound to the same identity as the code they govern.

## Relationship to the draft

`docs/ERC-DRAFT.md` is the prose proposal written from the kernel version 2
schema; its text has not yet been revised for version 3. Until it is, the
version 3 schema and its generated rendering `generated/kernel-v3.md` are the
statement of version 3. When the prose and the schema disagree the schema is
the authority and the prose is corrected.
