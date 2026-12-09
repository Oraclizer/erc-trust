// SPDX-License-Identifier: BSD-3-Clause
pragma solidity 0.8.36;

import {TrustTestBase} from "./TrustTestBase.t.sol";
import {TrustToken} from "../src/TrustToken.sol";
import {IERCTrustKernel, TrustKernelTypes} from "../src/generated/IERCTrustKernel.sol";
import {TrustDependencyBinding} from "../src/TrustDependencyBinding.sol";
import {TrustConsultationGasShortfall} from "../src/TrustErrors.sol";
import {MockBoundDependency} from "./mocks/MockBoundDependency.sol";
import {MockFullGasDependency, MockFullGasHolderJudgment} from "./mocks/MockConsultationDependencies.sol";

/// @notice A consultation that cannot be given its documented gas is never reported as a dependency fault,
///         on the paths swept here: command execution, typed holding operations (an ISSUE consults two
///         bindings, a REKEY one), rebinding, the holder-judgment read of an IDENTITY rebind, and a dependency
///         that is an EIP-7702 delegated account. Constructor binding and trustProfile() use the same
///         consultation code.
/// @dev Every dependency here needs exactly the documented gas (MockFullGasDependency), so it fails whenever
///      it receives less. A scenario finds the boundary, the smallest gas at which the call stops reverting
///      with TrustConsultationGasShortfall, and then makes the call with every gas value from SWEEP_BELOW
///      below to SWEEP_ABOVE above it. No call may revert with TrustOperationalFailure or TrustRejected, the
///      call applies when it carries enough gas, and a call that applies leaves the state the scenario
///      expects. Below the boundary the window covers every gas value at which a floor without
///      CALL_OVERHEAD_GAS would make a call, for each consultation of the command (the consultations of one
///      binding are under 3,000 gas apart; the two bindings of an ISSUE get the wider window
///      SWEEP_BELOW_TWO_BINDINGS). Each call runs inside a frame that reverts, so its state, logs,
///      and EIP-2929 warm accounts roll back and every call starts from the same state. Accounts created in
///      setUp are cold when a test starts, because setUp runs as an earlier transaction; the sweeps that rely
///      on it assert it before and after sweeping, by measuring an account access inside a frame that
///      reverts. The costliest sweep, the two-binding ISSUE sweep, spends about 2.1 billion gas; foundry.toml
///      pins the test gas limit at 2**33 so that it keeps a fourfold margin whatever the Foundry default.
contract TrustConsultationGasTest is TrustTestBase {
    uint256 internal constant SWEEP_BELOW = 10_000;
    /// @dev An ISSUE consults two bindings, POLICY and then IDENTITY, so its first consultation lies further
    ///      below the boundary that its last consultation sets; the wider window covers both.
    uint256 internal constant SWEEP_BELOW_TWO_BINDINGS = 25_000;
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
    uint256 internal constant OUTCOME_UNEXPECTED_STATE = 7;
    uint256 internal constant COLD_ACCESS_FLOOR = 2_000;

    uint256 internal configurationEntryGas;
    uint256 internal assessmentEntryGas;
    uint256 internal judgmentEntryGas;
    uint256 internal judgeConfigurationEntryGas;
    uint256 internal judgeAssessmentEntryGas;
    MockFullGasDependency internal coldDependency;
    MockFullGasHolderJudgment internal coldJudge;
    bytes32 internal coldJudgeCodeHash;
    MockFullGasDependency internal delegationTarget;
    address internal delegatedDependency;
    TrustToken internal delegatedToken;
    /// @dev When nonzero, a probe that applies must leave this dependency root.
    bytes32 internal expectedRoot;

    function setUp() public override {
        super.setUp();
        // Calibration: a gauge reports what its first statement reads when given exactly the documented gas.
        // The gas before that statement depends on the contract's dispatch, so each contract has its own gauge.
        MockFullGasDependency gauge = new MockFullGasDependency(bytes32(0), 0, 0);
        configurationEntryGas = uint256(gauge.configurationDigest{gas: TrustDependencyBinding.STATICCALL_GAS}());
        (,,, bytes32 assessmentEntry) = gauge.assess{gas: TrustDependencyBinding.STATICCALL_GAS}(
            bytes32(0), 0, address(0), address(0), 0, bytes32(0), 0
        );
        assessmentEntryGas = uint256(assessmentEntry);
        MockFullGasHolderJudgment judgeGauge = new MockFullGasHolderJudgment(bytes32(0), 0, 0, 0);
        judgeConfigurationEntryGas =
            uint256(judgeGauge.configurationDigest{gas: TrustDependencyBinding.STATICCALL_GAS}());
        (,,, bytes32 judgeAssessmentEntry) = judgeGauge.assess{gas: TrustDependencyBinding.STATICCALL_GAS}(
            bytes32(0), 0, address(0), address(0), 0, bytes32(0), 0
        );
        judgeAssessmentEntryGas = uint256(judgeAssessmentEntry);
        judgmentEntryGas = uint256(judgeGauge.judgesHolders{gas: TrustDependencyBinding.STATICCALL_GAS}());

        coldDependency = _fullGasDependency("FULL-GAS-REBIND");
        coldJudge = new MockFullGasHolderJudgment(
            keccak256("FULL-GAS-JUDGE"), judgeConfigurationEntryGas, judgeAssessmentEntryGas, judgmentEntryGas
        );
        // Read here, in an earlier transaction, so that the test can expect the binding without warming it.
        coldJudgeCodeHash = address(coldJudge).codehash;
        delegationTarget = _fullGasDependency("FULL-GAS-DELEGATED");
        delegatedDependency = vm.addr(DELEGATOR_KEY);
        vm.signAndAttachDelegation(address(delegationTarget), DELEGATOR_KEY);
        _assert(
            delegatedDependency.code.length == 23 && bytes3(delegatedDependency.code) == bytes3(0xef0100),
            "the account carries an EIP-7702 delegation designator"
        );
        // A token bound to the delegated dependency here, so that the command sweep finds the account and its
        // delegation target cold, as the first consultation of a real transaction does.
        vm.setEvmVersion("prague");
        delegatedToken = new TrustToken(
            "ERC-TRUST Reference",
            "TRUST",
            18,
            address(this),
            address(this),
            INITIAL_SUPPLY,
            AUTHORITY_REF,
            address(this),
            delegatedDependency,
            address(dependency),
            address(dependency),
            address(dependency),
            SCHEMA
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

        bytes memory judgment = abi.encodeCall(coldJudge.judgesHolders, ());
        bytes memory result;
        (ok, result) = address(coldJudge).staticcall{gas: documented}(judgment);
        _assert(
            ok && abi.decode(result, (bytes32)) == TrustKernelTypes.HOLDER_JUDGMENT_TAG,
            "the holder judgment read succeeds with the documented gas"
        );
        (ok,) = address(coldJudge).staticcall{gas: documented - 1}(judgment);
        _assert(!ok, "the holder judgment read fails with one unit less");
        (ok,) = address(coldJudge).staticcall{gas: documented}(configuration);
        _assert(ok, "the judging dependency's configuration read succeeds with the documented gas");
        (ok,) = address(coldJudge).staticcall{gas: documented - 1}(configuration);
        _assert(!ok, "and fails with one unit less");
    }

    /// @dev An access costs the cold price on a fresh account and the warm price after a first access, and
    ///      the measurement itself leaves the account cold.
    function testAccessCostSeparatesColdFromWarm() external view {
        address fresh = address(0xC01D);
        _assert(_accessCost(fresh) > COLD_ACCESS_FLOOR, "a fresh account is cold");
        _assert(_accessCost(fresh) > COLD_ACCESS_FLOOR, "measuring does not warm it");
        _assert(fresh.code.length == 0, "touch the account");
        _assert(_accessCost(fresh) < COLD_ACCESS_FLOOR, "a touched account is warm");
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

    /// @dev A typed holding operation: an ISSUE consults POLICY and then IDENTITY, each needing exactly the
    ///      documented gas, and a REKEY consults IDENTITY alone. The dependencies are created in this test, so
    ///      their addresses are warm.
    function testStarvedHoldingConsultationIsNeverReportedAsADependencyFault() external {
        MockFullGasDependency policy = _fullGasDependency("FULL-GAS-HOLDING-POLICY");
        MockFullGasHolderJudgment identity = new MockFullGasHolderJudgment(
            keccak256("FULL-GAS-HOLDING-IDENTITY"),
            judgeConfigurationEntryGas,
            judgeAssessmentEntryGas,
            judgmentEntryGas
        );
        token = new TrustToken(
            "ERC-TRUST Reference",
            "TRUST",
            18,
            address(this),
            address(this),
            INITIAL_SUPPLY,
            AUTHORITY_REF,
            address(this),
            address(policy),
            address(identity),
            address(dependency),
            address(dependency),
            SCHEMA
        );
        _registerIssuer();
        TrustKernelTypes.HoldingRequest memory issue =
            _holding(TrustKernelTypes.HoldingKind.ISSUE, address(buyer), address(0), 1 ether, 81);
        _sweepWindow(
            abi.encodeCall(token.executeHoldingOperation, (issue)), AMPLE_COMMAND_GAS, SWEEP_BELOW_TWO_BINDINGS
        );
        token.executeHoldingOperation(issue);
        _assertEq(token.balanceOf(address(buyer)), 1 ether, "the issue applied exactly once");

        TrustKernelTypes.HoldingRequest memory rekey =
            _holding(TrustKernelTypes.HoldingKind.REKEY, address(buyer), address(recovered), 1 ether, 82);
        _sweep(abi.encodeCall(token.executeHoldingOperation, (rekey)), AMPLE_COMMAND_GAS);
        token.executeHoldingOperation(rekey);
        _assertEq(token.balanceOf(address(recovered)), 1 ether, "the replacement applied exactly once");
    }

    /// @dev Rebinding. The dependency was created in setUp, so its address is cold when the rebind reads it.
    function testRebindNeverReportsAStarvedDependency() external {
        bytes32 authorization = keccak256("FULL-GAS-REBIND");
        _assertCold(address(coldDependency), "the dependency is cold before the sweep");
        _sweep(
            abi.encodeCall(
                token.rebindDependency,
                (TrustKernelTypes.BindingKind.POLICY, address(coldDependency), SCHEMA, authorization, 41)
            ),
            AMPLE_REBIND_GAS
        );
        _assertCold(address(coldDependency), "every probe left the dependency cold");
        token.rebindDependency(TrustKernelTypes.BindingKind.POLICY, address(coldDependency), SCHEMA, authorization, 41);
        _assert(token.trustProfile().full, "the rebound dependency is live");
    }

    /// @dev Rebinding the IDENTITY dependency also reads its holder-judgment declaration with the consultation
    ///      gas. A read that cannot be given that gas reverts the bind: no gas value binds the dependency while
    ///      recording that it does not judge holders.
    function testIdentityRebindNeverRecordsAStarvedHolderJudgment() external {
        bytes32 authorization = keccak256("FULL-GAS-JUDGE-REBIND");
        bytes32 configured = keccak256("CONFIG-V1");
        bytes32 unchanged = keccak256(
            abi.encode(
                DOMAIN,
                uint8(0),
                address(dependency),
                address(dependency).codehash,
                configured,
                SCHEMA,
                false,
                uint64(1)
            )
        );
        bytes32 judging = keccak256(
            abi.encode(
                DOMAIN,
                uint8(TrustKernelTypes.BindingKind.IDENTITY),
                address(coldJudge),
                coldJudgeCodeHash,
                keccak256("FULL-GAS-JUDGE"),
                SCHEMA,
                true,
                uint64(2)
            )
        );
        bytes32 settlement = keccak256(
            abi.encode(
                DOMAIN,
                uint8(2),
                address(dependency),
                address(dependency).codehash,
                configured,
                SCHEMA,
                false,
                uint64(1)
            )
        );
        bytes32 entitlement = keccak256(
            abi.encode(
                DOMAIN,
                uint8(3),
                address(dependency),
                address(dependency).codehash,
                configured,
                SCHEMA,
                false,
                uint64(1)
            )
        );
        expectedRoot = _recomputeDependencyRoot(unchanged, judging, settlement, entitlement);
        _assertCold(address(coldJudge), "the judging dependency is cold before the sweep");
        _sweep(
            abi.encodeCall(
                token.rebindDependency,
                (TrustKernelTypes.BindingKind.IDENTITY, address(coldJudge), SCHEMA, authorization, 71)
            ),
            AMPLE_REBIND_GAS
        );
        _assertCold(address(coldJudge), "every probe left the judging dependency cold");
        expectedRoot = bytes32(0);
        token.rebindDependency(TrustKernelTypes.BindingKind.IDENTITY, address(coldJudge), SCHEMA, authorization, 71);
        (bytes32 root,) = token.dependencyState();
        _assertEq(root, _recomputeDependencyRoot(unchanged, judging, settlement, entitlement), "judgment recorded");
    }

    /// @dev Rebinding to an EIP-7702 delegated account. The account and its delegation target were created in
    ///      setUp, so the rebind finds both cold, the costliest call a consultation can make.
    function testDelegatedDependencyRebindNeverReportsAStarvedDependency() external {
        vm.setEvmVersion("prague");
        bytes32 authorization = keccak256("FULL-GAS-DELEGATED-REBIND");
        _assertCold(delegatedDependency, "the delegated account is cold before the sweep");
        _assertCold(address(delegationTarget), "the delegation target is cold before the sweep");
        _sweep(
            abi.encodeCall(
                token.rebindDependency,
                (TrustKernelTypes.BindingKind.POLICY, delegatedDependency, SCHEMA, authorization, 51)
            ),
            AMPLE_REBIND_GAS
        );
        _assertCold(delegatedDependency, "every probe left the delegated account cold");
        _assertCold(address(delegationTarget), "every probe left the delegation target cold");
        token.rebindDependency(TrustKernelTypes.BindingKind.POLICY, delegatedDependency, SCHEMA, authorization, 51);
        _assert(token.trustProfile().full, "the delegated dependency is live");
    }

    /// @dev Command execution with an EIP-7702 delegated account bound as the policy dependency when the token
    ///      was created in setUp, so the first consultation finds the account and its delegation target cold.
    function testDelegatedDependencyCommandNeverReportsAStarvedDependency() external {
        vm.setEvmVersion("prague");
        token = delegatedToken;
        TrustKernelTypes.ActionRequest memory freeze = _request(TrustKernelTypes.ActionKind.FREEZE, 62, 1 ether);
        _assertCold(delegatedDependency, "the delegated account is cold before the sweep");
        _assertCold(address(delegationTarget), "the delegation target is cold before the sweep");
        _sweep(abi.encodeCall(token.executeRegulatoryAction, (freeze)), AMPLE_COMMAND_GAS);
        _assertCold(delegatedDependency, "every probe left the delegated account cold");
        _assertCold(address(delegationTarget), "every probe left the delegation target cold");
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
            if (ok && expectedRoot != bytes32(0)) {
                (bytes32 root,) = token.dependencyState();
                if (root != expectedRoot) outcome = OUTCOME_UNEXPECTED_STATE;
            }
        }
        assembly ("memory-safe") {
            mstore(0, outcome)
            revert(0, 0x20)
        }
    }

    /// @dev Measures the gas of one account access and reverts with it, so the access rolls back and leaves the
    ///      account as it found it. Called through `this`; it is not a test.
    function accessCostProbe(address account) external view {
        assembly ("memory-safe") {
            let before := gas()
            // The code hash is returned, so the optimizer cannot drop the access.
            let codeHash := extcodehash(account)
            mstore(0, sub(before, gas()))
            mstore(0x20, codeHash)
            revert(0, 0x40)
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
        boundary = _sweepWindow(data, ampleGas, SWEEP_BELOW);
    }

    function _sweepWindow(bytes memory data, uint256 ampleGas, uint256 below) internal returns (uint256 boundary) {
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
        for (uint256 gasLimit = boundary - below; gasLimit <= boundary + SWEEP_ABOVE; ++gasLimit) {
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
        _assert(
            outcome != OUTCOME_UNEXPECTED_STATE,
            "a call that applies leaves the expected state, never a binding recorded from a starved read"
        );
    }

    function _accessCost(address account) internal view returns (uint256 cost) {
        (bool ok, bytes memory result) = address(this).staticcall(abi.encodeCall(this.accessCostProbe, (account)));
        _assert(!ok && result.length == 64, "the access probe reports a cost");
        (cost,) = abi.decode(result, (uint256, bytes32));
    }

    function _assertCold(address account, string memory message) internal view {
        _assert(_accessCost(account) > COLD_ACCESS_FLOOR, message);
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
