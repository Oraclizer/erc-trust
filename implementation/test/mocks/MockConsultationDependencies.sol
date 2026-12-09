// SPDX-License-Identifier: BSD-3-Clause
pragma solidity 0.8.36;

import {ITrustBoundDependency, ITrustHolderJudgment, TrustKernelTypes} from "../../src/generated/IERCTrustKernel.sol";

/// @notice A healthy dependency that needs every unit of the gas the endpoint documents as forwarded.
/// @dev Each function reads `gasleft()` as its first statement and compares it with the value the same
///      statement reads when the call receives exactly `TrustDependencyBinding.STATICCALL_GAS`. An instance
///      deployed with zero thresholds is the gauge that measures those values: each function returns what
///      it read instead of checking it. The gas spent before that first statement does not depend on the
///      immutable values, so the thresholds measured on the gauge hold for every instance, including one
///      reached through an EIP-7702 delegation. An instance with thresholds therefore succeeds when it
///      receives the documented gas and fails when it receives even one unit less.
contract MockFullGasDependency is ITrustBoundDependency {
    bytes32 public immutable config;
    uint256 public immutable configurationEntryGas;
    uint256 public immutable assessmentEntryGas;

    constructor(bytes32 config_, uint256 configurationEntryGas_, uint256 assessmentEntryGas_) {
        config = config_;
        configurationEntryGas = configurationEntryGas_;
        assessmentEntryGas = assessmentEntryGas_;
    }

    function configurationDigest() external view returns (bytes32) {
        uint256 entry = gasleft();
        if (configurationEntryGas == 0) return bytes32(entry);
        if (entry < configurationEntryGas) revert("configuration read needs the forwarded gas");
        return config;
    }

    function assess(bytes32 commandHash, uint8, address, address, uint256, bytes32 bindingHash, uint64)
        external
        view
        returns (uint8 outcome, bytes32 commandEcho, bytes32 bindingEcho, bytes32 evidenceHash)
    {
        uint256 entry = gasleft();
        if (assessmentEntryGas == 0) return (0, commandHash, bindingHash, bytes32(entry));
        if (entry < assessmentEntryGas) revert("assessment needs the forwarded gas");
        return (0, commandHash, bindingHash, keccak256(abi.encode(config, commandHash)));
    }
}

/// @notice Answers APPLICABLE to one expected consultation and REJECTED to any other, so a test can
///         observe the operation, subject, destination, and amount an endpoint passes.
/// @dev The evidence is `keccak256(abi.encode(config, commandHash))` whatever the outcome, the same
///      formula as MockBoundDependency, so evidence from instances with different configurations differs.
contract MockExpectedConsultationDependency is ITrustBoundDependency {
    bytes32 public immutable config;
    uint8 public immutable expectedOperation;
    address public immutable expectedSubject;
    address public immutable expectedDestination;
    uint256 public immutable expectedAmount;

    constructor(bytes32 config_, uint8 operation, address subject, address destination, uint256 amount) {
        config = config_;
        expectedOperation = operation;
        expectedSubject = subject;
        expectedDestination = destination;
        expectedAmount = amount;
    }

    function configurationDigest() external view returns (bytes32) {
        return config;
    }

    function assess(
        bytes32 commandHash,
        uint8 operation,
        address subject,
        address destination,
        uint256 amount,
        bytes32 bindingHash,
        uint64
    ) external view returns (uint8 outcome, bytes32 commandEcho, bytes32 bindingEcho, bytes32 evidenceHash) {
        bool expected = operation == expectedOperation && subject == expectedSubject
            && destination == expectedDestination && amount == expectedAmount;
        return (expected ? 0 : 1, commandHash, bindingHash, keccak256(abi.encode(config, commandHash)));
    }
}

/// @notice A holder-judging IDENTITY dependency whose declaration, like its other reads, needs every unit of
///         the gas the endpoint documents as forwarded. An instance with zero thresholds is the gauge: it
///         returns what its first statement read instead of checking it.
contract MockFullGasHolderJudgment is MockFullGasDependency, ITrustHolderJudgment {
    uint256 public immutable judgmentEntryGas;

    constructor(bytes32 config_, uint256 configurationEntryGas_, uint256 assessmentEntryGas_, uint256 judgmentEntryGas_)
        MockFullGasDependency(config_, configurationEntryGas_, assessmentEntryGas_)
    {
        judgmentEntryGas = judgmentEntryGas_;
    }

    function judgesHolders() external view returns (bytes32 tag) {
        uint256 entry = gasleft();
        if (judgmentEntryGas == 0) return bytes32(entry);
        if (entry < judgmentEntryGas) revert("holder judgment read needs the forwarded gas");
        return TrustKernelTypes.HOLDER_JUDGMENT_TAG;
    }
}

/// @notice MockExpectedConsultationDependency that also declares the holder judgment, so an endpoint admits
///         a REKEY and a RELEASE to another account and a test observes the arguments of those consultations.
contract MockExpectedHolderJudgment is MockExpectedConsultationDependency, ITrustHolderJudgment {
    constructor(bytes32 config_, uint8 operation, address subject, address destination, uint256 amount)
        MockExpectedConsultationDependency(config_, operation, subject, destination, amount)
    {}

    function judgesHolders() external pure returns (bytes32 tag) {
        return TrustKernelTypes.HOLDER_JUDGMENT_TAG;
    }
}
