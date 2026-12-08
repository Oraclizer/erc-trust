// SPDX-License-Identifier: BSD-3-Clause
pragma solidity 0.8.36;

import {TrustTestBase} from "./TrustTestBase.t.sol";
import {IERCTrustKernel, TrustKernelTypes} from "../src/generated/IERCTrustKernel.sol";
import {TrustDependencyBinding} from "../src/TrustDependencyBinding.sol";
import {TrustConsultationGasShortfall} from "../src/TrustErrors.sol";
import {MockBoundDependency} from "./mocks/MockBoundDependency.sol";
import {MockFullGasDependency} from "./mocks/MockConsultationDependencies.sol";

/// @notice A consultation that cannot be given its documented gas is never reported as a dependency fault,
///         on the paths swept here: command execution, rebinding, and a dependency that is an EIP-7702
///         delegated account. Constructor binding and trustProfile() use the same consultation code.
/// @dev Every dependency here needs exactly the documented gas (MockFullGasDependency), so it fails whenever
///      it receives less. A scenario finds the boundary, the smallest gas at which the call stops reverting
///      with TrustConsultationGasShortfall, and then makes the call with every gas value from SWEEP_BELOW
///      below to SWEEP_ABOVE above it. No call may revert with TrustOperationalFailure or TrustRejected, and
///      the call applies when it carries enough gas. Below the boundary the window covers every gas value at
///      which a floor without CALL_OVERHEAD_GAS would make a call, for each consultation of the command (the
///      two consultations of one binding are under 2,000 gas apart). Each call runs inside a frame that
///      reverts, so its state, logs, and EIP-2929 warm accounts roll back and every call starts from the same
///      state. Accounts created in setUp are cold when a test starts, because setUp runs as an earlier
///      transaction. A test may spend at most 2**30 gas; the costliest sweep, a rebind, spends about 700
///      million.
contract TrustConsultationGasTest is TrustTestBase {
    uint256 internal constant SWEEP_BELOW = 10_000;
    uint256 internal constant SWEEP_ABOVE = 500;
    uint256 internal constant AMPLE_COMMAND_GAS = 2_000_000;
    uint256 internal constant AMPLE_REBIND_GAS = 1_000_000;
    uint256 internal constant DELEGATOR_KEY = 0xA11CE;

    uint256 internal constant OUTCOME_APPLIED = 1;
    uint256 internal constant OUTCOME_SHORTFALL = 2;
    uint256 internal constant OUTCOME_OTHER = 3;
    uint256 internal constant OUTCOME_DEPENDENCY_FAULT = 4;
    uint256 internal constant OUTCOME_UNEXPECTED_SHORTFALL_DATA = 5;
    uint256 internal constant OUTCOME_UNDERFUNDED_PROBE = 6;

    uint256 internal configurationEntryGas;
    uint256 internal assessmentEntryGas;
    MockFullGasDependency internal coldDependency;
    MockFullGasDependency internal delegationTarget;
    address internal delegatedDependency;

    function setUp() public override {
        super.setUp();
        // Calibration: the gauge reports what its first statement reads when given exactly the documented gas.
        MockFullGasDependency gauge = new MockFullGasDependency(bytes32(0), 0, 0);
        configurationEntryGas = uint256(gauge.configurationDigest{gas: TrustDependencyBinding.STATICCALL_GAS}());
        (,,, bytes32 assessmentEntry) = gauge.assess{gas: TrustDependencyBinding.STATICCALL_GAS}(
            bytes32(0), 0, address(0), address(0), 0, bytes32(0), 0
        );
        assessmentEntryGas = uint256(assessmentEntry);

        coldDependency = _fullGasDependency("FULL-GAS-REBIND");
        delegationTarget = _fullGasDependency("FULL-GAS-DELEGATED");
        delegatedDependency = vm.addr(DELEGATOR_KEY);
        vm.signAndAttachDelegation(address(delegationTarget), DELEGATOR_KEY);
        _assert(
            delegatedDependency.code.length == 23 && bytes3(delegatedDependency.code) == bytes3(0xef0100),
            "the account carries an EIP-7702 delegation designator"
        );
    }

    /// @dev The calibration is exact: a dependency succeeds with the documented gas and fails with one unit less.
    function testFullGasDependencyNeedsExactlyTheDocumentedGas() external {
        MockFullGasDependency needy = _fullGasDependency("FULL-GAS-SELF-CHECK");
        uint256 documented = TrustDependencyBinding.STATICCALL_GAS;
        bytes memory configuration = abi.encodeCall(needy.configurationDigest, ());
        bytes memory assessment =
            abi.encodeCall(needy.assess, (bytes32(0), 0, address(0), address(0), 0, bytes32(0), 0));
        (bool ok,) = address(needy).staticcall{gas: documented}(configuration);
        _assert(ok, "the configuration read succeeds with the documented gas");
        (ok,) = address(needy).staticcall{gas: documented - 1}(configuration);
        _assert(!ok, "the configuration read fails with one unit less");
        (ok,) = address(needy).staticcall{gas: documented}(assessment);
        _assert(ok, "the assessment succeeds with the documented gas");
        (ok,) = address(needy).staticcall{gas: documented - 1}(assessment);
        _assert(!ok, "the assessment fails with one unit less");
    }

    /// @dev Command execution. The dependency is created in this test, so its address is warm.
    function testStarvedConsultationIsNeverReportedAsADependencyFault() external {
        MockFullGasDependency commandDependency = _fullGasDependency("FULL-GAS-COMMAND");
        token = _deploy(MockBoundDependency(address(commandDependency)));
        TrustKernelTypes.ActionRequest memory freeze = _request(TrustKernelTypes.ActionKind.FREEZE, 190, 1 ether);
        _sweep(abi.encodeCall(token.executeRegulatoryAction, (freeze)), AMPLE_COMMAND_GAS);
        token.executeRegulatoryAction(freeze);
        _assertEq(token.getFrozenTokens(address(this)), 1 ether, "applied exactly once");
    }

    /// @dev Rebinding. The dependency was created in setUp, so its address is cold when the rebind reads it.
    function testRebindNeverReportsAStarvedDependency() external {
        bytes32 authorization = keccak256("FULL-GAS-REBIND");
        _sweep(
            abi.encodeCall(
                token.rebindDependency,
                (TrustKernelTypes.BindingKind.POLICY, address(coldDependency), SCHEMA, authorization, 41)
            ),
            AMPLE_REBIND_GAS
        );
        token.rebindDependency(TrustKernelTypes.BindingKind.POLICY, address(coldDependency), SCHEMA, authorization, 41);
        _assert(token.trustProfile().full, "the rebound dependency is live");
    }

    /// @dev Rebinding to an EIP-7702 delegated account. The account and its delegation target were created in
    ///      setUp, so the rebind finds both cold, the costliest call a consultation can make.
    function testDelegatedDependencyRebindNeverReportsAStarvedDependency() external {
        vm.setEvmVersion("prague");
        bytes32 authorization = keccak256("FULL-GAS-DELEGATED-REBIND");
        _sweep(
            abi.encodeCall(
                token.rebindDependency,
                (TrustKernelTypes.BindingKind.POLICY, delegatedDependency, SCHEMA, authorization, 51)
            ),
            AMPLE_REBIND_GAS
        );
        token.rebindDependency(TrustKernelTypes.BindingKind.POLICY, delegatedDependency, SCHEMA, authorization, 51);
        _assert(token.trustProfile().full, "the delegated dependency is live");
    }

    /// @dev Command execution with an EIP-7702 delegated account bound as the policy dependency.
    function testDelegatedDependencyCommandNeverReportsAStarvedDependency() external {
        vm.setEvmVersion("prague");
        token.rebindDependency(
            TrustKernelTypes.BindingKind.POLICY,
            delegatedDependency,
            SCHEMA,
            keccak256("FULL-GAS-DELEGATED-COMMAND"),
            61
        );
        TrustKernelTypes.ActionRequest memory freeze = _request(TrustKernelTypes.ActionKind.FREEZE, 62, 1 ether);
        _sweep(abi.encodeCall(token.executeRegulatoryAction, (freeze)), AMPLE_COMMAND_GAS);
        token.executeRegulatoryAction(freeze);
        _assertEq(token.getFrozenTokens(address(this)), 1 ether, "applied through the delegated dependency");
    }

    /// @dev Calls the token with exactly `gasLimit` gas and reverts with the classified outcome, so the call
    ///      leaves nothing behind. The sweep calls it through `this`; it is not a test.
    function probeWithGas(uint256 gasLimit, bytes calldata data) external {
        uint256 outcome = OUTCOME_UNDERFUNDED_PROBE;
        if (gasleft() > gasLimit + gasLimit / 63 + 20_000) {
            (bool ok, bytes memory result) = address(token).call{gas: gasLimit}(data);
            outcome = ok ? OUTCOME_APPLIED : _classify(result);
        }
        assembly ("memory-safe") {
            mstore(0, outcome)
            revert(0, 0x20)
        }
    }

    // ------------------------------------------------------------------
    // Helpers
    // ------------------------------------------------------------------

    function _fullGasDependency(string memory label) internal returns (MockFullGasDependency) {
        return new MockFullGasDependency(keccak256(bytes(label)), configurationEntryGas, assessmentEntryGas);
    }

    /// @dev Finds the boundary and calls the token with every gas value around it; returns the boundary.
    function _sweep(bytes memory data, uint256 ampleGas) internal returns (uint256 boundary) {
        bytes memory probe = abi.encodeCall(this.probeWithGas, (0, data));
        _assert(_outcome(probe, ampleGas) == OUTCOME_APPLIED, "the call applies when it carries enough gas");
        uint256 low = 20_000;
        while (_outcome(probe, low) != OUTCOME_SHORTFALL) {
            low += 1_000;
            _assert(low < ampleGas, "the shortfall error is reached");
        }
        uint256 high = ampleGas;
        while (high - low > 1) {
            uint256 middle = (low + high) / 2;
            if (_outcome(probe, middle) == OUTCOME_SHORTFALL) low = middle;
            else high = middle;
        }
        boundary = high;
        for (uint256 gasLimit = boundary - SWEEP_BELOW; gasLimit <= boundary + SWEEP_ABOVE; ++gasLimit) {
            _outcome(probe, gasLimit);
        }
    }

    /// @dev Runs one probe. The calldata is patched in place and only 32 bytes of return data are copied, so a
    ///      long sweep does not grow memory.
    function _outcome(bytes memory probe, uint256 gasLimit) internal returns (uint256 outcome) {
        assembly ("memory-safe") {
            mstore(add(probe, 0x24), gasLimit)
            mstore(0, 0)
            let ok := call(gas(), address(), 0, add(probe, 0x20), mload(probe), 0, 0x20)
            if or(ok, iszero(eq(returndatasize(), 0x20))) { mstore(0, 0) }
            outcome := mload(0)
        }
        _assert(outcome != 0 && outcome != OUTCOME_UNDERFUNDED_PROBE, "the probe reports an outcome");
        _assert(outcome != OUTCOME_UNEXPECTED_SHORTFALL_DATA, "the shortfall error names the floor of the consultation");
        _assert(
            outcome != OUTCOME_DEPENDENCY_FAULT,
            "a consultation that did not receive its gas is never reported as a dependency fault"
        );
    }

    function _classify(bytes memory result) internal pure returns (uint256) {
        bytes4 selector = _selector(result);
        if (selector == TrustConsultationGasShortfall.selector) {
            uint256 gasRequired;
            if (result.length == 36) {
                assembly ("memory-safe") {
                    gasRequired := mload(add(result, 0x24))
                }
            }
            return gasRequired == TrustDependencyBinding.CONSULTATION_GAS_FLOOR
                ? OUTCOME_SHORTFALL
                : OUTCOME_UNEXPECTED_SHORTFALL_DATA;
        }
        if (
            selector == IERCTrustKernel.TrustOperationalFailure.selector
                || selector == IERCTrustKernel.TrustRejected.selector
        ) return OUTCOME_DEPENDENCY_FAULT;
        return OUTCOME_OTHER;
    }
}
