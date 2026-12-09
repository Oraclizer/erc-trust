// SPDX-License-Identifier: BSD-3-Clause
pragma solidity 0.8.36;

import {TrustTestBase} from "./TrustTestBase.t.sol";
import {TrustToken} from "../src/TrustToken.sol";
import {IERCTrustKernel, TrustKernelTypes} from "../src/generated/IERCTrustKernel.sol";
import {MockBoundDependency} from "./mocks/MockBoundDependency.sol";
import {MockHolderJudgment} from "./mocks/MockHolderJudgment.sol";

/// @dev Owns a token whose IDENTITY binding judges holders, as governor, initial holder, command authority,
///      and issuer authority, and drives issuance, redemption, wallet replacement, ordinary transfers, the
///      freeze of wallet A, the seizure of wallet A into custody and its release to wallet A or to wallet B,
///      and the restriction of wallet B, among three wallets of one holder. A ghost ledger mirrors every
///      balance, the supply, the frozen target, the custody, and the restriction; an operation on a wallet
///      that a freeze or a restriction holds must be refused.
contract TrustHoldingHandler {
    bytes32 internal constant AUTHORITY_REF = keccak256("HOLDING-HANDLER-AUTHORITY");
    bytes32 internal constant ISSUER_REF = keccak256("HOLDING-HANDLER-ISSUER");
    uint256 internal constant INITIAL_SUPPLY = 1_000_000 ether;

    TrustToken public immutable token;
    MockHolderJudgment public immutable judge;
    address public immutable walletA;
    address public immutable walletB;
    address public immutable custodian;

    uint256 public ghostSupply;
    mapping(address => uint256) public ghostBalance;
    uint256 public frozenTargetA;
    bytes32 public freezeHeadA;
    bytes32 public freezeCaseA;
    uint256 public refusedReplacements;
    uint256 public refusedOperations;
    bytes32 public custodyCase;
    bytes32 public custodySeize;
    uint256 public custodyAmount;
    bool public restrictedB;
    bytes32 public restrictionHeadB;

    uint256 internal commandNonce = 1;
    uint256 internal holdingNonce = 1;
    uint256 internal caseSerial;

    constructor(MockBoundDependency policy, address walletA_, address walletB_, address custodian_) {
        walletA = walletA_;
        walletB = walletB_;
        custodian = custodian_;
        judge = new MockHolderJudgment(keccak256("HOLDING-HANDLER-JUDGE"));
        judge.setHolder(address(this), 1);
        judge.setHolder(walletA_, 1);
        judge.setHolder(walletB_, 1);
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
            address(judge),
            address(policy),
            address(policy),
            keccak256("SCHEMA-V3")
        );
        token.configureIssuerAuthority(ISSUER_REF, address(this), true, keccak256("HOLDING-HANDLER-ISSUER"), 1);
        ghostSupply = INITIAL_SUPPLY;
        ghostBalance[address(this)] = INITIAL_SUPPLY;
    }

    function issue(uint8 rawWallet, uint96 rawAmount) external {
        address account = _wallet(rawWallet);
        uint256 amount = uint256(rawAmount) + 1;
        if (account == walletB && restrictedB) {
            // No issue to a restricted account.
            _refuse(TrustKernelTypes.HoldingKind.ISSUE, account, address(0), amount);
            return;
        }
        _hold(TrustKernelTypes.HoldingKind.ISSUE, account, address(0), amount);
        ghostSupply += amount;
        ghostBalance[account] += amount;
    }

    function redeem(uint8 rawWallet, uint96 rawAmount) external {
        address account = _wallet(rawWallet);
        uint256 capacity = _capacity(account);
        if (capacity == 0) return;
        uint256 amount = (uint256(rawAmount) % capacity) + 1;
        if (account == walletB && restrictedB) {
            // No redemption from a restricted account.
            _refuse(TrustKernelTypes.HoldingKind.REDEEM, account, address(0), amount);
            return;
        }
        _hold(TrustKernelTypes.HoldingKind.REDEEM, account, address(0), amount);
        ghostSupply -= amount;
        ghostBalance[account] -= amount;
    }

    function rekey(uint8 rawFrom, uint8 rawTo) external {
        address from = _wallet(rawFrom);
        address to = _wallet(rawTo);
        uint256 balance = ghostBalance[from];
        if (from == to || balance == 0) return;
        if (
            (freezeHeadA != bytes32(0) && (from == walletA || to == walletA))
                || (restrictedB && (from == walletB || to == walletB))
        ) {
            // A wallet that a freeze or a restriction holds is never replaced, and is never replaced into.
            _refuse(TrustKernelTypes.HoldingKind.REKEY, from, to, 1);
            refusedReplacements += 1;
            return;
        }
        _hold(TrustKernelTypes.HoldingKind.REKEY, from, to, 1);
        ghostBalance[from] = 0;
        ghostBalance[to] += balance;
    }

    function transferOut(uint8 rawWallet, uint96 rawAmount) external {
        address to = _wallet(rawWallet);
        if (to == address(this) || (to == walletB && restrictedB)) return;
        uint256 capacity = _capacity(address(this));
        if (capacity == 0) return;
        uint256 amount = uint256(rawAmount) % (capacity + 1);
        require(token.transfer(to, amount), "transfer");
        ghostBalance[address(this)] -= amount;
        ghostBalance[to] += amount;
    }

    function freezeA(uint96 rawAmount) external {
        if (freezeHeadA == bytes32(0)) freezeCaseA = keccak256(abi.encode("HOLDING-HANDLER-FREEZE", ++caseSerial));
        uint256 target = frozenTargetA + (uint256(rawAmount) % 1_000 ether) + 1;
        (bytes32 root, uint64 epoch) = token.dependencyState();
        TrustKernelTypes.ActionRequest memory request;
        request.domain = TrustKernelTypes.DOMAIN;
        request.action = TrustKernelTypes.ActionKind.FREEZE;
        request.subject = walletA;
        request.source = walletA;
        request.amount = target;
        request.caseId = freezeCaseA;
        request.dependencyRoot = root;
        request.dependencyEpoch = epoch;
        request.provenanceCommitment = keccak256(abi.encode("HOLDING-HANDLER-FREEZE", commandNonce));
        request.authorityRef = AUTHORITY_REF;
        request.authorityEpoch = 1;
        request.nonce = commandNonce++;
        request.validBefore = type(uint48).max;
        request.actionId = token.deriveActionId(request);
        token.executeRegulatoryAction(request);
        // One live head per wallet in this handler: amendments stay in the case, so the head is the latest.
        freezeHeadA = request.actionId;
        frozenTargetA = target;
    }

    function unfreezeA() external {
        if (freezeHeadA == bytes32(0)) return;
        bytes32 head = freezeHeadA;
        TrustKernelTypes.ActionRecord memory record = token.actionRecord(head);
        (bytes32 root, uint64 epoch) = token.dependencyState();
        TrustKernelTypes.ReversalRequest memory request;
        request.domain = TrustKernelTypes.DOMAIN;
        request.actionId = head;
        request.reversal = TrustKernelTypes.ReversalKind.UNFREEZE;
        request.dependencyRoot = root;
        request.dependencyEpoch = epoch;
        request.provenanceCommitment = keccak256(abi.encode("HOLDING-HANDLER-UNFREEZE", commandNonce));
        request.authorityRef = AUTHORITY_REF;
        request.authorityEpoch = 1;
        request.nonce = commandNonce++;
        request.validBefore = type(uint48).max;
        request.reversalId = token.deriveReversalId(request);
        token.executeRegulatoryReversal(request);
        frozenTargetA = record.priorAmount;
        freezeHeadA = frozenTargetA == 0 ? bytes32(0) : _parentOf(head);
    }

    /// @dev Seizes part of wallet A into custody in a new case, at most one custody case at a time.
    function seizeA(uint96 rawAmount) external {
        uint256 balance = ghostBalance[walletA];
        if (custodySeize != bytes32(0) || balance == 0) return;
        uint256 amount = (uint256(rawAmount) % balance) + 1;
        custodyCase = keccak256(abi.encode("HOLDING-HANDLER-CUSTODY", ++caseSerial));
        TrustKernelTypes.ActionRequest memory request =
            _command(TrustKernelTypes.ActionKind.SEIZE, walletA, amount, custodyCase);
        request.destination = custodian;
        request.custodian = custodian;
        request.actionId = token.deriveActionId(request);
        token.executeRegulatoryAction(request);
        custodySeize = request.actionId;
        custodyAmount = amount;
        ghostBalance[walletA] -= amount;
        ghostBalance[custodian] += amount;
    }

    /// @dev Releases the custody to wallet A, the declared prior holder, or to wallet B, another account of the
    ///      same holder, unless a restriction holds wallet B.
    function releaseCustody(bool toWalletB) external {
        if (custodySeize == bytes32(0)) return;
        address destination = toWalletB && !restrictedB ? walletB : address(0);
        token.executeRegulatoryReversal(
            _reversalCommand(custodySeize, TrustKernelTypes.ReversalKind.RELEASE, destination)
        );
        ghostBalance[custodian] -= custodyAmount;
        ghostBalance[destination == address(0) ? walletA : walletB] += custodyAmount;
        custodySeize = bytes32(0);
        custodyAmount = 0;
    }

    function restrictB() external {
        if (restrictedB) return;
        bytes32 caseId = keccak256(abi.encode("HOLDING-HANDLER-RESTRICT", ++caseSerial));
        TrustKernelTypes.ActionRequest memory request =
            _command(TrustKernelTypes.ActionKind.RESTRICT, walletB, 0, caseId);
        request.actionId = token.deriveActionId(request);
        token.executeRegulatoryAction(request);
        restrictedB = true;
        restrictionHeadB = request.actionId;
    }

    function unrestrictB() external {
        if (!restrictedB) return;
        token.executeRegulatoryReversal(
            _reversalCommand(restrictionHeadB, TrustKernelTypes.ReversalKind.UNRESTRICT, address(0))
        );
        restrictedB = false;
        restrictionHeadB = bytes32(0);
    }

    function _command(TrustKernelTypes.ActionKind action, address subject, uint256 amount, bytes32 caseId)
        internal
        returns (TrustKernelTypes.ActionRequest memory request)
    {
        (bytes32 root, uint64 epoch) = token.dependencyState();
        request.domain = TrustKernelTypes.DOMAIN;
        request.action = action;
        request.subject = subject;
        request.source = subject;
        request.amount = amount;
        request.caseId = caseId;
        request.dependencyRoot = root;
        request.dependencyEpoch = epoch;
        request.provenanceCommitment = keccak256(abi.encode("HOLDING-HANDLER-COMMAND", commandNonce));
        request.authorityRef = AUTHORITY_REF;
        request.authorityEpoch = 1;
        request.nonce = commandNonce++;
        request.validBefore = type(uint48).max;
    }

    function _reversalCommand(bytes32 actionId, TrustKernelTypes.ReversalKind reversal, address destination)
        internal
        returns (TrustKernelTypes.ReversalRequest memory request)
    {
        (bytes32 root, uint64 epoch) = token.dependencyState();
        request.domain = TrustKernelTypes.DOMAIN;
        request.actionId = actionId;
        request.reversal = reversal;
        request.destination = destination;
        request.dependencyRoot = root;
        request.dependencyEpoch = epoch;
        request.provenanceCommitment = keccak256(abi.encode("HOLDING-HANDLER-REVERSAL", commandNonce));
        request.authorityRef = AUTHORITY_REF;
        request.authorityEpoch = 1;
        request.nonce = commandNonce++;
        request.validBefore = type(uint48).max;
        request.reversalId = token.deriveReversalId(request);
    }

    /// @dev Submits a holding operation that the token must refuse, and requires the refusal.
    function _refuse(TrustKernelTypes.HoldingKind operation, address account, address counterparty, uint256 amount)
        internal
    {
        (bool ok,) = address(token)
            .call(
                abi.encodeCall(
                    token.executeHoldingOperation, (_holdingRequest(operation, account, counterparty, amount))
                )
            );
        require(!ok, "an operation on an encumbered wallet is refused");
        holdingNonce += 1;
        refusedOperations += 1;
    }

    /// @dev The parent head is the earlier amendment of the same case; with no amendment left the case closes.
    function _parentOf(bytes32) internal view returns (bytes32) {
        return token.caseRecord(freezeCaseA).headActionId;
    }

    function _capacity(address account) internal view returns (uint256) {
        uint256 balance = ghostBalance[account];
        if (account != walletA) return balance;
        return frozenTargetA >= balance ? 0 : balance - frozenTargetA;
    }

    function _wallet(uint8 raw) internal view returns (address) {
        uint8 index = raw % 3;
        return index == 0 ? address(this) : index == 1 ? walletA : walletB;
    }

    function _hold(TrustKernelTypes.HoldingKind operation, address account, address counterparty, uint256 amount)
        internal
    {
        token.executeHoldingOperation(_holdingRequest(operation, account, counterparty, amount));
        holdingNonce += 1;
    }

    function _holdingRequest(
        TrustKernelTypes.HoldingKind operation,
        address account,
        address counterparty,
        uint256 amount
    ) internal view returns (TrustKernelTypes.HoldingRequest memory request) {
        (bytes32 root, uint64 epoch) = token.dependencyState();
        request.domain = TrustKernelTypes.DOMAIN;
        request.operation = operation;
        request.account = account;
        request.counterparty = counterparty;
        request.amount = amount;
        request.dependencyRoot = root;
        request.dependencyEpoch = epoch;
        request.referenceCommitment = keccak256(abi.encode("HOLDING-HANDLER-INSTRUCTION", holdingNonce));
        request.authorityRef = ISSUER_REF;
        request.authorityEpoch = 1;
        request.nonce = holdingNonce;
        request.validBefore = type(uint48).max;
        request.operationId = token.deriveHoldingOperationId(request);
    }
}

