// SPDX-License-Identifier: BSD-3-Clause
pragma solidity 0.8.36;

import {TrustTestBase, Vm} from "./TrustTestBase.t.sol";
import {TrustToken} from "../src/TrustToken.sol";
import {IERCTrustKernel, TrustKernelTypes} from "../src/generated/IERCTrustKernel.sol";
import {IERC20} from "../src/interfaces/IERC20.sol";
import {TrustZeroAddress} from "../src/TrustErrors.sol";
import {MockBoundDependency} from "./mocks/MockBoundDependency.sol";
import {MockExpectedConsultationDependency, MockExpectedHolderJudgment} from "./mocks/MockConsultationDependencies.sol";
import {MockAuthorityBatcher, MockHolderJudgment} from "./mocks/MockHolderJudgment.sol";
import {TrustNativeTypes} from "../src/TrustNativeTypes.sol";

/// @notice Kernel version 3 on the native endpoint: a RELEASE to another account of the declared prior holder,
///         the holder-judgment declaration of the IDENTITY dependency, and the typed holding operations ISSUE,
///         REDEEM, and REKEY under the issuer register. Each test names the case of the specification's test
///         table it exercises, with its positive and negative sides.
contract TrustKernelV3UnitTest is TrustTestBase {
    bytes32 internal constant HOLDING_APPLIED_TOPIC = keccak256(
        "HoldingOperationApplied(bytes32,uint8,address,address,uint256,bytes32,bytes32,bytes32,bytes32,bytes32,uint256,uint256,uint256,uint256,uint256,uint256,bytes32)"
    );
    bytes32 internal constant ISSUER_CHANGED_TOPIC =
        keccak256("TrustIssuerAuthorityChanged(bytes32,address,uint64,bool)");
    bytes32 internal constant TRANSFER_TOPIC = keccak256("Transfer(address,address,uint256)");
    bytes32 internal constant FORCED_TRANSFER_TOPIC = keccak256("ForcedTransfer(address,address,uint256)");
    bytes32 internal constant REVERSAL_APPLIED_TOPIC =
        keccak256("RegulatoryReversalApplied(bytes32,uint8,bytes32,bytes32)");
    bytes32 internal constant DEPENDENCY_CHANGED_TOPIC =
        keccak256("TrustDependencyChanged(uint8,bytes32,bytes32,bytes32,uint64)");

    uint8 internal constant ISSUE_CODE = 0x40;
    uint8 internal constant REKEY_CODE = 0x42;
    uint8 internal constant RELEASE_CODE = 0x81;
    uint256 internal constant HOLDER = 1;
    uint256 internal constant OTHER_HOLDER = 2;

    /// @dev Wallets of the test contract's holder (HOLDER) and of another holder.
    address internal constant LOST_WALLET = address(0xB01D);
    address internal constant NEW_WALLET = address(0xB02D);
    address internal constant HOLDER_ACCOUNT = address(0xB03D);
    address internal constant STRANGER = address(0x5752);

    MockHolderJudgment internal judge;

    function setUp() public override {
        super.setUp();
        judge = new MockHolderJudgment(keccak256("JUDGE-V1"));
        judge.setHolder(address(this), HOLDER);
        judge.setHolder(LOST_WALLET, HOLDER);
        judge.setHolder(NEW_WALLET, HOLDER);
        judge.setHolder(HOLDER_ACCOUNT, HOLDER);
        judge.setHolder(STRANGER, OTHER_HOLDER);
        judge.setHolder(address(buyer), 3);
        token = _deployIdentity(address(judge));
        _registerIssuer();
    }

    // ------------------------------------------------------------------
    // Release destination
    // ------------------------------------------------------------------

    /// @dev Release destination: the encumbered amount moves to the destination; the receipt names the
    ///      declared prior holder as subject and the destination as destination.
    function testReleaseToAnotherAccountOfTheHolder() external {
        TrustKernelTypes.ActionRequest memory seize = _request(TrustKernelTypes.ActionKind.SEIZE, 300, 80 ether);
        token.executeRegulatoryAction(seize);
        uint256 priorBalance = token.balanceOf(address(this));
        TrustKernelTypes.ReversalRequest memory release =
            _reversalTo(seize.actionId, TrustKernelTypes.ReversalKind.RELEASE, 301, HOLDER_ACCOUNT);

        vm.recordLogs();
        bytes32 returned = token.executeRegulatoryReversal(release);
        Vm.Log[] memory logs = vm.getRecordedLogs();

        _assertEq(token.balanceOf(HOLDER_ACCOUNT), 80 ether, "the destination receives the encumbered amount");
        _assertEq(token.balanceOf(address(this)), priorBalance, "the declared account of the holder is unchanged");
        _assertEq(token.balanceOf(address(custodian)), 0, "the custodian no longer holds the seized amount");
        // The custody backing is released: units the custodian receives afterwards are its own.
        _seed(address(custodian), 1 ether);
        _assert(token.canTransfer(address(custodian), address(buyer), 1 ether), "no backing remains");
        TrustKernelTypes.CaseRecord memory caseState = token.caseRecord(seize.caseId);
        _assert(caseState.phase == TrustKernelTypes.CasePhase.TERMINAL, "the custody case closes");
        _assert(token.actionRecord(seize.actionId).lifecycle == TrustKernelTypes.Lifecycle.REVERSED, "seizure reversed");
        _assertEq(token.actionRecord(seize.actionId).subject, address(this), "the action keeps the prior holder");

        TrustKernelTypes.Receipt memory r = token.receipt(release.reversalId);
        _assertEq(r.subject, address(this), "receipt subject is the declared prior holder");
        _assertEq(r.source, address(custodian), "receipt source is the custodian");
        _assertEq(r.destination, HOLDER_ACCOUNT, "receipt destination is the effective destination");
        _assertEq(r.amount, 80 ether, "receipt amount");
        _assertEq(r.receiptHash, returned, "stored and returned receipt hash");
        _assertEq(_recomputeReceiptHash(r), returned, "indexer recomputation");

        // Transfer and ForcedTransfer to the destination precede the applied event, which is the final log.
        Vm.Log memory last = logs[logs.length - 1];
        _assertEq(last.topics[0], REVERSAL_APPLIED_TOPIC, "the applied event is final");
        _assertEq(abi.decode(last.data, (bytes32)), returned, "event receipt hash");
        _assertEq(logs[logs.length - 2].topics[0], FORCED_TRANSFER_TOPIC, "forced transfer before the event");
        _assertEq(
            address(uint160(uint256(logs[logs.length - 2].topics[2]))), HOLDER_ACCOUNT, "forced to the destination"
        );
        _assertEq(logs[logs.length - 3].topics[0], TRANSFER_TOPIC, "transfer before the forced transfer");
    }

    /// @dev The IDENTITY consultation of a RELEASE names the effective destination as the destination.
    function testReleaseConsultsIdentityAboutTheEffectiveDestination() external {
        TrustKernelTypes.ActionRequest memory seize = _request(TrustKernelTypes.ActionKind.SEIZE, 302, 70 ether);
        token.executeRegulatoryAction(seize);
        MockExpectedHolderJudgment aboutPriorHolder = new MockExpectedHolderJudgment(
            keccak256("RELEASE-ABOUT-PRIOR-HOLDER"), RELEASE_CODE, address(this), address(this), 70 ether
        );
        token.rebindDependency(
            TrustKernelTypes.BindingKind.IDENTITY, address(aboutPriorHolder), SCHEMA, keccak256("REBIND-302"), 302
        );
        _expectRejected(
            abi.encodeCall(
                token.executeRegulatoryReversal,
                (_reversalTo(seize.actionId, TrustKernelTypes.ReversalKind.RELEASE, 303, HOLDER_ACCOUNT))
            ),
            101,
            "a release to another account is not judged about the declared account"
        );
        MockExpectedHolderJudgment aboutDestination = new MockExpectedHolderJudgment(
            keccak256("RELEASE-ABOUT-DESTINATION"), RELEASE_CODE, address(this), HOLDER_ACCOUNT, 70 ether
        );
        token.rebindDependency(
            TrustKernelTypes.BindingKind.IDENTITY, address(aboutDestination), SCHEMA, keccak256("REBIND-303"), 303
        );
        TrustKernelTypes.ReversalRequest memory release =
            _reversalTo(seize.actionId, TrustKernelTypes.ReversalKind.RELEASE, 304, HOLDER_ACCOUNT);
        token.executeRegulatoryReversal(release);
        _assertEq(token.balanceOf(HOLDER_ACCOUNT), 70 ether, "released to the judged destination");

        // The receipt chains the policy evidence and then the identity evidence.
        bytes32 digest = keccak256(abi.encode(DOMAIN, address(token), block.chainid, release));
        _assertEq(
            token.receipt(release.reversalId).assessmentEvidence,
            keccak256(
                abi.encode(
                    keccak256(abi.encode(dependency.config(), digest)),
                    keccak256(abi.encode(aboutDestination.config(), digest))
                )
            ),
            "release evidence chains policy, then identity"
        );
    }

    /// @dev Destination shape: a nonzero destination on UNFREEZE or UNRESTRICT, or a RELEASE whose nonzero
    ///      destination is the custodian or the declared prior holder, is reason 6. The UNFREEZE and UNRESTRICT
    ///      rule belongs to the common rule; the RELEASE rule follows the current effect.
    function testReleaseDestinationShapeAndOrder() external {
        TrustKernelTypes.ActionRequest memory freeze = _request(TrustKernelTypes.ActionKind.FREEZE, 310, 1 ether);
        token.executeRegulatoryAction(freeze);
        _expectInvalid(
            abi.encodeCall(
                token.executeRegulatoryReversal,
                (_reversalTo(freeze.actionId, TrustKernelTypes.ReversalKind.UNFREEZE, 311, HOLDER_ACCOUNT))
            ),
            6,
            "UNFREEZE carries no destination"
        );
        _expectInvalid(
            abi.encodeCall(
                token.executeERC7943Reversal,
                (_reversalTo(freeze.actionId, TrustKernelTypes.ReversalKind.UNFREEZE, 312, HOLDER_ACCOUNT))
            ),
            6,
            "the exact-use route applies the same rule"
        );
        // The common rule precedes the lifecycle check: an unapplied action is not reached.
        _expectInvalid(
            abi.encodeCall(
                token.executeRegulatoryReversal,
                (_reversalTo(keccak256("UNAPPLIED"), TrustKernelTypes.ReversalKind.UNFREEZE, 313, HOLDER_ACCOUNT))
            ),
            6,
            "destination rule of UNFREEZE before the lifecycle"
        );
        TrustKernelTypes.ActionRequest memory restrict = _request(TrustKernelTypes.ActionKind.RESTRICT, 314, 0);
        restrict.subject = address(recovered);
        restrict.source = address(recovered);
        restrict.actionId = token.deriveActionId(restrict);
        token.executeRegulatoryAction(restrict);
        _expectInvalid(
            abi.encodeCall(
                token.executeRegulatoryReversal,
                (_reversalTo(restrict.actionId, TrustKernelTypes.ReversalKind.UNRESTRICT, 315, HOLDER_ACCOUNT))
            ),
            6,
            "UNRESTRICT carries no destination"
        );

        TrustKernelTypes.ActionRequest memory seize = _request(TrustKernelTypes.ActionKind.SEIZE, 316, 30 ether);
        token.executeRegulatoryAction(seize);
        _expectInvalid(
            abi.encodeCall(
                token.executeRegulatoryReversal,
                (_reversalTo(seize.actionId, TrustKernelTypes.ReversalKind.RELEASE, 317, address(custodian)))
            ),
            6,
            "a release destination is not the custodian"
        );
        _expectInvalid(
            abi.encodeCall(
                token.executeRegulatoryReversal,
                (_reversalTo(seize.actionId, TrustKernelTypes.ReversalKind.RELEASE, 318, address(this)))
            ),
            6,
            "a nonzero release destination is not the declared prior holder"
        );
        // The RELEASE rule follows the pairing: a RELEASE of the FREEZE reports the pairing first.
        _expectInvalid(
            abi.encodeCall(
                token.executeRegulatoryReversal,
                (_reversalTo(freeze.actionId, TrustKernelTypes.ReversalKind.RELEASE, 319, address(custodian)))
            ),
            7,
            "pairing before the destination rule"
        );
        _assertEq(token.balanceOf(address(custodian)), 30 ether, "every rejection is a stutter");

        TrustKernelTypes.ReversalRequest memory release =
            _reversalTo(seize.actionId, TrustKernelTypes.ReversalKind.RELEASE, 320, HOLDER_ACCOUNT);
        token.executeRegulatoryReversal(release);
        // The released case is terminal, and the terminal check precedes the destination rule.
        _expectSelector(
            abi.encodeCall(
                token.executeRegulatoryReversal,
                (_reversalTo(seize.actionId, TrustKernelTypes.ReversalKind.RELEASE, 321, address(custodian)))
            ),
            IERCTrustKernel.TrustTerminal.selector,
            "the terminal case before the destination rule"
        );
    }

    /// @dev Holder judgment: without a declaration of the IDENTITY dependency, a RELEASE with a nonzero
    ///      destination and every REKEY are reason 6, whatever the declaration's defect.
    function testReleaseDestinationAndRekeyNeedAHolderJudgingIdentity() external {
        // A dependency written for an earlier version has no judgesHolders().
        token = _deployIdentity(address(dependency));
        _registerIssuer();
        _assertRefusesHolderOperations("missing declaration");
        // A zero-destination RELEASE still applies: it is judged about the declared prior holder.
        TrustKernelTypes.ActionRequest memory seize = _request(TrustKernelTypes.ActionKind.SEIZE, 330, 5 ether);
        token.executeRegulatoryAction(seize);
        token.executeRegulatoryReversal(_reversal(seize.actionId, TrustKernelTypes.ReversalKind.RELEASE, 331));
        _assert(
            token.caseRecord(seize.caseId).phase == TrustKernelTypes.CasePhase.TERMINAL,
            "a release to the declared account applies"
        );
        // The custodian still holds the seizure of the refused release above.
        _assertEq(token.balanceOf(address(custodian)), 2 ether, "only this case's custody was returned");

        MockHolderJudgment.Declaration[4] memory defects = [
            MockHolderJudgment.Declaration.OTHER_VALUE,
            MockHolderJudgment.Declaration.REVERTS,
            MockHolderJudgment.Declaration.SHORT_RETURN,
            MockHolderJudgment.Declaration.LONG_RETURN
        ];
        for (uint256 i = 0; i < defects.length; ++i) {
            MockHolderJudgment defective = new MockHolderJudgment(keccak256(abi.encode("DEFECTIVE", i)));
            defective.setHolder(address(this), HOLDER);
            defective.setHolder(LOST_WALLET, HOLDER);
            defective.setHolder(NEW_WALLET, HOLDER);
            defective.setHolder(HOLDER_ACCOUNT, HOLDER);
            defective.setDeclaration(defects[i]);
            token = _deployIdentity(address(defective));
            _registerIssuer();
            _assertRefusesHolderOperations("defective declaration");
        }
    }

    /// @dev The declaration is read once, when the dependency is bound, and is part of the binding hash: only
    ///      an IDENTITY binding records it, a later change of the answer has no effect until a rebind, and the
    ///      rebind changes the root.
    function testHolderJudgmentIsReadAtBindAndBoundByTheRoot() external {
        vm.recordLogs();
        TrustToken fresh = new TrustToken(
            "ERC-TRUST Reference",
            "TRUST",
            18,
            address(this),
            address(this),
            INITIAL_SUPPLY,
            AUTHORITY_REF,
            address(this),
            address(judge),
            address(judge),
            address(judge),
            address(judge),
            SCHEMA
        );
        Vm.Log[] memory logs = vm.getRecordedLogs();
        uint256 seen;
        for (uint256 i = 0; i < logs.length; ++i) {
            if (logs[i].emitter != address(fresh) || logs[i].topics[0] != DEPENDENCY_CHANGED_TOPIC) continue;
            uint8 kind = uint8(uint256(logs[i].topics[1]));
            bool judgesHolders = kind == uint8(TrustKernelTypes.BindingKind.IDENTITY);
            _assertEq(
                logs[i].topics[3],
                keccak256(
                    abi.encode(
                        DOMAIN,
                        kind,
                        address(judge),
                        address(judge).codehash,
                        judge.config(),
                        SCHEMA,
                        judgesHolders,
                        uint64(1)
                    )
                ),
                "only the IDENTITY binding records the judgment"
            );
            seen += 1;
        }
        _assertEq(seen, 4, "four bindings");

        // A changed answer without a rebind changes nothing: the recorded declaration stays in force.
        TrustKernelTypes.ActionRequest memory seize = _request(TrustKernelTypes.ActionKind.SEIZE, 340, 9 ether);
        token.executeRegulatoryAction(seize);
        judge.setDeclaration(MockHolderJudgment.Declaration.OTHER_VALUE);
        _seed(LOST_WALLET, 1 ether);
        token.executeHoldingOperation(
            _holding(TrustKernelTypes.HoldingKind.REKEY, LOST_WALLET, NEW_WALLET, 1 ether, 345)
        );
        _assertEq(token.balanceOf(NEW_WALLET), 1 ether, "the recorded declaration still admits a replacement");
        (bytes32 rootBefore, uint64 epochBefore) = token.dependencyState();
        TrustKernelTypes.ReversalRequest memory prepared =
            _reversalTo(seize.actionId, TrustKernelTypes.ReversalKind.RELEASE, 341, HOLDER_ACCOUNT);

        // A rebind reads the new answer: the root and epoch change, the prepared request is stale, and the
        // release to another account is refused.
        token.rebindDependency(
            TrustKernelTypes.BindingKind.IDENTITY, address(judge), SCHEMA, keccak256("REBIND-341"), 341
        );
        (bytes32 rootAfter, uint64 epochAfter) = token.dependencyState();
        _assert(rootAfter != rootBefore && epochAfter == epochBefore + 1, "a changed declaration is a rebind");
        _expectInvalid(abi.encodeCall(token.executeRegulatoryReversal, (prepared)), 5, "prepared request is stale");
        _expectInvalid(
            abi.encodeCall(
                token.executeRegulatoryReversal,
                (_reversalTo(seize.actionId, TrustKernelTypes.ReversalKind.RELEASE, 342, HOLDER_ACCOUNT))
            ),
            6,
            "the rebound dependency no longer judges holders"
        );
        judge.setDeclaration(MockHolderJudgment.Declaration.TAG);
        token.rebindDependency(
            TrustKernelTypes.BindingKind.IDENTITY, address(judge), SCHEMA, keccak256("REBIND-343"), 343
        );
        token.executeRegulatoryReversal(
            _reversalTo(seize.actionId, TrustKernelTypes.ReversalKind.RELEASE, 344, HOLDER_ACCOUNT)
        );
        _assertEq(token.balanceOf(HOLDER_ACCOUNT), 9 ether, "released after the declaration is bound again");
    }

    /// @dev Same holder denied: an IDENTITY binding that judges the accounts to belong to different holders
    ///      denies with reason 101, and no key is consumed: the same request applies once the judgment holds.
    function testSameHolderDenialStopsReleaseAndRekeyAndConsumesNothing() external {
        TrustKernelTypes.ActionRequest memory seize = _request(TrustKernelTypes.ActionKind.SEIZE, 350, 12 ether);
        token.executeRegulatoryAction(seize);
        TrustKernelTypes.ReversalRequest memory release =
            _reversalTo(seize.actionId, TrustKernelTypes.ReversalKind.RELEASE, 351, STRANGER);
        _expectRejected(abi.encodeCall(token.executeRegulatoryReversal, (release)), 101, "release to another holder");
        _assertEq(token.balanceOf(address(custodian)), 12 ether, "custody unchanged");

        _seed(LOST_WALLET, 40 ether);
        TrustKernelTypes.HoldingRequest memory rekey =
            _holding(TrustKernelTypes.HoldingKind.REKEY, LOST_WALLET, STRANGER, 40 ether, 352);
        _expectRejected(abi.encodeCall(token.executeHoldingOperation, (rekey)), 101, "rekey to another holder");
        _assertEq(token.holdingReceiptHash(rekey.operationId), bytes32(0), "the identifier is not consumed");
        _assertEq(token.balanceOf(LOST_WALLET), 40 ether, "rekey stutter");

        judge.setHolder(STRANGER, HOLDER);
        token.executeRegulatoryReversal(release);
        token.executeHoldingOperation(rekey);
        _assertEq(token.balanceOf(STRANGER), 52 ether, "the same requests apply once judged the same holder");
    }

    /// @dev Requests outside canonical form: a dirty high word in the destination of a reversal is rejected by
    ///      decoding, whatever its kind, with the identifier derived over the dirty bytes.
    function testDirtyReversalDestinationIsRejectedByDecoding() external {
        TrustKernelTypes.ActionRequest memory seize = _request(TrustKernelTypes.ActionKind.SEIZE, 360, 3 ether);
        token.executeRegulatoryAction(seize);
        TrustKernelTypes.ReversalRequest memory release =
            _reversal(seize.actionId, TrustKernelTypes.ReversalKind.RELEASE, 361);
        bytes memory dirty = abi.encodeCall(token.executeRegulatoryReversal, (release));
        dirty[4 + 32 * 4] = 0x01;
        _setWord(dirty, 1, _rawId(dirty, 13, bytes32(0)));
        _expectGenericRevert(dirty, "dirty RELEASE destination");

        TrustKernelTypes.ActionRequest memory freeze = _request(TrustKernelTypes.ActionKind.FREEZE, 362, 1 ether);
        token.executeRegulatoryAction(freeze);
        bytes memory dirtyUnfreeze = abi.encodeCall(
            token.executeRegulatoryReversal, (_reversal(freeze.actionId, TrustKernelTypes.ReversalKind.UNFREEZE, 363))
        );
        dirtyUnfreeze[4 + 32 * 4] = 0x01;
        _setWord(dirtyUnfreeze, 1, _rawId(dirtyUnfreeze, 13, bytes32(0)));
        _expectGenericRevert(dirtyUnfreeze, "dirty UNFREEZE destination");
        _expectGenericRevert(
            bytes.concat(abi.encodeCall(token.executeRegulatoryReversal, (release)), bytes32(uint256(1))),
            "trailing reversal calldata"
        );
        token.executeRegulatoryReversal(release);
    }

    // ------------------------------------------------------------------
    // Typed holding operations: effects and receipts
    // ------------------------------------------------------------------

    /// @dev Holding receipt consistency: the return value, holdingReceiptHash(operationId), and the event's
    ///      receiptHash are equal, and the hash and the state commitment recompute from the event's fields.
    function testIssueRedeemAndRekeyApplyWithConsistentReceipts() external {
        uint256 supply = token.totalSupply();

        TrustKernelTypes.HoldingRequest memory issue =
            _holding(TrustKernelTypes.HoldingKind.ISSUE, address(buyer), address(0), 1_000 ether, 400);
        TrustKernelTypes.HoldingReceipt memory issued = _applyAndCheck(issue);
        _assertEq(token.balanceOf(address(buyer)), 1_000 ether, "issue credits the account");
        _assertEq(token.totalSupply(), supply + 1_000 ether, "issue adds to the supply");
        _assertEq(issued.amount, 1_000 ether, "issue receipt amount");
        _assertEq(issued.accountBalanceBefore, 0, "issue balance before");
        _assertEq(issued.accountBalanceAfter, 1_000 ether, "issue balance after");
        _assertEq(issued.counterpartyBalanceBefore, 0, "a zero counterparty has no balance");
        _assertEq(issued.counterpartyBalanceAfter, 0, "a zero counterparty has no balance after");
        _assertEq(issued.totalSupplyBefore, supply, "supply before");
        _assertEq(issued.totalSupplyAfter, supply + 1_000 ether, "supply after");
        bytes32 issueDigest = _holdingDigest(issue);
        _assertEq(
            issued.assessmentEvidence,
            keccak256(
                abi.encode(
                    keccak256(abi.encode(dependency.config(), issueDigest)),
                    keccak256(abi.encode(judge.config(), issueDigest))
                )
            ),
            "issue evidence chains policy, then identity"
        );

        uint256 ownBalance = token.balanceOf(address(this));
        TrustKernelTypes.HoldingRequest memory redeem =
            _holding(TrustKernelTypes.HoldingKind.REDEEM, address(this), address(0), 250 ether, 401);
        TrustKernelTypes.HoldingReceipt memory redeemed = _applyAndCheck(redeem);
        _assertEq(token.balanceOf(address(this)), ownBalance - 250 ether, "redeem debits the account");
        _assertEq(token.totalSupply(), supply + 750 ether, "redeem removes from the supply");
        _assertEq(redeemed.assessmentEvidence, bytes32(0), "a redemption consults no binding");

        _seed(LOST_WALLET, 300 ether);
        TrustKernelTypes.HoldingRequest memory rekey =
            _holding(TrustKernelTypes.HoldingKind.REKEY, LOST_WALLET, NEW_WALLET, 300 ether, 402);
        TrustKernelTypes.HoldingReceipt memory rekeyed = _applyAndCheck(rekey);
        _assertEq(token.balanceOf(LOST_WALLET), 0, "rekey empties the old wallet");
        _assertEq(token.balanceOf(NEW_WALLET), 300 ether, "rekey credits the new wallet");
        _assertEq(token.totalSupply(), supply + 750 ether, "rekey keeps the supply");
        _assertEq(rekeyed.counterpartyBalanceAfter, 300 ether, "rekey counterparty after");
        _assertEq(
            rekeyed.assessmentEvidence,
            keccak256(abi.encode(judge.config(), _holdingDigest(rekey))),
            "rekey evidence is the identity evidence"
        );
        _assertEq(
            token.balanceOf(address(this)) + token.balanceOf(address(buyer)) + token.balanceOf(NEW_WALLET),
            token.totalSupply(),
            "balances sum to the supply"
        );
    }

    /// @dev The consultations: ISSUE asks POLICY and then IDENTITY about the credited account with 0x40, REKEY
    ///      asks IDENTITY about the two wallets with 0x42 and the balance it moves, and REDEEM asks no binding.
    function testHoldingConsultationArguments() external {
        MockExpectedConsultationDependency policyAboutIssue = new MockExpectedConsultationDependency(
            keccak256("POLICY-ISSUE"), ISSUE_CODE, address(buyer), address(buyer), 7 ether
        );
        MockExpectedHolderJudgment identityAboutIssue = new MockExpectedHolderJudgment(
            keccak256("IDENTITY-ISSUE"), ISSUE_CODE, address(buyer), address(buyer), 7 ether
        );
        token = _deployDependencies(address(policyAboutIssue), address(identityAboutIssue));
        _registerIssuer();
        token.executeHoldingOperation(
            _holding(TrustKernelTypes.HoldingKind.ISSUE, address(buyer), address(0), 7 ether, 410)
        );
        _assertEq(token.balanceOf(address(buyer)), 7 ether, "the issue was judged as expected");
        _expectRejected(
            abi.encodeCall(
                token.executeHoldingOperation,
                (_holding(TrustKernelTypes.HoldingKind.ISSUE, address(buyer), address(0), 8 ether, 411))
            ),
            100,
            "policy is asked first, about the amount issued"
        );

        // The REKEY consultation carries the balance at execution, which exceeds the request's least amount.
        _seed(LOST_WALLET, 50 ether);
        MockExpectedHolderJudgment identityAboutRekey =
            new MockExpectedHolderJudgment(keccak256("IDENTITY-REKEY"), REKEY_CODE, LOST_WALLET, NEW_WALLET, 50 ether);
        MockExpectedHolderJudgment identityAboutRequestAmount = new MockExpectedHolderJudgment(
            keccak256("IDENTITY-REKEY-AMOUNT"), REKEY_CODE, LOST_WALLET, NEW_WALLET, 20 ether
        );
        token.rebindDependency(
            TrustKernelTypes.BindingKind.IDENTITY,
            address(identityAboutRequestAmount),
            SCHEMA,
            keccak256("REBIND-412"),
            412
        );
        _expectRejected(
            abi.encodeCall(
                token.executeHoldingOperation,
                (_holding(TrustKernelTypes.HoldingKind.REKEY, LOST_WALLET, NEW_WALLET, 20 ether, 413))
            ),
            101,
            "the rekey is judged about the balance it moves"
        );
        token.rebindDependency(
            TrustKernelTypes.BindingKind.IDENTITY, address(identityAboutRekey), SCHEMA, keccak256("REBIND-414"), 414
        );
        token.executeHoldingOperation(
            _holding(TrustKernelTypes.HoldingKind.REKEY, LOST_WALLET, NEW_WALLET, 20 ether, 415)
        );
        _assertEq(token.balanceOf(NEW_WALLET), 50 ether, "the whole balance moved");

        // A redemption consults no binding: failing dependencies do not stop a maturity.
        MockBoundDependency failing =
            new MockBoundDependency(MockBoundDependency.Mode.REVERTING, keccak256("FAILING-AT-MATURITY"));
        token = _deployDependencies(address(failing), address(failing));
        _registerIssuer();
        TrustKernelTypes.HoldingRequest memory redeem =
            _holding(TrustKernelTypes.HoldingKind.REDEEM, address(this), address(0), 3 ether, 416);
        token.executeHoldingOperation(redeem);
        _assertEq(token.totalSupply(), INITIAL_SUPPLY - 3 ether, "redeemed with failing dependencies");
        (bool ok,) = _call(
            abi.encodeCall(
                token.executeHoldingOperation,
                (_holding(TrustKernelTypes.HoldingKind.ISSUE, address(this), address(0), 3 ether, 417))
            )
        );
        _assert(!ok, "an issue consults the failing policy and fails closed");
    }

    /// @dev Issue eligibility: a POLICY or IDENTITY denial of an ISSUE is reason 100 or 101 and consumes nothing.
    function testIssueEligibilityDenialConsumesNothing() external {
        judge.setRejects(ISSUE_CODE, true);
        TrustKernelTypes.HoldingRequest memory issue =
            _holding(TrustKernelTypes.HoldingKind.ISSUE, address(buyer), address(0), 5 ether, 420);
        vm.recordLogs();
        _expectRejected(abi.encodeCall(token.executeHoldingOperation, (issue)), 101, "identity denies the issue");
        _assertEq(vm.getRecordedLogs().length, 0, "a denied issue emits nothing");
        _assertEq(token.totalSupply(), INITIAL_SUPPLY, "no supply change");
        _assertEq(token.holdingReceiptHash(issue.operationId), bytes32(0), "identifier not consumed");
        judge.setRejects(ISSUE_CODE, false);
        token.executeHoldingOperation(issue);
        _assertEq(token.balanceOf(address(buyer)), 5 ether, "the same request applies, its nonce was not consumed");

        MockBoundDependency denying =
            new MockBoundDependency(MockBoundDependency.Mode.REJECTED, keccak256("POLICY-DENIES-ISSUE"));
        token = _deployDependencies(address(denying), address(judge));
        _registerIssuer();
        judge.setRejects(ISSUE_CODE, true);
        _expectRejected(
            abi.encodeCall(
                token.executeHoldingOperation,
                (_holding(TrustKernelTypes.HoldingKind.ISSUE, address(buyer), address(0), 5 ether, 421))
            ),
            100,
            "policy is consulted before identity"
        );
    }

    // ------------------------------------------------------------------
    // Typed holding operations: authority and replay
    // ------------------------------------------------------------------

    /// @dev Issuer authority: only the account registered for the request's issuer authorityRef may submit a
    ///      holding request, a registered command authority included; the issuer register gives no command right.
    function testIssuerRegisterIsSeparateFromTheCommandRegister() external {
        // A command authority reference has no issuer registration: epoch 0 and no account.
        TrustKernelTypes.HoldingRequest memory byCommandRef =
            _holding(TrustKernelTypes.HoldingKind.ISSUE, address(buyer), address(0), 1 ether, 430);
        byCommandRef.authorityRef = AUTHORITY_REF;
        byCommandRef.authorityEpoch = 0;
        byCommandRef = _rederive(byCommandRef);
        _expectSelector(
            abi.encodeCall(token.executeHoldingOperation, (byCommandRef)),
            IERCTrustKernel.TrustUnauthorized.selector,
            "a command authority is not an issuer authority"
        );
        byCommandRef.authorityEpoch = 1;
        byCommandRef = _rederive(byCommandRef);
        _expectInvalid(
            abi.encodeCall(token.executeHoldingOperation, (byCommandRef)), 4, "the epoch is checked before the account"
        );

        // Another caller under a registered issuer reference.
        TrustKernelTypes.HoldingRequest memory issue =
            _holding(TrustKernelTypes.HoldingKind.ISSUE, address(buyer), address(0), 1 ether, 431);
        vm.prank(address(buyer));
        (bool ok, bytes memory result) = address(token).call(abi.encodeCall(token.executeHoldingOperation, (issue)));
        _assert(!ok && _selector(result) == IERCTrustKernel.TrustUnauthorized.selector, "unregistered caller");

        // The issuer register gives no right to submit a typed command.
        bytes32 issuerOnlyRef = keccak256("ISSUER-ONLY");
        token.configureIssuerAuthority(issuerOnlyRef, address(buyer), true, keccak256("ISSUER-ONLY"), 432);
        TrustKernelTypes.ActionRequest memory freeze = _request(TrustKernelTypes.ActionKind.FREEZE, 432, 1 ether);
        freeze.authorityRef = issuerOnlyRef;
        freeze.authorityEpoch = 0;
        freeze.actionId = token.deriveActionId(freeze);
        vm.prank(address(buyer));
        (ok, result) = address(token).call(abi.encodeCall(token.executeRegulatoryAction, (freeze)));
        _assert(!ok && _selector(result) == IERCTrustKernel.TrustUnauthorized.selector, "issuer cannot command");

        // Rotation makes a prepared request stale; an inactive issuer authority cannot submit.
        vm.recordLogs();
        token.configureIssuerAuthority(ISSUER_REF, address(this), false, keccak256("DEACTIVATE-ISSUER"), 433);
        Vm.Log[] memory logs = vm.getRecordedLogs();
        _assertEq(logs[0].topics[0], ISSUER_CHANGED_TOPIC, "issuer change event");
        _assertEq(logs[0].topics[1], ISSUER_REF, "event reference");
        (uint64 epoch, bool active) = abi.decode(logs[0].data, (uint64, bool));
        _assertEq(epoch, 2, "the epoch advances on every change");
        _assert(!active, "deactivated");
        _expectInvalid(abi.encodeCall(token.executeHoldingOperation, (issue)), 4, "stale after rotation");
        issue.authorityEpoch = 2;
        issue = _rederive(issue);
        _expectSelector(
            abi.encodeCall(token.executeHoldingOperation, (issue)),
            IERCTrustKernel.TrustUnauthorized.selector,
            "an inactive issuer authority cannot submit"
        );

        // Governance of the register: one authorization, a nonzero account, the governor only.
        _expectSelector(
            abi.encodeCall(
                token.configureIssuerAuthority, (ISSUER_REF, address(this), true, keccak256("DEACTIVATE-ISSUER"), 434)
            ),
            IERCTrustKernel.TrustReplay.selector,
            "a governance authorization is consumed once"
        );
        _expectSelector(
            abi.encodeCall(token.configureIssuerAuthority, (ISSUER_REF, address(0), true, keccak256("ZERO"), 435)),
            TrustZeroAddress.selector,
            "a zero issuer account"
        );
        vm.prank(address(buyer));
        (ok, result) = address(token)
            .call(
                abi.encodeCall(token.configureIssuerAuthority, (ISSUER_REF, address(buyer), true, keccak256("X"), 436))
            );
        _assert(!ok && _selector(result) == IERCTrustKernel.TrustUnauthorized.selector, "governor only");
    }

    /// @dev Holding replay: an applied request again is TrustReplay(operationId), a reused holding nonce under
    ///      the same issuer epoch is TrustReplay(holdingNonceKey), and holding nonces and command nonces are apart.
    function testHoldingReplayKeysAndNonceSeparation() external {
        TrustKernelTypes.HoldingRequest memory issue =
            _holding(TrustKernelTypes.HoldingKind.ISSUE, address(buyer), address(0), 2 ether, 440);
        token.executeHoldingOperation(issue);
        _expectReplay(abi.encodeCall(token.executeHoldingOperation, (issue)), issue.operationId, "identifier replay");
        TrustKernelTypes.HoldingRequest memory sameNonce =
            _holding(TrustKernelTypes.HoldingKind.ISSUE, address(buyer), address(0), 3 ether, 440);
        _expectReplay(
            abi.encodeCall(token.executeHoldingOperation, (sameNonce)),
            keccak256(abi.encode(DOMAIN, TrustKernelTypes.HOLDING_NONCE_TAG, ISSUER_REF, uint64(1), uint256(440))),
            "holding nonce replay"
        );
        _assertEq(token.balanceOf(address(buyer)), 2 ether, "applied once");

        // The same reference, epoch, and nonce in both registers: neither consumes the other, in either order.
        token.configureIssuerAuthority(AUTHORITY_REF, address(this), true, keccak256("SHARED-REF"), 441);
        token.executeRegulatoryAction(_request(TrustKernelTypes.ActionKind.FREEZE, 442, 1 ether));
        TrustKernelTypes.HoldingRequest memory afterCommand =
            _holding(TrustKernelTypes.HoldingKind.ISSUE, address(buyer), address(0), 1 ether, 442);
        afterCommand.authorityRef = AUTHORITY_REF;
        token.executeHoldingOperation(_rederive(afterCommand));
        _assertEq(token.balanceOf(address(buyer)), 3 ether, "a used command nonce does not consume the holding nonce");
        TrustKernelTypes.HoldingRequest memory beforeCommand =
            _holding(TrustKernelTypes.HoldingKind.ISSUE, address(buyer), address(0), 1 ether, 443);
        beforeCommand.authorityRef = AUTHORITY_REF;
        token.executeHoldingOperation(_rederive(beforeCommand));
        token.executeRegulatoryAction(_request(TrustKernelTypes.ActionKind.CONFISCATE, 443, 1 ether));
        _assertEq(token.balanceOf(address(buyer)), 5 ether, "a used holding nonce does not consume the command nonce");
    }

    /// @dev The holding validation order reports the first failure: domain, identifier, replay, window,
    ///      issuer epoch, issuer account, dependency pair, holding nonce, field and role rules, state rules.
    function testHoldingValidationOrder() external {
        TrustKernelTypes.HoldingRequest memory base =
            _holding(TrustKernelTypes.HoldingKind.ISSUE, address(buyer), address(0), 1 ether, 450);

        TrustKernelTypes.HoldingRequest memory request = _copy(base);
        request.domain = keccak256("OTHER-DOMAIN");
        request.amount = 0;
        _expectInvalid(abi.encodeCall(token.executeHoldingOperation, (request)), 1, "domain first");

        request = _copy(base);
        request.amount = 0;
        _expectInvalid(abi.encodeCall(token.executeHoldingOperation, (request)), 2, "identifier before the fields");

        token.executeHoldingOperation(base);
        request = _copy(base);
        _expectReplay(
            abi.encodeCall(token.executeHoldingOperation, (request)), base.operationId, "replay before anything later"
        );

        request = _holding(TrustKernelTypes.HoldingKind.ISSUE, address(buyer), address(0), 1 ether, 451);
        request.validBefore = uint48(block.timestamp - 1);
        request.authorityEpoch = 7;
        request = _rederive(request);
        _expectInvalid(abi.encodeCall(token.executeHoldingOperation, (request)), 3, "window before the epoch");

        request = _holding(TrustKernelTypes.HoldingKind.ISSUE, address(buyer), address(0), 1 ether, 452);
        request.authorityEpoch = 7;
        request.dependencyEpoch = 9;
        request = _rederive(request);
        _expectInvalid(abi.encodeCall(token.executeHoldingOperation, (request)), 4, "epoch before the pair");

        request = _holding(TrustKernelTypes.HoldingKind.ISSUE, address(buyer), address(0), 1 ether, 453);
        request.dependencyEpoch = 9;
        request = _rederive(request);
        vm.prank(address(buyer));
        (bool ok, bytes memory result) = address(token).call(abi.encodeCall(token.executeHoldingOperation, (request)));
        _assert(!ok && _selector(result) == IERCTrustKernel.TrustUnauthorized.selector, "account before the pair");
        _expectInvalid(abi.encodeCall(token.executeHoldingOperation, (request)), 5, "pair before the nonce");

        request = _holding(TrustKernelTypes.HoldingKind.ISSUE, address(buyer), address(0), 0, 450);
        _expectReplay(
            abi.encodeCall(token.executeHoldingOperation, (request)),
            keccak256(abi.encode(DOMAIN, TrustKernelTypes.HOLDING_NONCE_TAG, ISSUER_REF, uint64(1), uint256(450))),
            "nonce before the fields"
        );

        _restrict(address(buyer), 454);
        request = _holding(TrustKernelTypes.HoldingKind.ISSUE, address(buyer), address(0), 0, 455);
        _expectInvalid(abi.encodeCall(token.executeHoldingOperation, (request)), 6, "fields before the state");
        request = _holding(TrustKernelTypes.HoldingKind.ISSUE, address(buyer), address(0), 1 ether, 456);
        _expectInvalid(abi.encodeCall(token.executeHoldingOperation, (request)), 14, "state rule");
    }

    // ------------------------------------------------------------------
    // Typed holding operations: field, role, state, and amount rules
    // ------------------------------------------------------------------

    /// @dev Holding role and the field rules: reason 6.
    function testHoldingFieldAndRoleRules() external {
        TrustKernelTypes.HoldingRequest memory request =
            _holding(TrustKernelTypes.HoldingKind.ISSUE, address(buyer), address(0), 1 ether, 460);
        request.referenceCommitment = bytes32(0);
        _expectHoldingInvalid(_rederive(request), 6, "a reference commitment is required");
        _expectHoldingInvalid(
            _holding(TrustKernelTypes.HoldingKind.ISSUE, address(0), address(0), 1 ether, 461), 6, "account zero"
        );
        _expectHoldingInvalid(
            _holding(TrustKernelTypes.HoldingKind.ISSUE, address(buyer), address(0), 0, 462), 6, "amount zero"
        );
        _expectHoldingInvalid(
            _holding(TrustKernelTypes.HoldingKind.ISSUE, address(buyer), NEW_WALLET, 1 ether, 463),
            6,
            "an issue has no counterparty"
        );
        _expectHoldingInvalid(
            _holding(TrustKernelTypes.HoldingKind.REDEEM, address(this), NEW_WALLET, 1 ether, 464),
            6,
            "a redemption has no counterparty"
        );

        _seed(LOST_WALLET, 10 ether);
        _expectHoldingInvalid(
            _holding(TrustKernelTypes.HoldingKind.REKEY, LOST_WALLET, address(0), 1 ether, 465),
            6,
            "a replacement names the new wallet"
        );
        _expectHoldingInvalid(
            _holding(TrustKernelTypes.HoldingKind.REKEY, LOST_WALLET, LOST_WALLET, 1 ether, 466),
            6,
            "not to the same wallet"
        );
        _seed(address(token), 1 ether);
        _expectHoldingInvalid(
            _holding(TrustKernelTypes.HoldingKind.REKEY, address(token), NEW_WALLET, 1 ether, 467),
            6,
            "not from the endpoint"
        );
        _expectHoldingInvalid(
            _holding(TrustKernelTypes.HoldingKind.REKEY, LOST_WALLET, address(token), 1 ether, 468),
            6,
            "not to the endpoint"
        );
        // The custodian of an active custody record: an account with custody backing. Natively this role rule
        // also covers the state rule on the old wallet's custody backing, and it is reported first.
        token.executeRegulatoryAction(_request(TrustKernelTypes.ActionKind.SEIZE, 469, 4 ether));
        judge.setHolder(address(custodian), HOLDER);
        _expectHoldingInvalid(
            _holding(TrustKernelTypes.HoldingKind.REKEY, address(custodian), NEW_WALLET, 1 ether, 470),
            6,
            "not from a custodian"
        );
        _expectHoldingInvalid(
            _holding(TrustKernelTypes.HoldingKind.REKEY, LOST_WALLET, address(custodian), 1 ether, 471),
            6,
            "not to a custodian"
        );
        _assertEq(token.balanceOf(LOST_WALLET), 10 ether, "every rejection is a stutter");
        token.executeHoldingOperation(
            _holding(TrustKernelTypes.HoldingKind.REKEY, LOST_WALLET, NEW_WALLET, 10 ether, 472)
        );
    }

    /// @dev Holding target: reason 14 for a restricted ISSUE or REDEEM account, and for a REKEY from or to a
    ///      wallet with a restriction, a frozen target, or a live overlay head.
    function testHoldingTargetRules() external {
        _restrict(address(buyer), 480);
        _expectHoldingInvalid(
            _holding(TrustKernelTypes.HoldingKind.ISSUE, address(buyer), address(0), 1 ether, 481),
            14,
            "no issue to a restricted account"
        );
        _restrict(address(this), 482);
        _expectHoldingInvalid(
            _holding(TrustKernelTypes.HoldingKind.REDEEM, address(this), address(0), 1 ether, 483),
            14,
            "no redemption from a restricted account"
        );

        _seed2(LOST_WALLET, 20 ether);
        bytes32 lostFreeze = _freeze(LOST_WALLET, 5 ether, 484);
        TrustKernelTypes.HoldingRequest memory rekey =
            _holding(TrustKernelTypes.HoldingKind.REKEY, LOST_WALLET, NEW_WALLET, 20 ether, 485);
        _expectHoldingInvalid(rekey, 14, "no replacement of a frozen wallet");
        _unfreeze(lostFreeze, 486);
        bytes32 lostRestrict = _restrict(LOST_WALLET, 487);
        _expectHoldingInvalid(rekey, 14, "no replacement of a restricted wallet");
        _unrestrict(lostRestrict, 488);

        bytes32 newFreeze = _freeze(NEW_WALLET, 1 ether, 489);
        _expectHoldingInvalid(rekey, 14, "no replacement into a frozen wallet");
        _unfreeze(newFreeze, 490);
        bytes32 newRestrict = _restrict(NEW_WALLET, 491);
        _expectHoldingInvalid(rekey, 14, "no replacement into a restricted wallet");
        _unrestrict(newRestrict, 492);

        token.executeHoldingOperation(rekey);
        _assertEq(token.balanceOf(NEW_WALLET), 20 ether, "the same request applies once both wallets are clear");
    }

    /// @dev Holding amount: reason 15 for a REDEEM above the ordinary capacity, an ISSUE beyond the uint256
    ///      supply, and a REKEY whose wallet holds less than its amount.
    function testHoldingAmountRules() external {
        _freeze(address(this), 100 ether, 500);
        uint256 capacity = token.balanceOf(address(this)) - 100 ether;
        _expectHoldingInvalid(
            _holding(TrustKernelTypes.HoldingKind.REDEEM, address(this), address(0), capacity + 1, 501),
            15,
            "a redemption stops at the ordinary capacity"
        );
        token.executeHoldingOperation(
            _holding(TrustKernelTypes.HoldingKind.REDEEM, address(this), address(0), capacity, 502)
        );
        _assertEq(token.balanceOf(address(this)), 100 ether, "the frozen part remains");

        token.executeRegulatoryAction(_request(TrustKernelTypes.ActionKind.SEIZE, 503, 30 ether));
        judge.setHolder(address(custodian), HOLDER);
        _expectHoldingInvalid(
            _holding(TrustKernelTypes.HoldingKind.REDEEM, address(custodian), address(0), 1, 504),
            15,
            "custody backing is not redeemable"
        );

        _expectHoldingInvalid(
            _holding(TrustKernelTypes.HoldingKind.REKEY, LOST_WALLET, NEW_WALLET, 1, 505),
            15,
            "an empty wallet is not replaced"
        );
        _seed2(LOST_WALLET, 5 ether);
        _expectHoldingInvalid(
            _holding(TrustKernelTypes.HoldingKind.REKEY, LOST_WALLET, NEW_WALLET, 5 ether + 1, 506),
            15,
            "the wallet holds less than the request amount"
        );

        uint256 room = type(uint256).max - token.totalSupply();
        _expectHoldingInvalid(
            _holding(TrustKernelTypes.HoldingKind.ISSUE, address(buyer), address(0), room + 1, 507),
            15,
            "an issue does not overflow the supply"
        );
        token.executeHoldingOperation(
            _holding(TrustKernelTypes.HoldingKind.ISSUE, address(buyer), address(0), room, 508)
        );
        _assertEq(token.totalSupply(), type(uint256).max, "the supply reaches the uint256 limit");
        _expectHoldingInvalid(
            _holding(TrustKernelTypes.HoldingKind.ISSUE, address(buyer), address(0), 1, 509),
            15,
            "no issue beyond the limit"
        );
    }

    /// @dev Whole-balance replacement: tokens sent to the old wallet after the request was prepared move too,
    ///      and the receipt amount is the balance at execution.
    function testRekeyMovesTheWholeBalanceAtExecution() external {
        _seed(LOST_WALLET, 100 ether);
        TrustKernelTypes.HoldingRequest memory rekey =
            _holding(TrustKernelTypes.HoldingKind.REKEY, LOST_WALLET, NEW_WALLET, 100 ether, 510);
        _seed(LOST_WALLET, 7 ether);
        TrustKernelTypes.HoldingReceipt memory receiptFields = _applyAndCheck(rekey);
        _assertEq(receiptFields.amount, 107 ether, "the receipt amount is the balance at execution");
        _assertEq(token.balanceOf(NEW_WALLET), 107 ether, "the whole balance moved");
        _assertEq(token.balanceOf(LOST_WALLET), 0, "the old wallet is empty");
    }

    // ------------------------------------------------------------------
    // Wallet replacement and regulatory state
    // ------------------------------------------------------------------

    /// @dev Wallet replacement then release: a REKEY from the declared prior holder of an open custody case,
    ///      then a RELEASE of that case to the new wallet; both apply and the seized amount reaches it.
    function testWalletReplacementThenRelease() external {
        _seed(LOST_WALLET, 200 ether);
        TrustKernelTypes.ActionRequest memory seize = _seizeFrom(LOST_WALLET, 50 ether, 520);
        token.executeHoldingOperation(
            _holding(TrustKernelTypes.HoldingKind.REKEY, LOST_WALLET, NEW_WALLET, 150 ether, 521)
        );
        _assertEq(token.balanceOf(NEW_WALLET), 150 ether, "the unencumbered balance moved");
        TrustKernelTypes.CaseRecord memory open = token.caseRecord(seize.caseId);
        _assert(open.phase == TrustKernelTypes.CasePhase.OPEN, "the custody case stays open");
        _assertEq(token.actionRecord(seize.actionId).subject, LOST_WALLET, "the case keeps naming the old wallet");

        TrustKernelTypes.ReversalRequest memory release =
            _reversalTo(seize.actionId, TrustKernelTypes.ReversalKind.RELEASE, 522, NEW_WALLET);
        token.executeRegulatoryReversal(release);
        _assertEq(token.balanceOf(NEW_WALLET), 200 ether, "the seized amount reaches the new wallet");
        _assertEq(token.balanceOf(LOST_WALLET), 0, "the old wallet stays empty");
        TrustKernelTypes.Receipt memory r = token.receipt(release.reversalId);
        _assertEq(r.subject, LOST_WALLET, "the receipt subject is the declared prior holder");
        _assertEq(r.destination, NEW_WALLET, "the receipt destination is the new wallet");
    }

    /// @dev A holder-judging dependency must keep judging a replaced wallet as its holder's: one that forgets it
    ///      blocks the release to the new wallet, and the custody remains.
    function testForgettingTheReplacedWalletBlocksTheRelease() external {
        _seed(LOST_WALLET, 60 ether);
        TrustKernelTypes.ActionRequest memory seize = _seizeFrom(LOST_WALLET, 20 ether, 530);
        token.executeHoldingOperation(
            _holding(TrustKernelTypes.HoldingKind.REKEY, LOST_WALLET, NEW_WALLET, 40 ether, 531)
        );
        judge.setHolder(LOST_WALLET, 0);
        _expectRejected(
            abi.encodeCall(
                token.executeRegulatoryReversal,
                (_reversalTo(seize.actionId, TrustKernelTypes.ReversalKind.RELEASE, 532, NEW_WALLET))
            ),
            101,
            "a forgotten wallet is no longer judged the holder's"
        );
        _assertEq(token.balanceOf(address(custodian)), 20 ether, "the custody remains");
    }

    /// @dev Encumbered wallet replacement: one contract account registered in both registers sends UNFREEZE of
    ///      the old wallet's live head, a REKEY, and a FREEZE of the new wallet to the same target in one
    ///      transaction; all three apply, the new wallet carries the target in a new case, and the old wallet none.
    function testEncumberedWalletReplacementInOneTransaction() external {
        _seed(LOST_WALLET, 300 ether);
        bytes32 heldFreeze = _freeze(LOST_WALLET, 120 ether, 540);
        _expectHoldingInvalid(
            _holding(TrustKernelTypes.HoldingKind.REKEY, LOST_WALLET, NEW_WALLET, 300 ether, 541),
            14,
            "a frozen wallet is not replaced alone"
        );

        MockAuthorityBatcher batcher = new MockAuthorityBatcher();
        bytes32 batchCommandRef = keccak256("BATCH-COMMAND");
        bytes32 batchIssuerRef = keccak256("BATCH-ISSUER");
        token.configureAuthority(batchCommandRef, address(batcher), true, keccak256("BATCH-COMMAND"), 542);
        token.configureIssuerAuthority(batchIssuerRef, address(batcher), true, keccak256("BATCH-ISSUER"), 543);

        TrustKernelTypes.ReversalRequest memory unfreeze =
            _reversal(heldFreeze, TrustKernelTypes.ReversalKind.UNFREEZE, 544);
        unfreeze.authorityRef = batchCommandRef;
        unfreeze.reversalId = bytes32(0);
        unfreeze.reversalId = token.deriveReversalId(unfreeze);
        TrustKernelTypes.HoldingRequest memory rekey =
            _holding(TrustKernelTypes.HoldingKind.REKEY, LOST_WALLET, NEW_WALLET, 300 ether, 545);
        rekey.authorityRef = batchIssuerRef;
        rekey = _rederive(rekey);
        TrustKernelTypes.ActionRequest memory refreeze = _request(TrustKernelTypes.ActionKind.FREEZE, 546, 120 ether);
        refreeze.subject = NEW_WALLET;
        refreeze.source = NEW_WALLET;
        refreeze.authorityRef = batchCommandRef;
        refreeze.actionId = token.deriveActionId(refreeze);

        bytes[] memory calls = new bytes[](3);
        calls[0] = abi.encodeCall(token.executeRegulatoryReversal, (unfreeze));
        calls[1] = abi.encodeCall(token.executeHoldingOperation, (rekey));
        calls[2] = abi.encodeCall(token.executeRegulatoryAction, (refreeze));
        batcher.run(address(token), calls);

        _assertEq(token.balanceOf(NEW_WALLET), 300 ether, "the balance moved");
        _assertEq(token.balanceOf(LOST_WALLET), 0, "the old wallet is empty");
        _assertEq(token.getFrozenTokens(NEW_WALLET), 120 ether, "the new wallet carries the target");
        _assertEq(token.getFrozenTokens(LOST_WALLET), 0, "the old wallet carries none");
        TrustKernelTypes.CaseRecord memory oldCase = token.caseRecord(token.actionRecord(heldFreeze).caseId);
        TrustKernelTypes.CaseRecord memory newCase = token.caseRecord(refreeze.caseId);
        _assert(oldCase.phase == TrustKernelTypes.CasePhase.TERMINAL, "the lifted case closes");
        _assert(
            newCase.phase == TrustKernelTypes.CasePhase.OPEN && newCase.headActionId == refreeze.actionId,
            "the effect imposed again opens a new case"
        );
    }

    /// @dev The same procedure for a restriction, and the batch is all or nothing: when the last step fails,
    ///      the lift and the replacement roll back with it.
    function testRestrictedWalletReplacementIsAllOrNothing() external {
        _seed(LOST_WALLET, 80 ether);
        bytes32 heldRestrict = _restrict(LOST_WALLET, 550);
        MockAuthorityBatcher batcher = new MockAuthorityBatcher();
        bytes32 batchCommandRef = keccak256("BATCH-COMMAND-R");
        bytes32 batchIssuerRef = keccak256("BATCH-ISSUER-R");
        token.configureAuthority(batchCommandRef, address(batcher), true, keccak256("BATCH-COMMAND-R"), 551);
        token.configureIssuerAuthority(batchIssuerRef, address(batcher), true, keccak256("BATCH-ISSUER-R"), 552);

        TrustKernelTypes.ReversalRequest memory unrestrict =
            _reversal(heldRestrict, TrustKernelTypes.ReversalKind.UNRESTRICT, 553);
        unrestrict.authorityRef = batchCommandRef;
        unrestrict.reversalId = bytes32(0);
        unrestrict.reversalId = token.deriveReversalId(unrestrict);
        TrustKernelTypes.HoldingRequest memory rekey =
            _holding(TrustKernelTypes.HoldingKind.REKEY, LOST_WALLET, NEW_WALLET, 80 ether, 554);
        rekey.authorityRef = batchIssuerRef;
        rekey = _rederive(rekey);
        TrustKernelTypes.ActionRequest memory restrictAgain = _request(TrustKernelTypes.ActionKind.RESTRICT, 555, 0);
        restrictAgain.subject = NEW_WALLET;
        restrictAgain.source = NEW_WALLET;
        restrictAgain.authorityRef = batchCommandRef;
        // A wrong case for the new restriction: the batch fails at the last step.
        restrictAgain.caseId = token.actionRecord(heldRestrict).caseId;
        restrictAgain.actionId = token.deriveActionId(restrictAgain);

        bytes[] memory calls = new bytes[](3);
        calls[0] = abi.encodeCall(token.executeRegulatoryReversal, (unrestrict));
        calls[1] = abi.encodeCall(token.executeHoldingOperation, (rekey));
        calls[2] = abi.encodeCall(token.executeRegulatoryAction, (restrictAgain));
        (bool ok,) = address(batcher).call(abi.encodeCall(batcher.run, (address(token), calls)));
        _assert(!ok, "the failing batch reverts");
        _assert(!token.canSend(LOST_WALLET), "the old wallet is still restricted");
        _assertEq(token.balanceOf(LOST_WALLET), 80 ether, "the replacement rolled back");

        restrictAgain.caseId = keccak256("NEW-WALLET-RESTRICTION");
        restrictAgain.actionId = bytes32(0);
        restrictAgain.actionId = token.deriveActionId(restrictAgain);
        calls[2] = abi.encodeCall(token.executeRegulatoryAction, (restrictAgain));
        batcher.run(address(token), calls);
        _assert(token.canSend(LOST_WALLET) && !token.canSend(NEW_WALLET), "the restriction moved with the holding");
        _assertEq(token.balanceOf(NEW_WALLET), 80 ether, "the balance moved");
    }

    // ------------------------------------------------------------------
    // Frame, canonical form, and stutter
    // ------------------------------------------------------------------

    /// @dev Holding frame: frozen targets, restriction flags, overlay heads, cases, action records, command
    ///      receipts, and custody records are unchanged, and the balances still sum to the total supply.
    function testHoldingOperationsLeaveRegulatoryStateUnchanged() external {
        bytes32 freezeId = _freeze(address(this), 10 ether, 560);
        bytes32 restrictId = _restrict(address(recovered), 561);
        TrustKernelTypes.ActionRequest memory seize = _request(TrustKernelTypes.ActionKind.SEIZE, 562, 5 ether);
        token.executeRegulatoryAction(seize);
        _seed(LOST_WALLET, 9 ether);

        bytes32 before = _regulatoryView(freezeId, restrictId, seize);
        token.executeHoldingOperation(
            _holding(TrustKernelTypes.HoldingKind.ISSUE, address(this), address(0), 4 ether, 563)
        );
        _assertEq(_regulatoryView(freezeId, restrictId, seize), before, "an issue changes no regulatory state");
        token.executeHoldingOperation(
            _holding(TrustKernelTypes.HoldingKind.REDEEM, address(this), address(0), 2 ether, 564)
        );
        _assertEq(_regulatoryView(freezeId, restrictId, seize), before, "a redemption changes no regulatory state");
        token.executeHoldingOperation(
            _holding(TrustKernelTypes.HoldingKind.REKEY, LOST_WALLET, NEW_WALLET, 9 ether, 565)
        );
        _assertEq(_regulatoryView(freezeId, restrictId, seize), before, "a replacement changes no regulatory state");
        _assertEq(
            token.balanceOf(address(this)) + token.balanceOf(address(custodian)) + token.balanceOf(NEW_WALLET),
            token.totalSupply(),
            "balances sum to the supply"
        );
    }

    /// @dev Requests outside canonical form are rejected by decoding with empty revert data: a trailing word, an
    ///      enum value out of range, and dirty high bits in an address, uint64, or uint48 word, each with the
    ///      identifier derived over the dirty bytes.
    function testHoldingRequestsOutsideCanonicalFormAreRejected() external {
        _seed(LOST_WALLET, 1 ether);
        TrustKernelTypes.HoldingRequest memory rekey =
            _holding(TrustKernelTypes.HoldingKind.REKEY, LOST_WALLET, NEW_WALLET, 1 ether, 570);
        _expectGenericRevert(
            bytes.concat(abi.encodeCall(token.executeHoldingOperation, (rekey)), bytes32(uint256(1))),
            "trailing holding calldata"
        );
        uint256[6] memory narrowWords = [uint256(3), 4, 7, 10, 12, 13];
        for (uint256 i = 0; i < narrowWords.length; ++i) {
            bytes memory dirty = abi.encodeCall(token.executeHoldingOperation, (rekey));
            dirty[4 + 32 * narrowWords[i]] = 0x01;
            _setWord(dirty, 1, _rawId(dirty, 14, TrustKernelTypes.HOLDING_OPERATION_TAG));
            _expectGenericRevert(dirty, "a dirty narrow word is rejected");
        }
        bytes memory outOfRange = abi.encodeCall(token.executeHoldingOperation, (rekey));
        outOfRange[4 + 32 * 2 + 31] = 0x03;
        _setWord(outOfRange, 1, _rawId(outOfRange, 14, TrustKernelTypes.HOLDING_OPERATION_TAG));
        _expectGenericRevert(outOfRange, "an operation out of range is rejected by decoding");
        _assertEq(token.balanceOf(LOST_WALLET), 1 ether, "every rejection is a stutter");
        token.executeHoldingOperation(rekey);
    }

    /// @dev A failed holding operation leaves the endpoint as it was and emits no log.
    function testRejectedHoldingOperationIsAFullStateStutter() external {
        _freeze(address(this), 1 ether, 580);
        uint256 balance = token.balanceOf(address(this));
        TrustKernelTypes.HoldingRequest memory redeem =
            _holding(TrustKernelTypes.HoldingKind.REDEEM, address(this), address(0), balance, 581);
        vm.recordLogs();
        _expectHoldingInvalid(redeem, 15, "above the ordinary capacity");
        _assertEq(vm.getRecordedLogs().length, 0, "no log");
        _assertEq(token.balanceOf(address(this)), balance, "no balance change");
        _assertEq(token.totalSupply(), INITIAL_SUPPLY, "no supply change");
        _assertEq(token.holdingReceiptHash(redeem.operationId), bytes32(0), "no receipt");
        TrustKernelTypes.HoldingRequest memory sameNonce =
            _holding(TrustKernelTypes.HoldingKind.REDEEM, address(this), address(0), 1 ether, 581);
        token.executeHoldingOperation(sameNonce);
        _assertEq(token.totalSupply(), INITIAL_SUPPLY - 1 ether, "the nonce was not consumed by the failure");
    }

    /// @dev Decision 08, item 8: a reversal is observed at the receipt's source and destination, the subject twice
    ///      for UNFREEZE and the custodian and the effective destination for RELEASE, also when the destination
    ///      is zero. preState and postState are recomputed with the ABI coder from the state before and after.
    function testReversalObservationsFollowTheReceiptSourceAndDestination() external {
        TrustNativeTypes.EffectHead memory noHead;
        TrustNativeTypes.CustodyRecord memory noCustody;

        // RELEASE to another account of the holder: the custodian and the effective destination.
        TrustKernelTypes.ActionRequest memory seize = _request(TrustKernelTypes.ActionKind.SEIZE, 700, 80 ether);
        token.executeRegulatoryAction(seize);
        TrustKernelTypes.ReversalRequest memory release =
            _reversalTo(seize.actionId, TrustKernelTypes.ReversalKind.RELEASE, 701, HOLDER_ACCOUNT);
        TrustNativeTypes.CustodyRecord memory custodyRecord =
            TrustNativeTypes.CustodyRecord(address(custodian), address(this), 80 ether, seize.actionId, true);
        bytes32 expectedPre = _observed(
            Observation(address(this), address(custodian), 80 ether, HOLDER_ACCOUNT, 0, seize.caseId, 0),
            custodyRecord,
            noHead,
            noHead
        );
        token.executeRegulatoryReversal(release);
        custodyRecord.encumberedAmount = 0;
        custodyRecord.active = false;
        bytes32 expectedPost = _observed(
            Observation(address(this), address(custodian), 0, HOLDER_ACCOUNT, 0, seize.caseId, 0),
            custodyRecord,
            noHead,
            noHead
        );
        TrustKernelTypes.Receipt memory released = token.receipt(release.reversalId);
        _assertEq(released.preState, expectedPre, "RELEASE preState observes the custodian and the destination");
        _assertEq(released.postState, expectedPost, "RELEASE postState observes the custodian and the destination");

        // RELEASE with a zero destination: the custodian and the declared prior holder.
        TrustKernelTypes.ActionRequest memory again = _request(TrustKernelTypes.ActionKind.SEIZE, 702, 20 ether);
        again.caseId = keccak256("SECOND-CUSTODY");
        again.actionId = token.deriveActionId(again);
        token.executeRegulatoryAction(again);
        TrustKernelTypes.ReversalRequest memory home =
            _reversal(again.actionId, TrustKernelTypes.ReversalKind.RELEASE, 703);
        custodyRecord =
            TrustNativeTypes.CustodyRecord(address(custodian), address(this), 20 ether, again.actionId, true);
        expectedPre = _observed(
            Observation(address(this), address(custodian), 20 ether, address(this), 0, again.caseId, 0),
            custodyRecord,
            noHead,
            noHead
        );
        token.executeRegulatoryReversal(home);
        _assertEq(
            token.receipt(home.reversalId).preState, expectedPre, "a zero-destination RELEASE observes the prior holder"
        );

        // UNFREEZE: the subject twice, the stored target, and the live head before and after the pop.
        bytes32 freezeId = _freeze(address(this), 10 ether, 704);
        TrustNativeTypes.EffectHead memory head = TrustNativeTypes.EffectHead(freezeId, 1);
        bytes32 freezeCase = token.actionRecord(freezeId).caseId;
        expectedPre = _observed(
            Observation(address(this), address(this), 0, address(this), 0, freezeCase, 10 ether),
            noCustody,
            head,
            noHead
        );
        TrustKernelTypes.ReversalRequest memory unfreeze =
            _reversal(freezeId, TrustKernelTypes.ReversalKind.UNFREEZE, 705);
        token.executeRegulatoryReversal(unfreeze);
        head = TrustNativeTypes.EffectHead(bytes32(0), 2);
        expectedPost = _observed(
            Observation(address(this), address(this), 0, address(this), 0, freezeCase, 0), noCustody, head, noHead
        );
        TrustKernelTypes.Receipt memory unfrozen = token.receipt(unfreeze.reversalId);
        _assertEq(unfrozen.preState, expectedPre, "UNFREEZE preState observes the subject twice");
        _assertEq(unfrozen.postState, expectedPost, "UNFREEZE postState observes the subject twice");
    }

    // ------------------------------------------------------------------
    // Helpers
    // ------------------------------------------------------------------

    /// @dev The accounts of an observation and the values the views do not expose: the custody backing of the
    ///      source and the destination, and the stored frozen target of the subject.
    struct Observation {
        address subject;
        address source;
        uint256 sourceBacking;
        address destination;
        uint256 destinationBacking;
        bytes32 caseId;
        uint256 frozenTarget;
    }

    /// @dev The observation preimage of decision 08, item 8, from the public views and the given values.
    function _observed(
        Observation memory point,
        TrustNativeTypes.CustodyRecord memory custodyRecord,
        TrustNativeTypes.EffectHead memory freezeHead,
        TrustNativeTypes.EffectHead memory restrictionHead
    ) internal view returns (bytes32) {
        bytes memory accounts = abi.encode(
            token.totalSupply(),
            point.subject,
            token.balanceOf(point.subject),
            point.frozenTarget,
            !token.canSend(point.subject),
            point.source,
            token.balanceOf(point.source),
            point.sourceBacking,
            point.destination,
            token.balanceOf(point.destination),
            point.destinationBacking
        );
        return keccak256(
            bytes.concat(
                accounts, abi.encode(custodyRecord, freezeHead, restrictionHead, token.caseRecord(point.caseId))
            )
        );
    }

    function _deployIdentity(address identity) internal returns (TrustToken deployed) {
        deployed = _deployDependencies(address(dependency), identity);
    }

    function _deployDependencies(address policy, address identity) internal returns (TrustToken deployed) {
        deployed = new TrustToken(
            "ERC-TRUST Reference",
            "TRUST",
            18,
            address(this),
            address(this),
            INITIAL_SUPPLY,
            AUTHORITY_REF,
            address(this),
            policy,
            identity,
            address(dependency),
            address(dependency),
            SCHEMA
        );
    }

    /// @dev RELEASE to another account and REKEY are refused with reason 6 on the current token.
    function _assertRefusesHolderOperations(string memory label) internal {
        TrustKernelTypes.ActionRequest memory seize = _request(TrustKernelTypes.ActionKind.SEIZE, 600, 2 ether);
        token.executeRegulatoryAction(seize);
        _expectInvalid(
            abi.encodeCall(
                token.executeRegulatoryReversal,
                (_reversalTo(seize.actionId, TrustKernelTypes.ReversalKind.RELEASE, 601, HOLDER_ACCOUNT))
            ),
            6,
            label
        );
        _seed(LOST_WALLET, 1 ether);
        _expectHoldingInvalid(
            _holding(TrustKernelTypes.HoldingKind.REKEY, LOST_WALLET, NEW_WALLET, 1 ether, 602), 6, label
        );
    }

    /// @dev Applies a holding operation and checks its receipt against the return value, the stored hash, the
    ///      final event, and a recomputation from the event's fields; returns the receipt from the event.
    function _applyAndCheck(TrustKernelTypes.HoldingRequest memory request)
        internal
        returns (TrustKernelTypes.HoldingReceipt memory r)
    {
        vm.recordLogs();
        bytes32 returned = token.executeHoldingOperation(request);
        Vm.Log[] memory logs = vm.getRecordedLogs();
        Vm.Log memory last = logs[logs.length - 1];
        _assertEq(last.topics[0], HOLDING_APPLIED_TOPIC, "the holding event is the final log");
        _assertEq(last.emitter, address(token), "emitted by the endpoint");
        r = _decodeHoldingEvent(last);
        _assertEq(r.receiptHash, returned, "event and return value");
        _assertEq(token.holdingReceiptHash(request.operationId), returned, "stored and returned");
        (bytes32 stateCommitment, bytes32 recomputed) = _recomputeHoldingReceipt(r);
        _assertEq(stateCommitment, r.stateCommitment, "the state commitment recomputes from the event");
        _assertEq(recomputed, returned, "the receipt hash recomputes from the event");
        _assertEq(r.operationId, request.operationId, "receipt identifier");
        _assert(r.operation == request.operation, "receipt operation");
        _assertEq(r.account, request.account, "receipt account");
        _assertEq(r.counterparty, request.counterparty, "receipt counterparty");
        _assertEq(r.referenceCommitment, request.referenceCommitment, "receipt reference");
        _assertEq(r.authorityRef, request.authorityRef, "receipt issuer authority");
        _assertEq(r.dependencyRoot, request.dependencyRoot, "receipt root");

        Vm.Log memory movement = logs[logs.length - 2];
        if (request.operation == TrustKernelTypes.HoldingKind.REKEY) {
            _assertEq(movement.topics[0], FORCED_TRANSFER_TOPIC, "a replacement emits ForcedTransfer");
            movement = logs[logs.length - 3];
        }
        _assertEq(movement.topics[0], TRANSFER_TOPIC, "the ERC-20 transfer precedes the holding event");
        address from = request.operation == TrustKernelTypes.HoldingKind.ISSUE ? address(0) : request.account;
        address to = request.operation == TrustKernelTypes.HoldingKind.REDEEM
            ? address(0)
            : request.operation == TrustKernelTypes.HoldingKind.ISSUE ? request.account : request.counterparty;
        _assertEq(address(uint160(uint256(movement.topics[1]))), from, "transfer from");
        _assertEq(address(uint160(uint256(movement.topics[2]))), to, "transfer to");
        _assertEq(abi.decode(movement.data, (uint256)), r.amount, "transfer amount");
        for (uint256 i = 0; i < logs.length; ++i) {
            _assert(logs[i].topics[0] != keccak256("Frozen(address,uint256)"), "no holding operation emits Frozen");
        }
    }

    function _decodeHoldingEvent(Vm.Log memory log) internal pure returns (TrustKernelTypes.HoldingReceipt memory r) {
        r.operationId = log.topics[1];
        r.operation = TrustKernelTypes.HoldingKind(uint8(uint256(log.topics[2])));
        r.account = address(uint160(uint256(log.topics[3])));
        bytes memory data = log.data;
        require(data.length == 14 * 32, "fourteen data words");
        r.counterparty = address(uint160(uint256(_dataWord(data, 0))));
        r.amount = uint256(_dataWord(data, 1));
        r.referenceCommitment = _dataWord(data, 2);
        r.authorityRef = _dataWord(data, 3);
        r.dependencyRoot = _dataWord(data, 4);
        r.assessmentEvidence = _dataWord(data, 5);
        r.stateCommitment = _dataWord(data, 6);
        r.accountBalanceBefore = uint256(_dataWord(data, 7));
        r.accountBalanceAfter = uint256(_dataWord(data, 8));
        r.counterpartyBalanceBefore = uint256(_dataWord(data, 9));
        r.counterpartyBalanceAfter = uint256(_dataWord(data, 10));
        r.totalSupplyBefore = uint256(_dataWord(data, 11));
        r.totalSupplyAfter = uint256(_dataWord(data, 12));
        r.receiptHash = _dataWord(data, 13);
    }

    function _dataWord(bytes memory data, uint256 index) internal pure returns (bytes32 word) {
        assembly ("memory-safe") {
            word := mload(add(add(data, 0x20), mul(index, 0x20)))
        }
    }

    function _holdingDigest(TrustKernelTypes.HoldingRequest memory request) internal view returns (bytes32) {
        return
            keccak256(
                abi.encode(DOMAIN, TrustKernelTypes.HOLDING_OPERATION_TAG, address(token), block.chainid, request)
            );
    }

    /// @dev A digest of the views that reveal regulatory state, for frame checks.
    function _regulatoryView(bytes32 freezeId, bytes32 restrictId, TrustKernelTypes.ActionRequest memory seize)
        internal
        view
        returns (bytes32)
    {
        (bytes32 root, uint64 epoch) = token.dependencyState();
        bytes32 overlays = keccak256(
            abi.encode(
                token.getFrozenTokens(address(this)),
                token.canTransfer(address(this), address(buyer), token.balanceOf(address(this))),
                token.canSend(address(recovered)),
                token.caseRecord(token.actionRecord(freezeId).caseId),
                token.caseRecord(token.actionRecord(restrictId).caseId),
                token.actionRecord(freezeId),
                token.actionRecord(restrictId),
                token.receipt(freezeId)
            )
        );
        bytes32 custody = keccak256(
            abi.encode(
                token.caseRecord(seize.caseId),
                token.actionRecord(seize.actionId),
                token.receipt(seize.actionId),
                token.balanceOf(address(custodian)),
                token.canTransfer(address(custodian), address(buyer), 1),
                root,
                epoch
            )
        );
        return keccak256(abi.encode(overlays, custody));
    }

    function _seizeFrom(address holder, uint256 amount, uint256 nonce)
        internal
        returns (TrustKernelTypes.ActionRequest memory seize)
    {
        seize = _request(TrustKernelTypes.ActionKind.SEIZE, nonce, amount);
        seize.subject = holder;
        seize.source = holder;
        seize.actionId = token.deriveActionId(seize);
        token.executeRegulatoryAction(seize);
    }

    function _freeze(address account, uint256 target, uint256 nonce) internal returns (bytes32 actionId) {
        TrustKernelTypes.ActionRequest memory freeze = _request(TrustKernelTypes.ActionKind.FREEZE, nonce, target);
        freeze.subject = account;
        freeze.source = account;
        freeze.actionId = token.deriveActionId(freeze);
        token.executeRegulatoryAction(freeze);
        return freeze.actionId;
    }

    function _restrict(address account, uint256 nonce) internal returns (bytes32 actionId) {
        TrustKernelTypes.ActionRequest memory restrict = _request(TrustKernelTypes.ActionKind.RESTRICT, nonce, 0);
        restrict.subject = account;
        restrict.source = account;
        restrict.actionId = token.deriveActionId(restrict);
        token.executeRegulatoryAction(restrict);
        return restrict.actionId;
    }

    function _unfreeze(bytes32 actionId, uint256 nonce) internal {
        token.executeRegulatoryReversal(_reversal(actionId, TrustKernelTypes.ReversalKind.UNFREEZE, nonce));
    }

    function _unrestrict(bytes32 actionId, uint256 nonce) internal {
        token.executeRegulatoryReversal(_reversal(actionId, TrustKernelTypes.ReversalKind.UNRESTRICT, nonce));
    }

    function _seed(address account, uint256 amount) internal {
        _assert(IERC20(address(token)).transfer(account, amount), "seed");
    }

    /// @dev Seeds through a holding operation of the test's own issuer, when the test contract is restricted.
    function _seed2(address account, uint256 amount) internal {
        token.executeHoldingOperation(
            _holding(
                TrustKernelTypes.HoldingKind.ISSUE,
                account,
                address(0),
                amount,
                uint256(keccak256(abi.encode("SEED", account, amount)))
            )
        );
    }

    function _copy(TrustKernelTypes.HoldingRequest memory request)
        internal
        pure
        returns (TrustKernelTypes.HoldingRequest memory copy)
    {
        copy = TrustKernelTypes.HoldingRequest({
            domain: request.domain,
            operationId: request.operationId,
            operation: request.operation,
            account: request.account,
            counterparty: request.counterparty,
            amount: request.amount,
            dependencyRoot: request.dependencyRoot,
            dependencyEpoch: request.dependencyEpoch,
            referenceCommitment: request.referenceCommitment,
            authorityRef: request.authorityRef,
            authorityEpoch: request.authorityEpoch,
            nonce: request.nonce,
            validAfter: request.validAfter,
            validBefore: request.validBefore
        });
    }

    function _expectHoldingInvalid(TrustKernelTypes.HoldingRequest memory request, uint16 reason, string memory message)
        internal
    {
        _expectInvalid(abi.encodeCall(token.executeHoldingOperation, (request)), reason, message);
    }

    function _expectRejected(bytes memory data, uint16 reason, string memory message) internal {
        (bool ok, bytes memory result) = _call(data);
        require(!ok, message);
        require(_selector(result) == IERCTrustKernel.TrustRejected.selector, message);
        require(_reasonOf(result) == reason, message);
    }

    function _expectReplay(bytes memory data, bytes32 key, string memory message) internal {
        (bool ok, bytes memory result) = _call(data);
        require(!ok, message);
        require(_selector(result) == IERCTrustKernel.TrustReplay.selector, message);
        require(abi.decode(_payload(result), (bytes32)) == key, message);
    }

    function _expectGenericRevert(bytes memory data, string memory message) internal {
        (bool ok, bytes memory result) = _call(data);
        _assert(!ok && result.length == 0, message);
    }

    function _payload(bytes memory result) internal pure returns (bytes memory payload) {
        payload = new bytes(result.length - 4);
        for (uint256 i = 0; i < payload.length; ++i) {
            payload[i] = result[4 + i];
        }
    }

    /// @dev hashes of a request over raw calldata words with the identifier word zeroed, as the endpoint
    ///      hashes them: the domain, the tag when nonzero, the endpoint, the chain id, then `words` words.
    function _rawId(bytes memory data, uint256 words, bytes32 tag) internal view returns (bytes32) {
        bytes memory raw = new bytes(32 * words);
        for (uint256 i = 0; i < raw.length; ++i) {
            raw[i] = data[4 + i];
        }
        for (uint256 i = 32; i < 64; ++i) {
            raw[i] = 0;
        }
        bytes memory prefix = tag == bytes32(0)
            ? abi.encode(DOMAIN, address(token), block.chainid)
            : abi.encode(DOMAIN, tag, address(token), block.chainid);
        return keccak256(bytes.concat(prefix, raw));
    }

    function _setWord(bytes memory data, uint256 index, bytes32 word) internal pure {
        for (uint256 i = 0; i < 32; ++i) {
            data[4 + 32 * index + i] = word[i];
        }
    }
}
