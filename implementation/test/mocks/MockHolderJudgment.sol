// SPDX-License-Identifier: BSD-3-Clause
pragma solidity 0.8.36;

import {ITrustBoundDependency, ITrustHolderJudgment, TrustKernelTypes} from "../../src/generated/IERCTrustKernel.sol";

/// @notice An IDENTITY dependency that judges holders. Each account maps to a holder; an account of holder
///         zero belongs to no known holder and may not hold the tokens. For RELEASE (0x81) and REKEY (0x42)
///         it answers APPLICABLE only when destination is subject or both belong to the same known holder;
///         every other operation is APPLICABLE unless the test marks it rejected.
/// @dev The declaration that `judgesHolders()` returns can be switched, so a test can bind the same code with
///      a missing, wrong, reverting, short, or long answer. A test that forgets a replaced wallet clears its
///      holder, which breaks the completeness that the declaration promises.
contract MockHolderJudgment is ITrustBoundDependency, ITrustHolderJudgment {
    enum Declaration {
        TAG,
        OTHER_VALUE,
        REVERTS,
        SHORT_RETURN,
        LONG_RETURN
    }

    uint8 internal constant RELEASE_OPERATION = 0x81;
    uint8 internal constant REKEY_OPERATION = 0x42;

    Declaration public declaration;
    bytes32 public config;
    mapping(address => uint256) public holderOf;
    mapping(uint8 => bool) public rejects;

    constructor(bytes32 config_) {
        config = config_;
    }

    function setDeclaration(Declaration declaration_) external {
        declaration = declaration_;
    }

    function setHolder(address account, uint256 holder) external {
        holderOf[account] = holder;
    }

    function setRejects(uint8 operation, bool rejected) external {
        rejects[operation] = rejected;
    }

    function configurationDigest() external view returns (bytes32) {
        return config;
    }

    function judgesHolders() external view returns (bytes32 tag) {
        Declaration current = declaration;
        if (current == Declaration.REVERTS) revert("no holder judgment");
        if (current == Declaration.SHORT_RETURN) {
            assembly ("memory-safe") {
                mstore(0, 0)
                return(0, 16)
            }
        }
        if (current == Declaration.LONG_RETURN) {
            bytes32 declared = TrustKernelTypes.HOLDER_JUDGMENT_TAG;
            assembly ("memory-safe") {
                mstore(0, declared)
                mstore(32, 0)
                return(0, 64)
            }
        }
        // A tag of another version is a different value: a dependency written for another version does not
        // declare the judgment of this one.
        return
            current == Declaration.TAG ? TrustKernelTypes.HOLDER_JUDGMENT_TAG : keccak256("ERC-TRUST/v2/judges-holders");
    }

    function assess(
        bytes32 commandHash,
        uint8 operation,
        address subject,
        address destination,
        uint256,
        bytes32 bindingHash,
        uint64
    ) external view returns (uint8 outcome, bytes32 commandEcho, bytes32 bindingEcho, bytes32 evidenceHash) {
        bool rejected = rejects[operation];
        if ((operation == RELEASE_OPERATION || operation == REKEY_OPERATION) && subject != destination) {
            uint256 holder = holderOf[subject];
            rejected = rejected || holder == 0 || holderOf[destination] != holder;
        }
        return (rejected ? 1 : 0, commandHash, bindingHash, keccak256(abi.encode(config, commandHash)));
    }
}

/// @notice A contract account registered in both registers that submits several calls in one transaction,
///         as the procedure for a wallet that a regulatory effect holds requires. Any failing call reverts the
///         whole batch with its revert data.
contract MockAuthorityBatcher {
    function run(address target, bytes[] calldata calls) external {
        for (uint256 i = 0; i < calls.length; ++i) {
            (bool ok, bytes memory result) = target.call(calls[i]);
            if (!ok) {
                assembly ("memory-safe") {
                    revert(add(result, 0x20), mload(result))
                }
            }
        }
    }
}
