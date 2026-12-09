# Decision 08: how the native endpoint consumes the kernel machine source

Status: implemented for the native token (`implementation/src/TrustToken.sol`).
At the TRUST 1.2 anchor commit the ERC-3643 profile adapter consumed the same
generated copy (see `09-erc3643-profile-wiring.md`); it was removed from `main`
after that commit.

The native token consumes the generated copy of kernel version 3
(`16-kernel-version-3.md`).

## Decision

1. The generator writes a second, byte-identical copy of the Solidity rendering
   to `implementation/src/generated/IERCTrustKernel.sol`, and its check mode
   rejects any drift between `spec/generated/IERCTrustKernel.sol` and that copy.
   The native token imports the kernel types, the kernel interface, the native
   route interface, the dependency interface, and the ERC-165 interface only
   from the generated copy. No hand-written duplicate of a kernel type exists
   under `implementation/`.
2. The kernel errors are inherited from `IERCTrustKernel` and
   `IERCTrustNativeRoute`; `implementation/src/TrustErrors.sol` keeps only the
   errors the kernel does not define (reentrancy, unsupported selector, zero
   address, insufficient balance and allowance, and a consultation that could
   not be given its documented gas); the version 1 error set was
   removed with the profile change.
3. Native-only records live in `implementation/src/TrustNativeTypes.sol`
   (bindings, authorities, overlay heads and effect records, custody, pending
   route data, the route ticket) and the pure helpers in
   `implementation/src/TrustNativeDecision.sol`. The version 1 type library
   `TrustTypes.sol` and the decision helpers `TrustDecision.sol` (both under
   the removed version 1 source) were removed with the profile change; at the TRUST 1.2 anchor
   commit the adapter kept its own implementation-only records in `ERC3643ProfileTypes.sol`.
4. Every public view of the native token is either an ERC-20 view, an ERC-7943
   view, a kernel view, or a governance write. The version 1 convenience getters
   (`commandHash`, `reversalHash`, `routeLive`, `nonceUsed`, `isRestricted`,
   `getAuthorityState`, `getBindingState`, `caseTerminal`, and the custody,
   settlement, and entitlement record getters) are removed. Tests observe
   restriction through `canSend`, replay through the typed `TrustReplay` error,
   the route ticket through a storage read, and custody through balances and
   `caseRecord`.
5. Settlement and entitlement are not stored as separate records. The receipt
   binds them through `externalCommitment` (decision 04), the action record keeps
   the command hash and assessment evidence, and one-time entitlement
   consumption is tracked by commitment. Custody keeps a per-case record because
   `RELEASE` and custody dispositions consume it; the version 1 custody effect
   chain is dropped because a case holds at most one custody (`CT-10`).
6. The exact-use ERC-7943 route keeps the version 1 shape: the wrapper
   validates, assesses, and consumes, then self-calls the sensitive selector,
   which consumes the ticket and applies the prepared command. The ticket stores
   the command identifier, the selector, the calldata hash, and the dependency
   root and epoch current at preparation; consumption compares every stored
   field against the sensitive call and the current dependency state, and the
   sensitive selector additionally compares the prepared record against its
   arguments. `TrustRouteMismatch` carries an identifier of the rejected call
   (domain, endpoint, selector, calldata hash) that is computed only on failure
   and never stored; no stored key is part of the enforcement. The commitments
   the action record does not retain are held in `PendingCommitments` only for
   the route path and deleted on apply.
7. The receipt hash is computed over the domain followed by the sixteen
   non-hash fields of the memory struct, which are laid out as sixteen
   consecutive words and therefore equal the canonical ABI encoding of
   decision 04. The tests recompute every stored receipt with the ABI coder.
8. Profile-defined preimages of the native token, as kernel version 3 states
   them (`16-kernel-version-3.md`):
   - `assessmentEvidence` of an action receipt is the policy evidence, chained
     by `keccak256(abi.encode(previous, next))` with the identity evidence when
     a destination is present, the settlement evidence for `LIQUIDATE`, and the
     entitlement evidence for `RECOVER`. A reversal binds the policy evidence of
     its own assessment, chained in the same way with the identity evidence for
     `RELEASE`, which consults both bindings about its effective destination:
     the request's `destination` when it is nonzero, and the declared prior
     holder otherwise.
   - `assessmentEvidence` of a holding receipt is
     `keccak256(abi.encode(policyEvidence, identityEvidence))` for `ISSUE`, the
     identity evidence for `REKEY`, and `bytes32(0)` for `REDEEM`, which
     consults no binding.
   - `preState` and `postState` are, read before and after the effect,
     `keccak256(abi.encode(totalSupply, subject, balance(subject),
     frozenTarget(subject), restricted(subject), source, balance(source),
     custodyBacking(source), destination, balance(destination),
     custodyBacking(destination), custodyRecord(caseId),
     freezeHead(subject), restrictionHead(subject), caseRecord(caseId)))`,
     where the frozen target is the stored one, each record and head is its
     stored struct, and `source` and `destination` are those of the receipt:
     for an action, the request's `source` and `destination` (the custodian for
     `SEIZE`); for a reversal, the subject twice for `UNFREEZE` and
     `UNRESTRICT`, and the custodian and the effective destination for
     `RELEASE`. Kernel version 2 observed a reversal at the reversed action's
     own `source` and `destination`; kernel version 3 observes it where the
     receipt says the tokens moved, also for a `RELEASE` with a zero
     destination.
