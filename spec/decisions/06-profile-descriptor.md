# Decision 06: one profile descriptor and one kernel interface for every endpoint

Status: frozen in kernel version 2 machine source (`structs.ProfileDescriptor`,
`profiles`, `interface`). Native endpoint wired (`implementation/src/TrustToken.sol`, see
`08-native-wiring.md`). At the TRUST 1.2 anchor commit the ERC-3643 profile adapter was wired
(`09-erc3643-profile-wiring.md`) and the ERC-3643 hook adapter reported the Verified Full
identifier (item 4); both were removed from `main` after that commit.

Kernel version 3 (`16-kernel-version-3.md`) computes the profile identifiers
from version 3 strings and adds the optional extension `IERCTrustHolding`.

## Decision

1. Every endpoint, native token or profile adapter, implements the same
   `IERCTrustKernel` interface with the same ERC-165 identifier. There is no
   longer a separate profile interface with a different function set and a
   different `trustProfile()` shape.
2. `trustProfile()` returns one `ProfileDescriptor`: `profileId`,
   `profileKind`, `standardVersion`, `actionMask`, `reversalMask`,
   `underlyingToken`, `manifestHash`, `full`, `proxySupported`.
3. A Full profile computes `full` from all live conformance conditions and
   never stores a stale success bit. A Partial or Unsupported profile reports
   `full = false`. At the TRUST 1.2 anchor commit the ERC-3643 partial adapter
   exposed its narrower `sealedTopologyLive()` predicate separately and never
   mapped it to `full`.
4. The profile identifiers are `keccak256("ERC-TRUST/v2/native-full")`,
   `keccak256("ERC-TRUST/v2/erc3643-partial")`, and
   `keccak256("ERC-TRUST/v2/erc3643-verified-full")`. The last names the
   TRUST 1.2 class for a hook-enabled fresh deployment: at the TRUST 1.2
   anchor commit the ERC-3643 partial adapter never reported it, and the
   ERC-3643 hook adapter did. The strings name profile meaning, not a
   repository.
5. Views that only one profile needs (custody, settlement, and entitlement
   records; the exact-use ERC-7943 route) live in profile interfaces with
   their own identifiers and are not part of the kernel identifier.
6. A non-mutating assessment view is OPTIONAL. An implementation that offers
   one MUST name it `assessRegulatoryAction` or `assessRegulatoryReversal`,
   MUST take the same single request parameter as the corresponding execute
   function, MUST be `view`, and MUST produce the same outcome the execute
   path would produce for the same request and state (returning on
   applicable, reverting with the same typed error otherwise). These views
   are not part of the kernel interface identifier. The execute path itself
   already reveals the outcome class through its typed errors under a
   simulated call, which is why the view is optional.

## Why

In version 1 the native token exposed `IERCTrust` (identifier `0x15e0c235`,
ten functions) and the adapter exposed `IERCTrustProfile` (identifier
`0xbcc2afa9`, eight functions). `trustProfile()` returned three values on one
and four on the other. A registry, wallet, or indexer therefore needed two
code paths and two probes to answer the single question "does this endpoint
speak ERC-TRUST". One versioned interface, one command format, one receipt
format, and one discovery shape for both profiles is the condition under
which a single integrator code path can serve both.

The version 1 native token also stored `full` implicitly as a constant
(`trustProfile` was `pure`), which cannot express a dependency drift.

## Alternatives considered

- Keep two interfaces and document both identifiers. Rejected: it fails the
  single-endpoint requirement and doubles integrator cost.
- Make the assessment view mandatory. Rejected: the execute path under a
  simulated call already distinguishes applicable, rejected, and operational
  failure by error selector without state change, and a mandatory second
  surface creates a divergence risk between two decision paths for no
  additional observable.

## Consequences

- The kernel identifier is computed from nine functions; the native route
  interface and the dependency interface have separate identifiers.
- The native token's convenience getters that are not part of any declared
  interface are candidates for removal when the implementation is wired,
  which recovers runtime size.

## Reopen when

- A profile cannot report `full` from live state without an external call it
  is not allowed to make; it must then report `PARTIAL` and explain.
