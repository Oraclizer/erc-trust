# Decision 05: reason classes

Status: frozen in kernel version 2 machine source (`reasonClasses`).

Kernel version 3 (`16-kernel-version-3.md`) adds codes 14 and 15 to class 1
and reserves codes 1 to 49 of class 1 and x00 to x49 of every other class for
the proposal.

## Decision

The `uint16` reason carried by `TrustInvalidCommand`, `TrustRejected`, and
`TrustOperationalFailure` is partitioned into normative classes:

| Class | Range | Error | Meaning |
| --- | --- | --- | --- |
| 1 | 1 to 99 | `TrustInvalidCommand` | the command itself is malformed, stale, mis-shaped, replayed against case state, or mis-paired |
| 100 | 100 to 199 | `TrustRejected` | a completed dependency assessment denied the command |
| 200 | 200 to 299 | `TrustOperationalFailure` | a bound dependency was missing, changed, unreachable, or returned malformed or mismatched data |
| 300 | 300 to 399 | `TrustOperationalFailure` | the endpoint's own topology (a sealed profile) is not in the state required to execute |
| 400 | 400 to 499 | `TrustOperationalFailure` | an upstream token call of an adapter profile failed or produced a wrong post-state |

The listed codes inside each class are normative. An implementation MAY add
codes inside a class and MUST NOT reuse a listed code with a different
meaning. The reason is diagnostic; conformance tests key on the error
selector and the class, not on a specific unlisted code. The native profile's
mapping from dependency-boundary failures to the class 200 codes is fixed in
`profileInterfaces.ITrustBoundDependency.failureCodes`: an outcome word above
2 is a malformed response (202), not an echo mismatch (203).

A consultation that cannot be given the gas the endpoint documents as
forwarded, because the transaction carried too little, is not a dependency
failure and is reported in no class: the endpoint reverts with an error other
than `TrustOperationalFailure` and `TrustRejected`, and a relayer can retry with
more gas. The native endpoint checks the gas before it calls and reverts with
`TrustConsultationGasShortfall`, so it never calls a dependency with less than
the documented 100,000 gas: it requires 109,588 gas left at the call, which
covers the 63/64 rule and what the call charges first (decision 08, item 11).
The same rule applies to an upstream token call of an adapter profile and
class 400. The two ERC-3643 adapters of the TRUST 1.2 anchor commit, Partial and
Hook, predate the rule and are not in the current tree. Added 2026-12-08: a gas shortfall
needs no class of its own, because a relayer only has to tell it apart from a
dependency fault.

## Why

Version 1 used two unrelated numbering schemes: the native token used 1 to 9
and 100 to 205, the adapter used 401 to 411, and neither was written down as
a registry. An indexer could not tell a shape error from a topology error by
looking at the number, and the two profiles disagreed about what 4xx meant.
Classes give a stable coarse meaning without forcing every implementation to
emit identical fine-grained codes.

## Alternatives considered

- Fully normative codes with no room for implementation-defined ones.
  Rejected: it forces every implementation to invent the same failure taxonomy
  down to the last check.
- No registry at all. Rejected: it leaves the observable failure taxonomy of
  the standard undefined.

## Reopen when

- A profile needs a failure class that fits none of the five.