9. `getFrozenTokens` saturates the stored target at the current balance
   (decision 02, cross-case rule); `FREEZE` amendments and `UNFREEZE`
   restoration operate on the stored target. Ordinary transfer capacity first
   subtracts custody backing from the balance and then applies the stored frozen
   target to the remainder, floored at zero; `getFrozenTokens` reports only the
   saturated target, so an integrator that needs the ordinary capacity of a
   custodian account must use `canTransfer`, not `balance - getFrozenTokens`.
   `canTransfer` compares the amount with that capacity only when the source has
   a nonzero stored frozen target or custody backing; otherwise it checks
   permission alone and leaves the comparison with the balance to the base
   standard, as ERC-7943 does.
10. Validation order for actions and reversals alike: domain, identifier,
    replay of the command identifier, validity window, authority epoch and
    account, dependency root and epoch, nonce freshness, the common rule on
    the provenance commitment, subject, and case, and then a `TERMINAL` case.
    An action then checks its field rules and state-dependent rules in an
    implementation-defined order; a reversal checks the lifecycle of the
    referenced action, the pairing, and then the current effect (the live
    head, or the custody record for `RELEASE`); a restriction of the route
    comes last. A replayed or stale command is therefore reported before any
    state-dependent rule. The unencumbered balance of a source and a custody
    record that an action consumes are checked when the action is applied,
    after the dependency assessment. Amended 2026-09-24: `shapeRules.order` and
    the proposal state this sequence, which every reference endpoint follows.
11. Consultation gas. Every call to a bound dependency (`configurationDigest`
    and `assess`) is a `STATICCALL` that forwards exactly 100,000 gas
    (`TrustDependencyBinding.STATICCALL_GAS`). Before each call the endpoint
    requires at least 109,588 gas left (`CONSULTATION_GAS_FLOOR`) and
    otherwise reverts with `TrustConsultationGasShortfall`. The floor is
    100,000 + 100,000 / 63 + 1 in integer arithmetic, from which the 63/64 rule
    of EIP-150 always forwards the full 100,000, plus 8,000 for what the call
    charges before it forwards gas: account access under EIP-2929 (at most
    2,600), access to the delegation target of an EIP-7702 delegated account
    (at most 2,600 more), and the stack work after the check. When it binds a
    dependency, the endpoint reads the code identifier before the
    configuration, as every consultation does, so the address is warm when
    called. A class 200 reason is therefore reported only for a dependency
    that received its full gas, and a relayer that sees the shortfall error can
    retry with more gas. Only the expected number of return bytes (32 or 128)
    is copied, so an overlong return cannot consume the endpoint's gas. Added
    2026-12-08; amended the same day: the margin was 5,000 and binding read
    the configuration first, so a rebind to a delegated account whose address
    and delegation target were both cold could forward less than 100,000 gas.

## Why

Copying the generated file keeps `forge build`, the Certora and Kontrol tools,
and the release manifest inside the `implementation/` root that they already
treat as the compilation unit, while the generator check makes the copy
incapable of drifting from the machine source. A remapping to `spec/generated`
would have moved a normative input outside the tool roots and outside the
mutation source root.

Removing the convenience getters and the separate settlement and entitlement
records recovers the runtime budget that the larger receipt, the case records,
the dependency root, and the live profile descriptor need: the native runtime
went from 24,177 bytes with a 399-byte margin to 20,474 bytes with a 4,102-byte
margin under the same pinned compiler settings (measured by `forge build --sizes`
during the implementation change). After the formal connection change removed the
unused effect hash the native runtime is 20,043 bytes with a 4,533-byte margin
at the TRUST 1.2 anchor commit, recorded in
`spec/decisions/10-refinement-closure.md` and bound by
`evidence/deterministic-build.json`; `evidence/release-manifest.json` records
the size of the current tree.

## Consequences

- The candidate 2 proof inputs and receipts move byte-for-byte to
  `evidence/candidate-2/`; the successor lanes start from
  `evidence/current-profile-release-index-v3.json` under
  `evidence/evidence-mode.json`.
- The refinement ledger must map the abstract settlement and entitlement records
  onto the action record plus receipt projection rather than onto dedicated
  storage.

## Reopen when

- A profile needs a dedicated on-chain settlement or entitlement record view;
  it must then be added as a profile interface with its own identifier, never as
  a kernel function.
- The generated copy and the specification copy are ever allowed to differ.
