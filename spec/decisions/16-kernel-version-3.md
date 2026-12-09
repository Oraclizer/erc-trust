# Decision 16: kernel version 3: release destinations, the holder judgment, and typed holding operations

Status: kernel version 3 machine source (`spec/erc-trust-kernel-v3.json`:
`domain`, `tags`, `structs.ReversalRequest`, `structs.HoldingRequest`,
`structs.HoldingReceipt`, `shapeRules.reversal.destination`,
`shapeRules.holding`, `hashes.bindingHash`, `hashes.operationId` to
`hashes.holdingReceiptHash`, `profileInterfaces.ITrustHolderJudgment`,
`profileInterfaces.IERCTrustHolding`, `reasonClasses`), 2026-12-09. Native
endpoint wired (`implementation/src/TrustToken.sol`). The kernel version 2
machine source and its generated artifacts are kept byte for byte as history.

## Decision

1. The kernel domain is `keccak256("ERC-TRUST/v3")`, and every tag and profile
   identifier is computed from a version 3 string. The kernel interface
   identifier is `0xebfbf04b`; the native route interface keeps its functions
   and its identifier becomes `0x6e88c14c`, because its reversal function takes
   the version 3 reversal request.
2. `ReversalRequest` gains `destination`, an address placed after `reversal`,
   so a reversal is 13 static words and its calldata 420 bytes. Only `RELEASE`
   uses it: zero names the declared prior holder, and a nonzero value names
   another account of the same holder. `UNFREEZE` and `UNRESTRICT` carry zero
   (reason 6, checked with the common rule). A nonzero `RELEASE` destination
   differs from the custodian and from the declared prior holder of the case's
   custody record, and only an endpoint whose `IDENTITY` binding judges holders
   admits it (reason 6, checked after the current effect).
3. The effective destination of a `RELEASE` is its destination when that is
   nonzero and the declared prior holder otherwise. It receives the encumbered
   amount, it is the destination of the `IDENTITY` consultation, and it is the
   receipt's `destination`. The action record, the case, and the receipt
   `subject` keep naming the declared prior holder.
4. An `IDENTITY` dependency declares that it judges holders through the optional
   view `judgesHolders()` of `ITrustHolderJudgment` (`0x2202353c`), returning
   `HOLDER_JUDGMENT_TAG`. The endpoint reads the declaration once, when it binds
   the dependency, with the consultation gas. Only an exact 32-byte return equal
   to the tag counts; a missing function, a revert, a return of another length,
   or another value records no judgment, and a read that cannot be given the
   documented gas reverts the bind. Only an `IDENTITY` binding records the
   judgment, and it is part of the binding hash, between the schema and the
   epoch, so a changed declaration takes effect only through a rebind, which
   changes the dependency root.