contract TrustHoldingStatefulInvariantTest is TrustTestBase {
    TrustHoldingHandler internal handler;
    address[] internal targets;

    function setUp() public override {
        super.setUp();
        handler = new TrustHoldingHandler(dependency, address(0xA1A1), address(0xB2B2), address(0xC0C0));
        token = handler.token();
        targets.push(address(handler));
    }

    function targetContracts() external view returns (address[] memory) {
        return targets;
    }

    /// @dev The supply moves only by issuance and redemption, and the three wallets and the custodian hold all
    ///      of it.
    function invariantSupplyMatchesTheIssuedLedger() external view {
        _assertEq(token.totalSupply(), handler.ghostSupply(), "supply equals issuance less redemption");
        uint256 held = token.balanceOf(address(handler)) + token.balanceOf(handler.walletA())
            + token.balanceOf(handler.walletB()) + token.balanceOf(handler.custodian());
        _assertEq(held, token.totalSupply(), "balances sum to the supply");
    }

    function invariantBalancesMatchTheLedger() external view {
        _assertEq(token.balanceOf(address(handler)), handler.ghostBalance(address(handler)), "handler balance");
        _assertEq(token.balanceOf(handler.walletA()), handler.ghostBalance(handler.walletA()), "wallet A balance");
        _assertEq(token.balanceOf(handler.walletB()), handler.ghostBalance(handler.walletB()), "wallet B balance");
        _assertEq(token.balanceOf(handler.custodian()), handler.ghostBalance(handler.custodian()), "custodian balance");
    }

    /// @dev Holding operations leave custody and restriction to the commands: an open custody case holds exactly
    ///      the seized amount as custody backing, and wallet B can send exactly when no restriction holds it.
    function invariantCustodyAndRestrictionFollowTheCommandsOnly() external view {
        address custodianAccount = handler.custodian();
        if (handler.custodySeize() != bytes32(0)) {
            _assert(
                token.caseRecord(handler.custodyCase()).phase == TrustKernelTypes.CasePhase.OPEN,
                "the custody case stays open"
            );
            _assertEq(token.balanceOf(custodianAccount), handler.custodyAmount(), "the custodian holds the seizure");
            _assert(!token.canTransfer(custodianAccount, address(handler), 1), "the seizure is custody backing");
        } else {
            _assertEq(token.balanceOf(custodianAccount), 0, "no custody, no custodian balance");
        }
        _assert(token.canSend(handler.walletB()) == !handler.restrictedB(), "the restriction follows the commands");
    }

    /// @dev Holding operations never change a frozen target: the observed target follows the commands alone.
    function invariantFrozenTargetFollowsTheCommandsOnly() external view {
        uint256 balance = token.balanceOf(handler.walletA());
        uint256 target = handler.frozenTargetA();
        _assertEq(token.getFrozenTokens(handler.walletA()), target > balance ? balance : target, "saturated target");
        _assertEq(token.getFrozenTokens(handler.walletB()), 0, "no target appears on wallet B");
        _assertEq(token.getFrozenTokens(address(handler)), 0, "no target appears on the handler");
        if (handler.freezeHeadA() != bytes32(0)) {
            TrustKernelTypes.CaseRecord memory freezeCase = token.caseRecord(handler.freezeCaseA());
            _assert(freezeCase.phase == TrustKernelTypes.CasePhase.OPEN, "the freeze case stays open");
            _assertEq(freezeCase.headActionId, handler.freezeHeadA(), "the freeze head is the command's");
        }
    }

    function invariantHoldingInterfaceTruth() external view {
        _assert(token.supportsInterface(0x4d3937e7), "holding interface");
        _assert(token.supportsInterface(type(IERCTrustKernel).interfaceId), "kernel interface");
    }
}
