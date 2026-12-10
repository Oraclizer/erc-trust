# External mutator inventory

## Native `TrustToken`

| Selector | Method | Class |
| --- | --- | --- |
| `0x095ea7b3` | `approve(address,uint256)` | ordinary ERC-20 |
| `0xa9059cbb` | `transfer(address,uint256)` | ordinary ERC-20 |
| `0x23b872dd` | `transferFrom(address,address,uint256)` | ordinary ERC-20 |
| `0x2f4e0773` | `executeRegulatoryAction(ActionRequest)` | canonical TRUST |
| `0xb797ff29` | `executeRegulatoryReversal(ReversalRequest)` | canonical TRUST reversal |
| `0x90eeda17` | `executeHoldingOperation(HoldingRequest)` | typed holding operation |
| `0x40a9c893` | `executeERC7943Action(ActionRequest)` | exact-use compatibility wrapper |
| `0x2e2109df` | `executeERC7943Reversal(ReversalRequest)` | exact-use compatibility reversal |
| `0xebe45cba` | `setFrozenTokens(address,uint256)` | self-call ticket target; raw calls fail |
| `0x9fc1d0e7` | `forcedTransfer(address,address,uint256)` | self-call ticket target; raw calls fail |
| `0xa4fc4aad` | `configureAuthority(...)` | governor governance |
| `0x3ce0226a` | `configureIssuerAuthority(...)` | governor governance |
| `0xf60d7b6f` | `rebindDependency(...)` | governor governance |

No public mint, burn, upgrade, delegatecall, selfdestruct, proxy-admin, or
arbitrary-call method exists.

## T-REX 5.0.1 reference

| Owner | Mutating entry points | Caller or purpose |
| --- | --- | --- |
| `ERC3643V5Adapter` | `executeRegulatoryAction`, `executeRegulatoryReversal`, `executeHoldingOperation` | Registered regulatory or issuer authority |
| `ERC3643V5Adapter` | `activateSeal`, `rebindProfileConfiguration`, authority registration | Profile governor |
| `ERC3643V5Adapter` | `resynchroniseFrozen` | Any caller, for the adapter's owned freeze state |
| `ERC3643V5Adapter` | `consumeMovement` | The bound tracker during the exact recorded movement |
| `TrexV5SuiteGovernor` | `deploy`, authority registration | Director |
| `TrexV5SuiteGovernor` | Wallet registration and removal, claim repair, identity rules and module management | Issuer gate |
| `TrexV5HoldingEngine` | Issuer registration, nonce consumption, and receipt recording | Adapter |
| TRUST modules | Compliance binding and tracking callbacks | Bound compliance |

The Full review also binds the five upstream implementations and proxies,
the governing roles, and the fixed empty identity factory. The profile
guide describes the deployment record. [T-REX 5.0.1 adapter profiles](../docs/ERC3643-V5.md)

## ERC-3643 profile (TRUST 1.2 anchor commit)

At the TRUST 1.2 anchor commit `af5a5c6ff96b6f41f6d5d232b9822840a8dc9da8`,
`ERC3643TrustAdapter` exposed only typed action/reversal mutation, and the
upstream fixture exposed direct and batch Agent methods so the tests could
prove that non-adapter callers fail. A real Full deployment must repeat the
inventory against its exact runtime code hash; ERC-3643 Agent mappings are not
generally enumerable, so `isAgent(adapter)` alone is insufficient. The two
`ERC3643TrustAdapter` rows of the external-call inventory below describe the
anchor commit.

## External-call inventory

| Owner | Call class | Target and bound | Failure behavior |
| --- | --- | --- | --- |
| `TrustPolicyBinding` | gas-bounded `staticcall` | exact dependency address, runtime code hash, configuration digest, schema, and epoch | revert, short/malformed data, wrong echo, wrong binding, or stale version becomes `OperationalFailure` |
| `TrustToken` | `address(this).call` | exact-use ticket binds caller, selector, calldata hash, policy binding, epochs, and command ID | raw/mismatched calls revert; ticket is deleted before effect and cannot persist |
| `ERC3643TrustAdapter` | `staticcall` | sealed Identity Registry `isVerified` and Compliance `canTransfer` endpoints | revert or non-canonical return fails closed |
| `ERC3643TrustAdapter` | stateful `call` | sealed token runtime and exact ERC-3643 mutator selector/calldata | token revert, false/malformed return, or failed postcondition reverts the entire adapter transition |

The T-REX v5 adapter uses a fixed link to `TrexV5Sealing`. Solidity calls that
library by `DELEGATECALL` with the adapter's storage references. The Full seal
pins the library identity along with the other deployment artifacts.