5. The optional extension `IERCTrustHolding` (`0x4d3937e7`) adds
   `executeHoldingOperation`, `deriveHoldingOperationId`, and
   `holdingReceiptHash` for three typed holding operations: `ISSUE`, `REDEEM`,
   and `REKEY` (the replacement of a holder's wallet). A holding request is 14
   static words, 452 bytes of calldata. A holding operation belongs to no case
   and changes no regulatory state: no case, head, frozen target, restriction
   flag, custody record, custody backing, action record, or command receipt.
6. Only the account registered for the request's issuer authority submits a
   holding operation. The issuer register is apart from the command register,
   advances its own epoch on every change, and emits
   `TrustIssuerAuthorityChanged`; neither register gives the other's right.
   Holding nonces are keyed with `HOLDING_NONCE_TAG` and never share a key with
   command nonces.
7. A holding request is validated in this order: domain (reason 1), identifier
   (reason 2), replay of the identifier, validity window (reason 3), issuer
   authority epoch (reason 4) and then its account, dependency pair (reason 5),
   holding nonce, the field and role rules (reason 6), and the state rules
   (reasons 14 and 15).
8. Field and role rules: the reference commitment, the account, and the amount
   are nonzero; `ISSUE` and `REDEEM` carry no counterparty; a `REKEY` names a
   new wallet other than the account, neither wallet is the endpoint or the
   custodian of an active custody record, and the endpoint's `IDENTITY` binding
   judges holders. State rules: `ISSUE` and `REDEEM` refuse a restricted
   account (reason 14); an `ISSUE` stops at the `uint256` supply limit and a
   `REDEEM` at the ordinary capacity of the account (reason 15). A `REKEY`
   refuses an old wallet with a restriction flag, a live `FREEZE` or `RESTRICT`
   head, a frozen target, or custody backing, and a new wallet with a
   restriction flag, a live head, or a frozen target (reason 14). It moves the
   whole balance of the old wallet at execution, which must be at least the
   request amount (reason 15).
9. `ISSUE` consults `POLICY` and then `IDENTITY` about the credited account,
   `REKEY` consults `IDENTITY` about the two wallets and the balance it moves,
   and `REDEEM` consults no binding. The operation code passed to a dependency
   is `0x40 | HoldingKind`.
10. The holding receipt has seventeen fields. Its hash is keccak-256 of the
    domain, `HOLDING_RECEIPT_TAG`, and its first ten fields, the tenth being the
    state commitment: keccak-256 of the domain and the account and counterparty
    balances and the total supply before and after. The endpoint stores the
    hash under the operation identifier, returns it, and emits it as the last
    field of `HoldingOperationApplied`, the final event of the operation. The
    operation identifier hashes the domain, `HOLDING_OPERATION_TAG`, the
    endpoint, the chain identifier, and the request with its identifier zeroed,
    eighteen words, so it never equals a command identifier. The native token
    states the preimage of the holding receipt's `assessmentEvidence`, and the
    observation preimages of its command receipts, in `08-native-wiring.md`,
    item 8; a reversal is now observed at the receipt's source and destination.
11. Reason codes 14 (holding target encumbered) and 15 (holding amount
    unavailable) join class 1. Codes 1 to 49 of class 1 and x00 to x49 of every
    other class are reserved for the proposal; an implementation adds its own
    codes only in the rest of a class.
12. A wallet that a freeze or a restriction holds is not replaced alone. One
    account registered in both registers sends, in one transaction, the
    reversal that lifts the effect, the `REKEY`, and the command that imposes
    the effect again on the new wallet, which opens a new case.
13. The native token offers no holder burn.

## Why

A seizure keeps the seized tokens the declared prior holder's: the custodian
holds them, and a `RELEASE` gives them back. A holder who has lost the key to
the seized account still owns them, so the release may credit another account
of the same holder. The endpoint cannot tell whether two accounts belong to one
holder, so the `IDENTITY` binding judges it in the consultation it already
answers, and only a binding that declares the judgment can admit a release to
another account. A dependency written for an earlier kernel version does not
declare it, because the tag is computed from the version string. Recording the
declaration in the binding hash makes a change of it visible in the dependency
root, like every other change of a binding.

Issuance, redemption at maturity, and the replacement of a lost wallet are
privileged changes that a regulated security token needs. As typed operations
they cannot reach regulatory state, and a separate issuer register keeps a
command authority from minting and an issuer from seizing. A `REKEY` moves the
whole balance at execution, because tokens sent to the old wallet after the
request was prepared would otherwise stay behind. On this endpoint only the
custodian of an active custody record carries custody backing, so a `REKEY`
from such a wallet is refused by the role rule with reason 6 before the state
rule that names custody backing can apply.

## What this does not claim

The endpoint cannot check that two accounts belong to one holder. The model
assumes, and does not prove, that a dependency that declares the judgment
approves a consultation naming two accounts only when one holder holds both,
and that it keeps judging a replaced wallet as its holder's. A dependency that
forgets the old wallet blocks the release of a custody case opened against it,
and the custody remains. A holding receipt proves the on-chain holding change
and the committed instruction. It does not prove that an issuance or a
redemption is lawful, paid, or settled, or that two wallets belong to one
holder.
