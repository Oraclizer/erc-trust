// SPDX-License-Identifier: BSD-3-Clause
pragma solidity 0.8.36;

import {TrustTestBase} from "./TrustTestBase.t.sol";
import {TrustToken} from "../src/TrustToken.sol";
import {
    IERCTrustKernel,
    IERCTrustHolding,
    IERCTrustNativeRoute,
    ITrustBoundDependency,
    ITrustHolderJudgment,
    TrustKernelTypes
} from "../src/generated/IERCTrustKernel.sol";

/// @notice The native endpoint reproduces every identifier, calldata encoding, and receipt hash of the
///         generated conformance vectors when its runtime is placed at the fixture endpoint and chain.
contract TrustKernelVectorsTest is TrustTestBase {
    string internal json;
    address internal endpoint;
    uint256 internal chainId;
    TrustToken internal fixture;

    function setUp() public override {
        super.setUp();
        json = vm.readFile("vectors/conformance-v4.json");
        endpoint = vm.parseJsonAddress(json, ".fixture.endpoint");
        chainId = vm.parseJsonUint(json, ".fixture.chainId");
        vm.etch(endpoint, address(token).code);
        vm.chainId(chainId);
        fixture = TrustToken(endpoint);
    }

    function testConcurrentFreezeTraceReproduces() external {
        address subject = address(buyer);
        _assert(token.transfer(subject, vm.parseJsonUint(json, ".overlayCases[0].startBalance")), "seed subject");
        TrustKernelTypes.ActionRequest memory first =
            _request(TrustKernelTypes.ActionKind.FREEZE, 401, vm.parseJsonUint(json, ".overlayCases[0].firstTarget"));
        first.subject = subject;
        first.source = subject;
        first.actionId = token.deriveActionId(first);
        token.executeERC7943Action(first);
        TrustKernelTypes.ActionRequest memory second =
            _request(TrustKernelTypes.ActionKind.FREEZE, 402, vm.parseJsonUint(json, ".overlayCases[0].secondTarget"));
        second.subject = subject;
        second.source = subject;
        second.actionId = token.deriveActionId(second);
        token.executeERC7943Action(second);
        TrustKernelTypes.ActionRequest memory seize =
            _request(TrustKernelTypes.ActionKind.SEIZE, 403, vm.parseJsonUint(json, ".overlayCases[0].seized"));
        seize.subject = subject;
        seize.source = subject;
        seize.actionId = token.deriveActionId(seize);
        token.executeRegulatoryAction(seize);
        _assertEq(
            token.getFrozenTokens(subject), vm.parseJsonUint(json, ".overlayCases[0].aggregateBeforeRelease"), "total"
        );
        token.executeERC7943Reversal(_reversal(first.actionId, TrustKernelTypes.ReversalKind.UNFREEZE, 404));
        _assertEq(
            token.balanceOf(subject),
            vm.parseJsonUint(json, ".overlayCases[0].nativeRemainingBalance"),
            "seized balance"
        );
        _assertEq(
            token.getFrozenTokens(subject),
            vm.parseJsonUint(json, ".overlayCases[0].aggregateAfterFirstUnfreeze"),
            "only the first case closed"
        );
        token.executeRegulatoryReversal(_reversal(seize.actionId, TrustKernelTypes.ReversalKind.RELEASE, 405));
        _assertEq(token.balanceOf(subject), vm.parseJsonUint(json, ".overlayCases[0].startBalance"), "custody returned");
        _assertEq(
            token.getFrozenTokens(subject),
            vm.parseJsonUint(json, ".overlayCases[0].aggregateAfterFirstUnfreeze"),
            "custody release preserves the second case"
        );
    }

    function testConstantsMatchTheCompiledKernel() external view {
        _assertEq(vm.parseJsonBytes32(json, ".constants.domain"), TrustKernelTypes.DOMAIN, "domain");
        _assertEq(
            vm.parseJsonBytes32(json, ".constants.dependencyRootTag"), TrustKernelTypes.DEPENDENCY_ROOT_TAG, "tag"
        );
        _assertEq(
            vm.parseJsonBytes32(json, ".constants.tags.HOLDER_JUDGMENT"),
            TrustKernelTypes.HOLDER_JUDGMENT_TAG,
            "holder judgment tag"
        );
        _assertEq(
            vm.parseJsonBytes32(json, ".constants.tags.HOLDING_OPERATION"),
            TrustKernelTypes.HOLDING_OPERATION_TAG,
            "holding operation tag"
        );
        _assertEq(
            vm.parseJsonBytes32(json, ".constants.tags.HOLDING_NONCE"),
            TrustKernelTypes.HOLDING_NONCE_TAG,
            "holding nonce tag"
        );
        _assertEq(
            vm.parseJsonBytes32(json, ".constants.tags.HOLDING_RECEIPT"),
            TrustKernelTypes.HOLDING_RECEIPT_TAG,
            "holding receipt tag"
        );
        _assert(_interfaceId(".constants.kernelInterfaceId") == type(IERCTrustKernel).interfaceId, "kernel id");
        _assert(
            _interfaceId(".constants.profileInterfaceIds.IERCTrustNativeRoute")
                == type(IERCTrustNativeRoute).interfaceId,
            "route id"
        );
        _assert(
            _interfaceId(".constants.profileInterfaceIds.ITrustBoundDependency")
                == type(ITrustBoundDependency).interfaceId,
            "dependency id"
        );
        _assert(
            _interfaceId(".constants.profileInterfaceIds.ITrustHolderJudgment")
                == type(ITrustHolderJudgment).interfaceId,
            "holder judgment id"
        );
        _assert(
            _interfaceId(".constants.profileInterfaceIds.IERCTrustHolding") == type(IERCTrustHolding).interfaceId,
            "holding id"
        );
        _assertEq(vm.parseJsonUint(json, ".constants.actionCalldataLength"), 644, "action calldata length");
        _assertEq(vm.parseJsonUint(json, ".constants.reversalCalldataLength"), 420, "reversal calldata length");
        _assertEq(vm.parseJsonUint(json, ".constants.holdingCalldataLength"), 452, "holding calldata length");
        _assertEq(
            vm.parseJsonBytes32(json, ".fixture.nonceKeyExample.nonceKey"),
            keccak256(
                abi.encode(
                    TrustKernelTypes.DOMAIN,
                    vm.parseJsonBytes32(json, ".fixture.nonceKeyExample.authorityRef"),
                    uint64(vm.parseJsonUint(json, ".fixture.nonceKeyExample.authorityEpoch")),
                    vm.parseJsonUint(json, ".fixture.nonceKeyExample.nonce")
                )
            ),
            "nonce key"
        );
        _assertEq(
            vm.parseJsonBytes32(json, ".fixture.holdingNonceKeyExample.holdingNonceKey"),
            keccak256(
                abi.encode(
                    TrustKernelTypes.DOMAIN,
                    TrustKernelTypes.HOLDING_NONCE_TAG,
                    vm.parseJsonBytes32(json, ".fixture.holdingNonceKeyExample.authorityRef"),
                    uint64(vm.parseJsonUint(json, ".fixture.holdingNonceKeyExample.authorityEpoch")),
                    vm.parseJsonUint(json, ".fixture.holdingNonceKeyExample.nonce")
                )
            ),
            "holding nonce key"
        );
    }

    function testFixtureBindingsAndDependencyRoot() external view {
        string[4] memory kinds = ["policy", "identity", "settlement", "entitlement"];
        bytes32[4] memory bindings;
        for (uint8 kind = 0; kind < 4; ++kind) {
            string memory base = string.concat(".fixture.dependencies.", kinds[kind]);
            bool judgesHolders = vm.parseJsonBool(json, string.concat(base, ".judgesHolders"));
            // Only an IDENTITY binding can record that its dependency judges holders.
            _assert(!judgesHolders || kind == uint8(TrustKernelTypes.BindingKind.IDENTITY), "judgment kind");
            bytes32 expected = keccak256(
                abi.encode(
                    TrustKernelTypes.DOMAIN,
                    kind,
                    vm.parseJsonAddress(json, string.concat(base, ".dependency")),
                    vm.parseJsonBytes32(json, string.concat(base, ".runtimeCodeId")),
                    vm.parseJsonBytes32(json, string.concat(base, ".configurationDigest")),
                    vm.parseJsonBytes32(json, string.concat(base, ".schema")),
                    judgesHolders,
                    uint64(vm.parseJsonUint(json, string.concat(base, ".epoch")))
                )
            );
            bindings[kind] = vm.parseJsonBytes32(json, string.concat(".fixture.bindingHashes.", kinds[kind]));
            _assertEq(bindings[kind], expected, "binding hash");
        }
        _assertEq(
            vm.parseJsonBytes32(json, ".fixture.dependencyRoot"),
            _recomputeDependencyRoot(bindings[0], bindings[1], bindings[2], bindings[3]),
            "dependency root"
        );
    }

    function testActionVectorsReproduce() external view {
        for (uint256 i = 0; i < 7; ++i) {
            string memory base = string.concat(".actions[", vm.toString(i), "]");
            TrustKernelTypes.ActionRequest memory request = _actionAt(string.concat(base, ".request"));
            _assertEq(
                fixture.deriveActionId(request), vm.parseJsonBytes32(json, string.concat(base, ".actionId")), "actionId"
            );
            _assertEq(
                keccak256(abi.encode(TrustKernelTypes.DOMAIN, endpoint, chainId, request)),
                vm.parseJsonBytes32(json, string.concat(base, ".commandHash")),
                "commandHash"
            );
            bytes memory calldataBytes = vm.parseJsonBytes(json, string.concat(base, ".calldata"));
            _assertEq(
                keccak256(abi.encodeCall(IERCTrustKernel.executeRegulatoryAction, (request))),
                keccak256(calldataBytes),
                "calldata"
            );
            _assertEq(calldataBytes.length, 644, "calldata length");
            _assertEq(
                _recomputeReceiptHash(_receiptAt(string.concat(base, ".receiptInput"))),
                vm.parseJsonBytes32(json, string.concat(base, ".receiptHash")),
                "receiptHash"
            );
        }
    }

    function testReversalVectorsReproduce() external view {
        uint256 withDestination;
        for (uint256 i = 0; i < 4; ++i) {
            string memory base = string.concat(".reversals[", vm.toString(i), "]");
            TrustKernelTypes.ReversalRequest memory request = _reversalAt(string.concat(base, ".request"));
            _assertEq(
                fixture.deriveReversalId(request),
                vm.parseJsonBytes32(json, string.concat(base, ".reversalId")),
                "reversalId"
            );
            _assertEq(
                keccak256(abi.encode(TrustKernelTypes.DOMAIN, endpoint, chainId, request)),
                vm.parseJsonBytes32(json, string.concat(base, ".reversalHash")),
                "reversalHash"
            );
            bytes memory calldataBytes = vm.parseJsonBytes(json, string.concat(base, ".calldata"));
            _assertEq(
                keccak256(abi.encodeCall(IERCTrustKernel.executeRegulatoryReversal, (request))),
                keccak256(calldataBytes),
                "reversal calldata"
            );
            _assertEq(calldataBytes.length, 420, "reversal calldata length");
            TrustKernelTypes.Receipt memory receiptInput = _receiptAt(string.concat(base, ".receiptInput"));
            _assertEq(
                _recomputeReceiptHash(receiptInput),
                vm.parseJsonBytes32(json, string.concat(base, ".receiptHash")),
                "reversal receiptHash"
            );
            if (request.destination != address(0)) {
                // A RELEASE to another account of the holder: the receipt keeps the declared prior holder as
                // its subject and names the request's destination as its destination.
                withDestination += 1;
                _assert(request.reversal == TrustKernelTypes.ReversalKind.RELEASE, "only RELEASE has a destination");
                _assertEq(receiptInput.destination, request.destination, "receipt destination");
                _assert(receiptInput.subject != request.destination, "subject stays the prior holder");
            }
        }
        _assertEq(withDestination, 1, "one release-destination vector");
    }

    function testHoldingVectorsReproduce() external view {
        for (uint256 i = 0; i < 3; ++i) {
            string memory base = string.concat(".holdings[", vm.toString(i), "]");
            TrustKernelTypes.HoldingRequest memory request = _holdingAt(string.concat(base, ".request"));
            _assertEq(
                fixture.deriveHoldingOperationId(request),
                vm.parseJsonBytes32(json, string.concat(base, ".operationId")),
                "operationId"
            );
            _assertEq(
                keccak256(
                    abi.encode(
                        TrustKernelTypes.DOMAIN, TrustKernelTypes.HOLDING_OPERATION_TAG, endpoint, chainId, request
                    )
                ),
                vm.parseJsonBytes32(json, string.concat(base, ".holdingHash")),
                "holdingHash"
            );
            bytes memory calldataBytes = vm.parseJsonBytes(json, string.concat(base, ".calldata"));
            _assertEq(
                keccak256(abi.encodeCall(IERCTrustHolding.executeHoldingOperation, (request))),
                keccak256(calldataBytes),
                "holding calldata"
            );
            _assertEq(calldataBytes.length, 452, "holding calldata length");
            TrustKernelTypes.HoldingReceipt memory receiptFields = _holdingReceiptAt(string.concat(base, ".receipt"));
            (bytes32 stateCommitment, bytes32 receiptHash) = _recomputeHoldingReceipt(receiptFields);
            _assertEq(stateCommitment, receiptFields.stateCommitment, "state commitment in the receipt");
            _assertEq(
                stateCommitment, vm.parseJsonBytes32(json, string.concat(base, ".stateCommitment")), "stateCommitment"
            );
            _assertEq(receiptHash, receiptFields.receiptHash, "receipt hash in the receipt");
            _assertEq(receiptHash, vm.parseJsonBytes32(json, string.concat(base, ".receiptHash")), "holding receipt");
            if (request.operation == TrustKernelTypes.HoldingKind.REKEY) {
                // The whole balance moves, here more than the request's least amount.
                _assert(receiptFields.amount > request.amount, "REKEY moves more than its least amount");
                _assertEq(receiptFields.amount, receiptFields.accountBalanceBefore, "REKEY moves the whole balance");
                _assertEq(receiptFields.totalSupplyBefore, receiptFields.totalSupplyAfter, "REKEY keeps the supply");
            }
        }
    }

    function testHoldingIdentifierIsSeparatedFromCommandIdentifiers() external view {
        string memory base = ".holdingIdentifierSeparation";
        TrustKernelTypes.HoldingRequest memory holding = _holdingAt(string.concat(base, ".holdingRequest"));
        TrustKernelTypes.ReversalRequest memory reversal = _reversalAt(string.concat(base, ".reversalRequest"));
        bytes32 operationId = fixture.deriveHoldingOperationId(holding);
        bytes32 reversalId = fixture.deriveReversalId(reversal);
        _assertEq(operationId, vm.parseJsonBytes32(json, string.concat(base, ".operationId")), "operationId");
        _assertEq(reversalId, vm.parseJsonBytes32(json, string.concat(base, ".reversalId")), "reversalId");
        _assert(operationId != reversalId, "identifiers differ");
        // The requests share their first three words.
        _assertEq(holding.domain, reversal.domain, "same domain");
        _assertEq(uint256(uint8(holding.operation)), uint256(reversal.actionId), "same third word");
        // Without the tag, the holding preimage would be the command preimage over the holding words.
        _assertEq(
            keccak256(abi.encode(TrustKernelTypes.DOMAIN, endpoint, chainId, holding)),
            vm.parseJsonBytes32(json, string.concat(base, ".untaggedOperationDerivation")),
            "untagged derivation"
        );
        _assert(operationId != vm.parseJsonBytes32(json, string.concat(base, ".untaggedOperationDerivation")), "tag");
        _assert(uint256(TrustKernelTypes.HOLDING_OPERATION_TAG) >= 2 ** 160, "the tag is not an address");
    }

    function testFieldBindingNegativeVectors() external view {
        string memory negative = _negativeWith(".mutatedDerivedActionIds");
        _assert(
            keccak256(bytes(vm.parseJsonString(json, string.concat(negative, ".base"))))
                == keccak256(bytes(vm.parseJsonString(json, ".actions[0].id"))),
            "mutations are relative to the first action vector"
        );
        bytes32 baseId = vm.parseJsonBytes32(json, ".actions[0].actionId");
        uint256 count;
        for (uint256 k = 0; k < 32; ++k) {
            string memory entry = string.concat(negative, ".mutatedDerivedActionIds[", vm.toString(k), "]");
            if (!vm.keyExistsJson(json, entry)) break;
            // A fresh copy per entry: memory structs are reference types, so mutating a shared base would accumulate.
            TrustKernelTypes.ActionRequest memory mutated = _mutate(_actionAt(".actions[0].request"), entry);
            _assertEq(
                fixture.deriveActionId(mutated),
                vm.parseJsonBytes32(json, string.concat(entry, ".derivedActionId")),
                "mutated identifier"
            );
            _assert(fixture.deriveActionId(mutated) != baseId, "every bound field changes the identifier");
            count += 1;
        }
        _assertEq(count, 19, "one mutation per bound field");
    }

    function testReversalAndHoldingFieldBindingNegativeVectors() external view {
        string memory negative = _negativeWith(".mutatedDerivedReversalIds");
        string memory reversalBase =
            _vectorPath(".reversals", vm.parseJsonString(json, string.concat(negative, ".reversalBase")));
        bytes32 reversalBaseId = vm.parseJsonBytes32(json, string.concat(reversalBase, ".reversalId"));
        uint256 count;
        for (uint256 k = 0; k < 32; ++k) {
            string memory entry = string.concat(negative, ".mutatedDerivedReversalIds[", vm.toString(k), "]");
            if (!vm.keyExistsJson(json, entry)) break;
            TrustKernelTypes.ReversalRequest memory mutated =
                _mutateReversal(_reversalAt(string.concat(reversalBase, ".request")), entry);
            bytes32 derived = fixture.deriveReversalId(mutated);
            _assertEq(derived, vm.parseJsonBytes32(json, string.concat(entry, ".derivedReversalId")), "reversal id");
            _assert(derived != reversalBaseId, "every bound reversal field changes the identifier");
            count += 1;
        }
        _assertEq(count, 12, "one mutation per bound reversal field");

        string memory holdingBase =
            _vectorPath(".holdings", vm.parseJsonString(json, string.concat(negative, ".holdingBase")));
        bytes32 holdingBaseId = vm.parseJsonBytes32(json, string.concat(holdingBase, ".operationId"));
        count = 0;
        for (uint256 k = 0; k < 32; ++k) {
            string memory entry = string.concat(negative, ".mutatedDerivedOperationIds[", vm.toString(k), "]");
            if (!vm.keyExistsJson(json, entry)) break;
            TrustKernelTypes.HoldingRequest memory mutated =
                _mutateHolding(_holdingAt(string.concat(holdingBase, ".request")), entry);
            bytes32 derived = fixture.deriveHoldingOperationId(mutated);
            _assertEq(derived, vm.parseJsonBytes32(json, string.concat(entry, ".derivedOperationId")), "operation id");
            _assert(derived != holdingBaseId, "every bound holding field changes the identifier");
            count += 1;
        }
        _assertEq(count, 13, "one mutation per bound holding field");
    }

    function _interfaceId(string memory key) internal view returns (bytes4) {
        bytes memory identifier = vm.parseJsonBytes(json, key);
        _assertEq(identifier.length, 4, "interface identifier width");
        // The width was asserted above, so the conversion cannot truncate.
        // forge-lint: disable-next-line(unsafe-typecast)
        return bytes4(identifier);
    }

    function _negativeWith(string memory key) internal view returns (string memory) {
        for (uint256 i = 0; i < 32; ++i) {
            string memory base = string.concat(".negative[", vm.toString(i), "]");
            if (!vm.keyExistsJson(json, base)) break;
            if (vm.keyExistsJson(json, string.concat(base, key))) return base;
        }
        revert("negative vector not present");
    }

    function _vectorPath(string memory list, string memory id) internal view returns (string memory) {
        for (uint256 i = 0; i < 16; ++i) {
            string memory base = string.concat(list, "[", vm.toString(i), "]");
            if (!vm.keyExistsJson(json, base)) break;
            if (keccak256(bytes(vm.parseJsonString(json, string.concat(base, ".id")))) == keccak256(bytes(id))) {
                return base;
            }
        }
        revert("vector not present");
    }

    function _mutate(TrustKernelTypes.ActionRequest memory base, string memory entry)
        internal
        view
        returns (TrustKernelTypes.ActionRequest memory mutated)
    {
        mutated = base;
        bytes32 field = keccak256(bytes(vm.parseJsonString(json, string.concat(entry, ".field"))));
        string memory key = string.concat(entry, ".mutatedValue");
        if (field == keccak256("domain")) {
            mutated.domain = vm.parseJsonBytes32(json, key);
        } else if (field == keccak256("action")) {
            mutated.action = TrustKernelTypes.ActionKind(uint8(vm.parseJsonUint(json, key)));
        } else if (field == keccak256("subject")) {
            mutated.subject = vm.parseJsonAddress(json, key);
        } else if (field == keccak256("source")) {
            mutated.source = vm.parseJsonAddress(json, key);
        } else if (field == keccak256("destination")) {
            mutated.destination = vm.parseJsonAddress(json, key);
        } else if (field == keccak256("custodian")) {
            mutated.custodian = vm.parseJsonAddress(json, key);
        } else if (field == keccak256("amount")) {
            mutated.amount = vm.parseJsonUint(json, key);
        } else if (field == keccak256("caseId")) {
            mutated.caseId = vm.parseJsonBytes32(json, key);
        } else if (field == keccak256("dependencyRoot")) {
            mutated.dependencyRoot = vm.parseJsonBytes32(json, key);
        } else if (field == keccak256("dependencyEpoch")) {
            mutated.dependencyEpoch = uint64(vm.parseJsonUint(json, key));
        } else if (field == keccak256("provenanceCommitment")) {
            mutated.provenanceCommitment = vm.parseJsonBytes32(json, key);
        } else if (field == keccak256("settlementCommitment")) {
            mutated.settlementCommitment = vm.parseJsonBytes32(json, key);
        } else if (field == keccak256("proceedsCommitment")) {
            mutated.proceedsCommitment = vm.parseJsonBytes32(json, key);
        } else if (field == keccak256("entitlementCommitment")) {
            mutated.entitlementCommitment = vm.parseJsonBytes32(json, key);
        } else if (field == keccak256("authorityRef")) {
            mutated.authorityRef = vm.parseJsonBytes32(json, key);
        } else if (field == keccak256("authorityEpoch")) {
            mutated.authorityEpoch = uint64(vm.parseJsonUint(json, key));
        } else if (field == keccak256("nonce")) {
            mutated.nonce = vm.parseJsonUint(json, key);
        } else if (field == keccak256("validAfter")) {
            mutated.validAfter = uint48(vm.parseJsonUint(json, key));
        } else if (field == keccak256("validBefore")) {
            mutated.validBefore = uint48(vm.parseJsonUint(json, key));
        } else {
            revert("unknown mutated field");
        }
        mutated.actionId = bytes32(0);
    }

    function _mutateReversal(TrustKernelTypes.ReversalRequest memory base, string memory entry)
        internal
        view
        returns (TrustKernelTypes.ReversalRequest memory mutated)
    {
        mutated = base;
        bytes32 field = keccak256(bytes(vm.parseJsonString(json, string.concat(entry, ".field"))));
        string memory key = string.concat(entry, ".mutatedValue");
        if (field == keccak256("domain")) {
            mutated.domain = vm.parseJsonBytes32(json, key);
        } else if (field == keccak256("actionId")) {
            mutated.actionId = vm.parseJsonBytes32(json, key);
        } else if (field == keccak256("reversal")) {
            mutated.reversal = TrustKernelTypes.ReversalKind(uint8(vm.parseJsonUint(json, key)));
        } else if (field == keccak256("destination")) {
            mutated.destination = vm.parseJsonAddress(json, key);
        } else if (field == keccak256("dependencyRoot")) {
            mutated.dependencyRoot = vm.parseJsonBytes32(json, key);
        } else if (field == keccak256("dependencyEpoch")) {
            mutated.dependencyEpoch = uint64(vm.parseJsonUint(json, key));
        } else if (field == keccak256("provenanceCommitment")) {
            mutated.provenanceCommitment = vm.parseJsonBytes32(json, key);
        } else if (field == keccak256("authorityRef")) {
            mutated.authorityRef = vm.parseJsonBytes32(json, key);
        } else if (field == keccak256("authorityEpoch")) {
            mutated.authorityEpoch = uint64(vm.parseJsonUint(json, key));
        } else if (field == keccak256("nonce")) {
            mutated.nonce = vm.parseJsonUint(json, key);
        } else if (field == keccak256("validAfter")) {
            mutated.validAfter = uint48(vm.parseJsonUint(json, key));
        } else if (field == keccak256("validBefore")) {
            mutated.validBefore = uint48(vm.parseJsonUint(json, key));
        } else {
            revert("unknown mutated reversal field");
        }
        mutated.reversalId = bytes32(0);
    }

    function _mutateHolding(TrustKernelTypes.HoldingRequest memory base, string memory entry)
        internal
        view
        returns (TrustKernelTypes.HoldingRequest memory mutated)
    {
        mutated = base;
        bytes32 field = keccak256(bytes(vm.parseJsonString(json, string.concat(entry, ".field"))));
        string memory key = string.concat(entry, ".mutatedValue");
        if (field == keccak256("domain")) {
            mutated.domain = vm.parseJsonBytes32(json, key);
        } else if (field == keccak256("operation")) {
            mutated.operation = TrustKernelTypes.HoldingKind(uint8(vm.parseJsonUint(json, key)));
        } else if (field == keccak256("account")) {
            mutated.account = vm.parseJsonAddress(json, key);
        } else if (field == keccak256("counterparty")) {
            mutated.counterparty = vm.parseJsonAddress(json, key);
        } else if (field == keccak256("amount")) {
            mutated.amount = vm.parseJsonUint(json, key);
        } else if (field == keccak256("dependencyRoot")) {
            mutated.dependencyRoot = vm.parseJsonBytes32(json, key);
        } else if (field == keccak256("dependencyEpoch")) {
            mutated.dependencyEpoch = uint64(vm.parseJsonUint(json, key));
        } else if (field == keccak256("referenceCommitment")) {
            mutated.referenceCommitment = vm.parseJsonBytes32(json, key);
        } else if (field == keccak256("authorityRef")) {
            mutated.authorityRef = vm.parseJsonBytes32(json, key);
        } else if (field == keccak256("authorityEpoch")) {
            mutated.authorityEpoch = uint64(vm.parseJsonUint(json, key));
        } else if (field == keccak256("nonce")) {
            mutated.nonce = vm.parseJsonUint(json, key);
        } else if (field == keccak256("validAfter")) {
            mutated.validAfter = uint48(vm.parseJsonUint(json, key));
        } else if (field == keccak256("validBefore")) {
            mutated.validBefore = uint48(vm.parseJsonUint(json, key));
        } else {
            revert("unknown mutated holding field");
        }
        mutated.operationId = bytes32(0);
    }

    function _actionAt(string memory base) internal view returns (TrustKernelTypes.ActionRequest memory request) {
        request.domain = _b32(base, ".domain");
        request.actionId = _b32(base, ".actionId");
        request.action = TrustKernelTypes.ActionKind(uint8(_u(base, ".action")));
        request.subject = _a(base, ".subject");
        request.source = _a(base, ".source");
        request.destination = _a(base, ".destination");
        request.custodian = _a(base, ".custodian");
        request.amount = _u(base, ".amount");
        request.caseId = _b32(base, ".caseId");
        request.dependencyRoot = _b32(base, ".dependencyRoot");
        request.dependencyEpoch = uint64(_u(base, ".dependencyEpoch"));
        request.provenanceCommitment = _b32(base, ".provenanceCommitment");
        request.settlementCommitment = _b32(base, ".settlementCommitment");
        request.proceedsCommitment = _b32(base, ".proceedsCommitment");
        request.entitlementCommitment = _b32(base, ".entitlementCommitment");
        request.authorityRef = _b32(base, ".authorityRef");
        request.authorityEpoch = uint64(_u(base, ".authorityEpoch"));
        request.nonce = _u(base, ".nonce");
        request.validAfter = uint48(_u(base, ".validAfter"));
        request.validBefore = uint48(_u(base, ".validBefore"));
    }

    function _reversalAt(string memory base) internal view returns (TrustKernelTypes.ReversalRequest memory request) {
        request.domain = _b32(base, ".domain");
        request.reversalId = _b32(base, ".reversalId");
        request.actionId = _b32(base, ".actionId");
        request.reversal = TrustKernelTypes.ReversalKind(uint8(_u(base, ".reversal")));
        request.destination = _a(base, ".destination");
        request.dependencyRoot = _b32(base, ".dependencyRoot");
        request.dependencyEpoch = uint64(_u(base, ".dependencyEpoch"));
        request.provenanceCommitment = _b32(base, ".provenanceCommitment");
        request.authorityRef = _b32(base, ".authorityRef");
        request.authorityEpoch = uint64(_u(base, ".authorityEpoch"));
        request.nonce = _u(base, ".nonce");
        request.validAfter = uint48(_u(base, ".validAfter"));
        request.validBefore = uint48(_u(base, ".validBefore"));
    }

    function _holdingAt(string memory base) internal view returns (TrustKernelTypes.HoldingRequest memory request) {
        request.domain = _b32(base, ".domain");
        request.operationId = _b32(base, ".operationId");
        request.operation = TrustKernelTypes.HoldingKind(uint8(_u(base, ".operation")));
        request.account = _a(base, ".account");
        request.counterparty = _a(base, ".counterparty");
        request.amount = _u(base, ".amount");
        request.dependencyRoot = _b32(base, ".dependencyRoot");
        request.dependencyEpoch = uint64(_u(base, ".dependencyEpoch"));
        request.referenceCommitment = _b32(base, ".referenceCommitment");
        request.authorityRef = _b32(base, ".authorityRef");
        request.authorityEpoch = uint64(_u(base, ".authorityEpoch"));
        request.nonce = _u(base, ".nonce");
        request.validAfter = uint48(_u(base, ".validAfter"));
        request.validBefore = uint48(_u(base, ".validBefore"));
    }

    function _receiptAt(string memory base) internal view returns (TrustKernelTypes.Receipt memory r) {
        r.receiptKind = TrustKernelTypes.ReceiptKind(uint8(_u(base, ".receiptKind")));
        r.commandId = _b32(base, ".commandId");
        r.commandKind = uint8(_u(base, ".commandKind"));
        r.parentCommandId = _b32(base, ".parentCommandId");
        r.subject = _a(base, ".subject");
        r.source = _a(base, ".source");
        r.destination = _a(base, ".destination");
        r.amount = _u(base, ".amount");
        r.caseId = _b32(base, ".caseId");
        r.authorityRef = _b32(base, ".authorityRef");
        r.dependencyRoot = _b32(base, ".dependencyRoot");
        r.provenanceCommitment = _b32(base, ".provenanceCommitment");
        r.assessmentEvidence = _b32(base, ".assessmentEvidence");
        r.preState = _b32(base, ".preState");
        r.postState = _b32(base, ".postState");
        r.externalCommitment = _b32(base, ".externalCommitment");
    }

    function _holdingReceiptAt(string memory base) internal view returns (TrustKernelTypes.HoldingReceipt memory r) {
        r.operationId = _b32(base, ".operationId");
        r.operation = TrustKernelTypes.HoldingKind(uint8(_u(base, ".operation")));
        r.account = _a(base, ".account");
        r.counterparty = _a(base, ".counterparty");
        r.amount = _u(base, ".amount");
        r.referenceCommitment = _b32(base, ".referenceCommitment");
        r.authorityRef = _b32(base, ".authorityRef");
        r.dependencyRoot = _b32(base, ".dependencyRoot");
        r.assessmentEvidence = _b32(base, ".assessmentEvidence");
        r.stateCommitment = _b32(base, ".stateCommitment");
        r.accountBalanceBefore = _u(base, ".accountBalanceBefore");
        r.accountBalanceAfter = _u(base, ".accountBalanceAfter");
        r.counterpartyBalanceBefore = _u(base, ".counterpartyBalanceBefore");
        r.counterpartyBalanceAfter = _u(base, ".counterpartyBalanceAfter");
        r.totalSupplyBefore = _u(base, ".totalSupplyBefore");
        r.totalSupplyAfter = _u(base, ".totalSupplyAfter");
        r.receiptHash = _b32(base, ".receiptHash");
    }

    function _b32(string memory base, string memory key) internal view returns (bytes32) {
        return vm.parseJsonBytes32(json, string.concat(base, key));
    }

    function _u(string memory base, string memory key) internal view returns (uint256) {
        return vm.parseJsonUint(json, string.concat(base, key));
    }

    function _a(string memory base, string memory key) internal view returns (address) {
        return vm.parseJsonAddress(json, string.concat(base, key));
    }
}
