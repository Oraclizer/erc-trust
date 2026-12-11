// SPDX-License-Identifier: BSD-3-Clause
pragma solidity 0.8.36;

import {ERC3643V5Adapter} from "../src/profiles/ERC3643V5Adapter.sol";
import {TrustReentrancy} from "../src/TrustErrors.sol";
import {TrexV5Sealing} from "../src/profiles/TrexV5Sealing.sol";
import {TrexV5ProfileTypes} from "../src/profiles/TrexV5ProfileTypes.sol";
import {
    TrexV5Movement,
    TrexV5MovementKind,
    TrexV5TrustRule,
    TrexV5TrustTracker
} from "../src/profiles/TrexV5TrustModules.sol";
import {IERCTrustKernel, TrustKernelTypes} from "../src/generated/IERCTrustKernel.sol";
import {Vm} from "./TrustTestBase.t.sol";

interface TrexV5TestVm is Vm {
    function store(address target, bytes32 slot, bytes32 value) external;
}

contract TrexV5AdapterFixture {
    enum MintBehavior {
        Normal,
        Refuse,
        NoNotification,
        WrongBalance
    }

    bool private _registryUnavailable;
    bool private _policyUnavailable;
    bool private _policyDenies;
    MintBehavior private _mintBehavior;

    address public adapter;
    TrexV5TrustRule private _rule;
    TrexV5TrustTracker private _tracker;

    mapping(address => uint256) public balanceOf;
    mapping(address => uint256) public getFrozenTokens;
    mapping(address => bool) public isFrozen;
    mapping(address => address) public identity;
    mapping(address => bool) private _retired;
    uint256 public totalSupply;
    bool public paused;

    function connect(ERC3643V5Adapter deployed, TrexV5TrustRule rule, TrexV5TrustTracker tracker) external {
        adapter = address(deployed);
        _rule = rule;
        _tracker = tracker;
        rule.bindCompliance(address(this));
        tracker.bindCompliance(address(this));
    }

    function register(address wallet, address investor) external {
        identity[wallet] = investor;
    }

    function setPaused(bool value) external {
        paused = value;
    }

    function setAssessment(bool registryUnavailable, bool policyUnavailable, bool policyDenies) external {
        _registryUnavailable = registryUnavailable;
        _policyUnavailable = policyUnavailable;
        _policyDenies = policyDenies;
    }

    function setMintBehavior(MintBehavior behavior) external {
        _mintBehavior = behavior;
    }

    function detachTrackerBinding() external {
        _tracker.unbindCompliance(address(this));
    }

    function setLegacyFrozen(address account, uint256 amount) external {
        getFrozenTokens[account] = amount;
    }

    function setLegacyRestriction(address account, bool restricted) external {
        isFrozen[account] = restricted;
    }

    function authority() external view returns (address) {
        return address(this);
    }

    function identityRegistry() external view returns (address) {
        return address(this);
    }

    function compliance() external view returns (address) {
        return address(this);
    }

    function canCall(address caller, address target, bytes4) external view returns (bool, uint32) {
        return (caller == adapter && target == address(this), 0);
    }

    function isVerified(address wallet) external view returns (bool) {
        require(!_registryUnavailable, "fixture registry unavailable");
        return identity[wallet] != address(0) && !_retired[wallet];
    }

    function isLocallyRegistered(address wallet) external view returns (bool) {
        return identity[wallet] != address(0) && !_retired[wallet];
    }

    function getClaimTopics() external pure returns (uint256[] memory) {
        return new uint256[](0);
    }

    function getTrustedIssuers() external pure returns (address[] memory) {
        return new address[](0);
    }

    function getTrustedIssuerClaimTopics(address) external pure returns (uint256[] memory) {
        return new uint256[](0);
    }

    function getModules() external view returns (address[] memory modules) {
        modules = new address[](2);
        modules[0] = address(_rule);
        modules[1] = address(_tracker);
    }

    function isModuleBound(address module) external view returns (bool) {
        return module == address(_rule) || module == address(_tracker);
    }

    function canTransfer(address from, address to, uint256 amount) external view returns (bool) {
        require(!_policyUnavailable, "fixture policy unavailable");
        if (_policyDenies) return false;
        return _rule.allowedAmount(_movement(from, to, amount, from == address(0) ? 2 : 1)) >= amount;
    }

    function mint(address account, uint256 amount) external {
        require(msg.sender == adapter && identity[account] != address(0), "fixture mint");
        require(_mintBehavior != MintBehavior.Refuse, "fixture mint refused");
        balanceOf[account] += _mintBehavior == MintBehavior.WrongBalance ? amount + 1 : amount;
        totalSupply += amount;
        if (_mintBehavior != MintBehavior.NoNotification) {
            _tracker.afterTransfer(_movement(address(0), account, amount, TrexV5MovementKind.MINT));
        }
    }

    function burn(address account, uint256 amount) external {
        require(msg.sender == adapter, "fixture burn");
        balanceOf[account] -= amount;
        totalSupply -= amount;
        _tracker.afterTransfer(_movement(account, address(0), amount, TrexV5MovementKind.BURN));
    }

    function recoveryAddress(address from, address to, address holder) external returns (bool) {
        require(
            msg.sender == adapter && holder != address(0) && identity[from] == holder && identity[to] == holder,
            "fixture recovery"
        );
        uint256 moved = balanceOf[from];
        balanceOf[from] = 0;
        balanceOf[to] += moved;
        _tracker.afterTransfer(_movement(from, to, moved, TrexV5MovementKind.RECOVERY));
        _retired[from] = true;
        return true;
    }

    function forcedTransfer(address from, address to, uint256 amount) external returns (bool) {
        require(msg.sender == adapter && identity[to] != address(0), "fixture transfer");
        balanceOf[from] -= amount;
        balanceOf[to] += amount;
        uint256 frozen = getFrozenTokens[from];
        if (frozen > balanceOf[from]) getFrozenTokens[from] = balanceOf[from];
        _tracker.afterTransfer(_movement(from, to, amount, TrexV5MovementKind.FORCED_TRANSFER));
        return true;
    }

    function freezePartialTokens(address account, uint256 amount) external {
        require(msg.sender == adapter && getFrozenTokens[account] + amount <= balanceOf[account], "fixture freeze");
        getFrozenTokens[account] += amount;
    }

    function unfreezePartialTokens(address account, uint256 amount) external {
        require(msg.sender == adapter, "fixture unfreeze");
        getFrozenTokens[account] -= amount;
    }

    function setAddressFrozen(address account, bool frozen) external {
        require(msg.sender == adapter, "fixture restriction");
        isFrozen[account] = frozen;
    }

    function _movement(address from, address to, uint256 amount, uint8 kind)
        private
        view
        returns (TrexV5Movement memory movement)
    {
        movement.compliance = address(this);
        movement.fromWallet = bytes32(uint256(uint160(from)));
        movement.toWallet = bytes32(uint256(uint160(to)));
        movement.amountMin = amount;
        movement.amountMax = amount;
        movement.kind = kind;
    }
}

contract UnidentifiedModuleFixture {
    function bindCompliance(address) external pure {}
}

contract IssuerGateStateFixture {
    bool public issuerGateActive;
    bool private _liveSeal = true;

    function liveSeal(address) external view returns (bool) {
        return _liveSeal;
    }

    function setLiveSeal(bool live) external {
        _liveSeal = live;
    }

    function setIssuerGateActive(bool active) external {
        issuerGateActive = active;
    }

    function seal(ERC3643V5Adapter adapter, address rule, address tracker) external {
        adapter.activateSeal(
            rule,
            tracker,
            TrexV5Sealing.Configuration(bytes32(uint256(1)), 0, 0, 0, 0),
            new TrexV5ProfileTypes.ImportEntry[](0)
        );
    }

    function configure(ERC3643V5Adapter adapter, bytes32 ref, address issuer) external {
        adapter.configureIssuerAuthority(ref, issuer, true);
    }
}

contract ERC3643V5AdapterTest {
    TrexV5TestVm private constant vm = TrexV5TestVm(address(uint160(uint256(keccak256("hevm cheat code")))));
    bytes32 private constant AUTHORITY = keccak256("REGULATORY_AUTHORITY");
    bytes32 private constant ISSUER = keccak256("ISSUER_AUTHORITY");
    bytes32 private constant BASIS = keccak256("REFERENCE");
    address private constant INVESTOR = address(101);
    address private constant REPLACEMENT = address(102);
    address private constant IDENTITY = address(777);

    TrexV5AdapterFixture private suite;
    ERC3643V5Adapter private adapter;

    function setUp() public {
        (TrexV5TrustRule rule, TrexV5TrustTracker tracker) = _unsealedReference(address(this), false);
        adapter.activateSeal(
            address(rule),
            address(tracker),
            TrexV5Sealing.Configuration({
                manifestHash: BASIS,
                tokenImplementationHash: 0,
                identityImplementationHash: 0,
                policyImplementationHash: 0,
                declaredIdentityRules: 0
            }),
            new TrexV5ProfileTypes.ImportEntry[](0)
        );
        adapter.configureAuthority(AUTHORITY, address(this), true);
        adapter.configureIssuerAuthority(ISSUER, address(this), true);
    }

    function testPartialHoldingEffectsAndReplay() public {
        _holding(TrustKernelTypes.HoldingKind.ISSUE, INVESTOR, address(0), 10, 1);
        _holding(TrustKernelTypes.HoldingKind.REDEEM, INVESTOR, address(0), 3, 2);
        _holding(TrustKernelTypes.HoldingKind.REKEY, INVESTOR, REPLACEMENT, 1, 3);
        require(!adapter.trustProfile().full, "Partial descriptor");
        require(suite.balanceOf(INVESTOR) == 0 && suite.balanceOf(REPLACEMENT) == 7, "whole balance");
        require(!suite.isLocallyRegistered(INVESTOR) && suite.identity(INVESTOR) == IDENTITY, "retired identity");
        require(suite.totalSupply() == 7, "reported supply");
    }

    function testVerifiedFullDescriptorRequiresLiveSeal() public {
        IssuerGateStateFixture gate = new IssuerGateStateFixture();
        (TrexV5TrustRule rule, TrexV5TrustTracker tracker) = _unsealedReference(address(gate), true);
        require(!adapter.trustProfile().full, "unsealed descriptor");

        suite.setPaused(true);
        gate.seal(adapter, address(rule), address(tracker));
        TrustKernelTypes.ProfileDescriptor memory descriptor = adapter.trustProfile();
        require(descriptor.profileId == TrustKernelTypes.PROFILE_ERC3643_VERIFIED_FULL, "Full identifier");
        require(descriptor.profileKind == TrustKernelTypes.ProfileKind.VERIFIED_FULL && descriptor.full, "live seal");

        gate.setLiveSeal(false);
        require(!adapter.trustProfile().full, "governor rejected the seal");
        gate.setLiveSeal(true);
        require(adapter.trustProfile().full, "governor confirms the seal again");

        suite.detachTrackerBinding();
        require(!adapter.trustProfile().full, "stale tracker binding");
    }

    function testReleaseToSameHolderAfterReplacement() public {
        _holding(TrustKernelTypes.HoldingKind.ISSUE, INVESTOR, address(0), 10, 1);
        (bytes32 root, uint64 epoch) = adapter.dependencyState();
        TrustKernelTypes.ActionRequest memory seize;
        seize.domain = TrustKernelTypes.DOMAIN;
        seize.action = TrustKernelTypes.ActionKind.SEIZE;
        seize.caseId = keccak256("CUSTODY");
        seize.subject = INVESTOR;
        seize.source = INVESTOR;
        seize.destination = address(adapter);
        seize.custodian = address(adapter);
        seize.amount = 4;
        seize.provenanceCommitment = BASIS;
        seize.authorityRef = AUTHORITY;
        seize.authorityEpoch = 1;
        seize.dependencyRoot = root;
        seize.dependencyEpoch = epoch;
        seize.nonce = 1;
        seize.validBefore = uint48(block.timestamp + 1);
        seize.actionId = adapter.deriveActionId(seize);
        adapter.executeRegulatoryAction(seize);
        require(adapter.ordinaryTransferLimit(address(adapter)) == 0, "custody capacity");

        _holding(TrustKernelTypes.HoldingKind.REKEY, INVESTOR, REPLACEMENT, 1, 2);
        TrustKernelTypes.ReversalRequest memory release;
        release.domain = TrustKernelTypes.DOMAIN;
        release.reversal = TrustKernelTypes.ReversalKind.RELEASE;
        release.actionId = seize.actionId;
        release.destination = REPLACEMENT;
        release.provenanceCommitment = BASIS;
        release.authorityRef = AUTHORITY;
        release.authorityEpoch = 1;
        release.dependencyRoot = root;
        release.dependencyEpoch = epoch;
        release.nonce = 2;
        release.validBefore = uint48(block.timestamp + 1);
        release.reversalId = adapter.deriveReversalId(release);
        TrustKernelTypes.ReversalRequest memory explicitPrior =
            _overlayReversal(seize.actionId, TrustKernelTypes.ReversalKind.RELEASE, AUTHORITY, INVESTOR, 2);
        _expectReversalReason(explicitPrior, 6);
        suite.register(REPLACEMENT, address(778));
        (bool accepted, bytes memory response) =
            address(adapter).call(abi.encodeCall(adapter.executeRegulatoryReversal, (release)));
        bytes memory expected = abi.encodeWithSelector(IERCTrustKernel.TrustRejected.selector, release.reversalId, 101);
        require(!accepted && keccak256(response) == keccak256(expected), "different return holder");
        require(suite.balanceOf(address(adapter)) == 4, "custody held after rejection");
        suite.register(REPLACEMENT, IDENTITY);
        adapter.executeRegulatoryReversal(release);

        TrustKernelTypes.Receipt memory receipt = adapter.receipt(release.reversalId);
        require(receipt.destination == REPLACEMENT && receipt.source == address(adapter), "return receipt");
        require(suite.balanceOf(REPLACEMENT) == 10 && suite.balanceOf(address(adapter)) == 0, "return destination");
    }

    function testConcurrentOverlaysMirrorAggregateAndLastRestriction() public {
        _holding(TrustKernelTypes.HoldingKind.ISSUE, INVESTOR, address(0), 250, 1);
        bytes32 first = _overlayAction(TrustKernelTypes.ActionKind.FREEZE, 100, 41);
        bytes32 second = _overlayAction(TrustKernelTypes.ActionKind.FREEZE, 200, 42);
        require(suite.getFrozenTokens(INVESTOR) == 250, "upstream balance bounds the mirror");
        _reverse(first, TrustKernelTypes.ReversalKind.UNFREEZE, AUTHORITY, address(0), 43);
        require(suite.getFrozenTokens(INVESTOR) == 200, "second target survives");
        require(adapter.actionRecord(second).lifecycle == TrustKernelTypes.Lifecycle.APPLIED, "second case is live");

        bytes32 restrictionA = _overlayAction(TrustKernelTypes.ActionKind.RESTRICT, 0, 44);
        bytes32 restrictionB = _overlayAction(TrustKernelTypes.ActionKind.RESTRICT, 0, 45);
        _reverse(restrictionA, TrustKernelTypes.ReversalKind.UNRESTRICT, AUTHORITY, address(0), 46);
        require(suite.isFrozen(INVESTOR), "other restriction keeps the upstream flag");
        _reverse(restrictionB, TrustKernelTypes.ReversalKind.UNRESTRICT, AUTHORITY, address(0), 47);
        require(!suite.isFrozen(INVESTOR), "last restriction clears the upstream flag");
    }

    function testReversalChecksShapeBeforeEffectAndRequiresCaseAuthority() public {
        _holding(TrustKernelTypes.HoldingKind.ISSUE, INVESTOR, address(0), 10, 1);
        bytes32 first = _overlayAction(TrustKernelTypes.ActionKind.FREEZE, 4, 51);
        bytes32 otherAuthority = keccak256("OTHER-AUTHORITY");
        adapter.configureAuthority(otherAuthority, address(this), true);
        TrustKernelTypes.ReversalRequest memory invalid =
            _overlayReversal(first, TrustKernelTypes.ReversalKind.UNFREEZE, otherAuthority, address(0), 52);
        _expectReversalReason(invalid, 17);
        invalid =
            _overlayReversal(bytes32(uint256(55)), TrustKernelTypes.ReversalKind.UNFREEZE, AUTHORITY, INVESTOR, 53);
        _expectReversalReason(invalid, 6);
        _reverse(first, TrustKernelTypes.ReversalKind.UNFREEZE, AUTHORITY, address(0), 54);
        require(suite.getFrozenTokens(INVESTOR) == 0, "right authority can still reverse");
    }

    function _overlayAction(TrustKernelTypes.ActionKind kind, uint256 amount, uint256 nonce)
        private
        returns (bytes32 actionId)
    {
        TrustKernelTypes.ActionRequest memory request;
        (request.dependencyRoot, request.dependencyEpoch) = adapter.dependencyState();
        request.domain = TrustKernelTypes.DOMAIN;
        request.action = kind;
        request.subject = INVESTOR;
        request.source = INVESTOR;
        request.amount = amount;
        request.caseId = keccak256(abi.encode("overlay", nonce));
        request.authorityRef = AUTHORITY;
        request.authorityEpoch = 1;
        request.provenanceCommitment = BASIS;
        request.nonce = nonce;
        request.validBefore = uint48(block.timestamp + 1);
        actionId = adapter.deriveActionId(request);
        request.actionId = actionId;
        adapter.executeRegulatoryAction(request);
    }

    function _overlayReversal(
        bytes32 actionId,
        TrustKernelTypes.ReversalKind kind,
        bytes32 authority,
        address destination,
        uint256 nonce
    ) private view returns (TrustKernelTypes.ReversalRequest memory request) {
        (request.dependencyRoot, request.dependencyEpoch) = adapter.dependencyState();
        request.domain = TrustKernelTypes.DOMAIN;
        request.actionId = actionId;
        request.reversal = kind;
        request.destination = destination;
        request.authorityRef = authority;
        request.authorityEpoch = 1;
        request.provenanceCommitment = BASIS;
        request.nonce = nonce;
        request.validBefore = uint48(block.timestamp + 1);
        request.reversalId = adapter.deriveReversalId(request);
    }

    function _reverse(
        bytes32 actionId,
        TrustKernelTypes.ReversalKind kind,
        bytes32 authority,
        address destination,
        uint256 nonce
    ) private {
        TrustKernelTypes.ReversalRequest memory request =
            _overlayReversal(actionId, kind, authority, destination, nonce);
        require(adapter.executeRegulatoryReversal(request) != bytes32(0), "reversal receipt");
    }

    function _expectReversalReason(TrustKernelTypes.ReversalRequest memory request, uint16 reason) private {
        (bool accepted, bytes memory response) =
            address(adapter).call(abi.encodeCall(adapter.executeRegulatoryReversal, (request)));
        bytes memory expected =
            abi.encodeWithSelector(IERCTrustKernel.TrustInvalidCommand.selector, request.reversalId, reason);
        require(!accepted && keccak256(response) == keccak256(expected), "reversal failure reason");
        require(adapter.receipt(request.reversalId).receiptHash == bytes32(0), "no rejected reversal receipt");
    }

    function testSealRejectsSwappedAndDuplicateModuleRoles() public {
        (TrexV5TrustRule rule, TrexV5TrustTracker tracker) = _unsealedReference(address(this), false);
        _expectInvalidSeal(address(tracker), address(rule));

        TrexV5TrustRule first = new TrexV5TrustRule(address(adapter), address(suite));
        TrexV5TrustRule second = new TrexV5TrustRule(address(adapter), address(suite));
        suite.connect(adapter, first, TrexV5TrustTracker(address(second)));
        _expectInvalidSeal(address(first), address(second));
    }

    function testSealClassifiesMalformedModuleAsInvalidSeal() public {
        suite = new TrexV5AdapterFixture();
        adapter = new ERC3643V5Adapter(address(suite), address(this), false);
        UnidentifiedModuleFixture unknown = new UnidentifiedModuleFixture();
        TrexV5TrustTracker tracker = new TrexV5TrustTracker(address(adapter), address(suite));
        suite.connect(adapter, TrexV5TrustRule(address(unknown)), tracker);
        suite.register(address(adapter), address(999));
        _expectInvalidSeal(address(unknown), address(tracker));
    }

    function testPartialManifestBindsTheObservedDependencyRoot() public view {
        address rule = adapter.ruleModule();
        address tracker = adapter.trackerModule();
        (bytes32 root,) = adapter.dependencyState();
        bytes32 importHash = keccak256(abi.encode(new TrexV5ProfileTypes.ImportEntry[](0)));
        bytes32 expected = keccak256(
            abi.encode(
                address(suite),
                address(suite).codehash,
                rule,
                rule.codehash,
                tracker,
                tracker.codehash,
                root,
                TrexV5Sealing.Configuration(BASIS, 0, 0, 0, 0),
                importHash
            )
        );
        require(adapter.trustProfile().manifestHash == expected, "bind observed dependencies");
    }

    function testHoldingWaitsForStableIssuerGate() public {
        IssuerGateStateFixture gate = new IssuerGateStateFixture();
        (TrexV5TrustRule rule, TrexV5TrustTracker tracker) = _unsealedReference(address(gate), true);
        suite.setPaused(true);
        gate.seal(adapter, address(rule), address(tracker));
        gate.configure(adapter, ISSUER, address(this));
        TrustKernelTypes.HoldingRequest memory request =
            _request(TrustKernelTypes.HoldingKind.ISSUE, INVESTOR, address(0), 10, 1);

        gate.setIssuerGateActive(true);
        (bool ok, bytes memory data) = address(adapter).call(abi.encodeCall(adapter.executeHoldingOperation, (request)));
        require(!ok && data.length == 4 && bytes4(data) == TrustReentrancy.selector, "issuer gate is active");
        require(
            suite.totalSupply() == 0 && adapter.holdingReceiptHash(request.operationId) == bytes32(0),
            "no holding effects"
        );
        gate.setIssuerGateActive(false);
        require(
            adapter.executeHoldingOperation(request) != bytes32(0) && suite.totalSupply() == 10, "same valid request"
        );
    }

    function testHoldingChecksBothSidesOfTheModuleBinding() public {
        suite.detachTrackerBinding();
        TrustKernelTypes.HoldingRequest memory request =
            _request(TrustKernelTypes.HoldingKind.ISSUE, INVESTOR, address(0), 10, 1);
        _expectOperationalFailure(abi.encodeCall(adapter.executeHoldingOperation, (request)), 300);
        require(adapter.holdingReceiptHash(request.operationId) == bytes32(0), "no receipt");
    }

    function testOwnershipRefusalKeepsTheHoldingRequestAvailable() public {
        TrustKernelTypes.HoldingRequest memory request =
            _request(TrustKernelTypes.HoldingKind.ISSUE, INVESTOR, address(0), 10, 1);
        suite.setLegacyFrozen(INVESTOR, 1);
        _expectOperationalFailure(abi.encodeCall(adapter.executeHoldingOperation, (request)), 304);
        require(
            suite.totalSupply() == 0 && adapter.holdingReceiptHash(request.operationId) == bytes32(0),
            "no holding effects"
        );
        suite.setLegacyFrozen(INVESTOR, 0);
        require(
            adapter.executeHoldingOperation(request) != bytes32(0) && suite.totalSupply() == 10, "same valid request"
        );
    }

    function testRecoverRequiresAnotherHolderInBothPaths() public {
        _holding(TrustKernelTypes.HoldingKind.ISSUE, INVESTOR, address(0), 10, 1);
        TrustKernelTypes.ActionRequest memory direct = _recoveryAction(keccak256("DIRECT_RECOVERY"), INVESTOR, 2, 1);
        _expectSameHolderRecoveryDenied(direct);
        suite.register(REPLACEMENT, address(778));
        require(adapter.executeRegulatoryAction(direct) != bytes32(0), "direct different holder");
        require(suite.balanceOf(INVESTOR) == 8 && suite.balanceOf(REPLACEMENT) == 2, "direct balances");

        bytes32 caseId = keccak256("CUSTODY_RECOVERY");
        TrustKernelTypes.ActionRequest memory seize = _recoveryAction(caseId, INVESTOR, 4, 2);
        seize.action = TrustKernelTypes.ActionKind.SEIZE;
        seize.destination = address(adapter);
        seize.custodian = address(adapter);
        seize.entitlementCommitment = bytes32(0);
        seize.actionId = adapter.deriveActionId(seize);
        adapter.executeRegulatoryAction(seize);

        TrustKernelTypes.ActionRequest memory custody = _recoveryAction(caseId, address(adapter), 4, 3);
        suite.register(INVESTOR, address(779));
        suite.register(REPLACEMENT, IDENTITY);
        _expectSameHolderRecoveryDenied(custody);
        require(suite.balanceOf(address(adapter)) == 4 && suite.balanceOf(REPLACEMENT) == 2, "custody held");

        suite.register(REPLACEMENT, address(778));
        require(adapter.executeRegulatoryAction(custody) != bytes32(0), "custody different holder");
        require(suite.balanceOf(address(adapter)) == 0 && suite.balanceOf(REPLACEMENT) == 6, "custody balances");
    }

    function testPartialResyncRequiresBothOwnedFreezeValues() public {
        _holding(TrustKernelTypes.HoldingKind.ISSUE, INVESTOR, address(0), 10, 1);
        bytes memory sync = abi.encodeCall(adapter.resynchroniseFrozen, (INVESTOR));
        suite.setLegacyFrozen(INVESTOR, 1);
        _expectOperationalFailure(sync, 304);
        require(suite.getFrozenTokens(INVESTOR) == 1, "external frozen amount");
        suite.setLegacyFrozen(INVESTOR, 0);
        suite.setLegacyRestriction(INVESTOR, true);
        _expectOperationalFailure(sync, 304);
        require(suite.isFrozen(INVESTOR), "external address freeze");
        suite.setLegacyRestriction(INVESTOR, false);
        require(adapter.resynchroniseFrozen(INVESTOR) == 0, "owned state resynchronises");
    }

    function testPartialImportChecksDeclaredStateBeforeOpeningCase() public {
        (TrexV5TrustRule rule, TrexV5TrustTracker tracker) = _unsealedReference(address(this), false);
        TrexV5ProfileTypes.ImportEntry[] memory entries = new TrexV5ProfileTypes.ImportEntry[](1);
        entries[0] = TrexV5ProfileTypes.ImportEntry(INVESTOR, 0, true, AUTHORITY);
        TrexV5Sealing.Configuration memory config = TrexV5Sealing.Configuration(BASIS, 0, 0, 0, 0);
        _expectOperationalFailure(
            abi.encodeCall(adapter.activateSeal, (address(rule), address(tracker), config, entries)), 303
        );
        require(adapter.trustProfile().manifestHash == bytes32(0), "no seal after mismatched import");

        suite.setLegacyRestriction(INVESTOR, true);
        adapter.activateSeal(address(rule), address(tracker), config, entries);
        require(adapter.isRestricted(INVESTOR) && !adapter.trustProfile().full, "owned imported restriction");
        bytes32 tag = keccak256("ERC-TRUST/v3/erc3643-partial/import");
        require(tag == TrustKernelTypes.ERC3643_PARTIAL_IMPORT_TAG, "generated reference import tag");
        bytes32 caseId = keccak256(
            abi.encode(
                TrustKernelTypes.DOMAIN,
                tag,
                keccak256(abi.encode(entries)),
                INVESTOR,
                uint8(TrustKernelTypes.CaseFamily.RESTRICT)
            )
        );
        bytes32 head = keccak256(abi.encode(TrustKernelTypes.DOMAIN, tag, caseId));
        require(adapter.actionRecord(head).authorityRef == AUTHORITY, "import declares case authority");
        bytes32 otherAuthority = keccak256("OTHER-IMPORT-AUTHORITY");
        adapter.configureAuthority(AUTHORITY, address(this), true);
        adapter.configureAuthority(otherAuthority, address(this), true);
        _expectReversalReason(
            _overlayReversal(head, TrustKernelTypes.ReversalKind.UNRESTRICT, otherAuthority, address(0), 61), 17
        );
        _reverse(head, TrustKernelTypes.ReversalKind.UNRESTRICT, AUTHORITY, address(0), 62);
        require(!suite.isFrozen(INVESTOR), "the designated authority may close the imported case");
    }

    function testHoldingChecksDomainBeforeDerivedIdentifier() public {
        vm.chainId(31_337);
        TrustKernelTypes.HoldingRequest memory request =
            _request(TrustKernelTypes.HoldingKind.ISSUE, INVESTOR, address(0), 10, 1);
        bytes32 id = request.operationId;
        request.operationId = bytes32(0);
        request.domain = bytes32(0);
        _expectHoldingFailure(request, IERCTrustKernel.TrustInvalidCommand.selector, 1);
        request.domain = TrustKernelTypes.DOMAIN;
        _expectHoldingFailure(request, IERCTrustKernel.TrustInvalidCommand.selector, 2);

        request.operationId = id;
        request.amount = 11;
        _expectHoldingFailure(request, IERCTrustKernel.TrustInvalidCommand.selector, 2);

        request.amount = 10;
        vm.chainId(31_338);
        _expectHoldingFailure(request, IERCTrustKernel.TrustInvalidCommand.selector, 2);
        vm.chainId(31_337);
        require(adapter.executeHoldingOperation(request) != bytes32(0), "valid request with the same nonce");
        require(suite.balanceOf(INVESTOR) == 10, "issued balance");
    }

    function testTypedExecutionRejectsWhileTheMovementLockIsHeld() public {
        TrustKernelTypes.HoldingRequest memory request =
            _request(TrustKernelTypes.HoldingKind.ISSUE, INVESTOR, address(0), 1, 1);
        bytes32 lockSlot = bytes32(uint256(13));
        bytes32 unlocked = vm.load(address(adapter), lockSlot);
        require((uint256(unlocked) & 0xff) == 0, "expected unlocked adapter");
        vm.store(address(adapter), lockSlot, unlocked | bytes32(uint256(1)));

        (bool accepted, bytes memory response) =
            address(adapter).call(abi.encodeCall(adapter.executeHoldingOperation, (request)));
        require(!accepted && bytes4(response) == TrustReentrancy.selector, "active movement lock");
        require(suite.totalSupply() == 0 && adapter.holdingReceiptHash(request.operationId) == 0, "no holding effect");

        vm.store(address(adapter), lockSlot, unlocked);
        require(adapter.executeHoldingOperation(request) != bytes32(0), "available after the lock clears");
    }

    function testRekeyChecksBothWalletRolesAndRegulation() public {
        _holding(TrustKernelTypes.HoldingKind.ISSUE, INVESTOR, address(0), 10, 1);
        _holding(TrustKernelTypes.HoldingKind.ISSUE, REPLACEMENT, address(0), 10, 2);
        (bytes32 root, uint64 epoch) = adapter.dependencyState();
        TrustKernelTypes.ActionRequest memory restrictRequest;
        restrictRequest.domain = TrustKernelTypes.DOMAIN;
        restrictRequest.action = TrustKernelTypes.ActionKind.RESTRICT;
        restrictRequest.caseId = keccak256("REKEY_RESTRICTION");
        restrictRequest.subject = INVESTOR;
        restrictRequest.source = INVESTOR;
        restrictRequest.provenanceCommitment = BASIS;
        restrictRequest.authorityRef = AUTHORITY;
        restrictRequest.authorityEpoch = 1;
        restrictRequest.dependencyRoot = root;
        restrictRequest.dependencyEpoch = epoch;
        restrictRequest.nonce = 1;
        restrictRequest.validBefore = uint48(block.timestamp + 1);
        restrictRequest.actionId = adapter.deriveActionId(restrictRequest);
        adapter.executeRegulatoryAction(restrictRequest);

        bytes4 invalid = IERCTrustKernel.TrustInvalidCommand.selector;
        _expectHoldingFailure(
            _request(TrustKernelTypes.HoldingKind.REKEY, INVESTOR, address(adapter), 1, 3), invalid, 6
        );
        _expectHoldingFailure(
            _request(TrustKernelTypes.HoldingKind.REKEY, address(adapter), INVESTOR, 1, 3), invalid, 6
        );
        _expectHoldingFailure(_request(TrustKernelTypes.HoldingKind.REKEY, INVESTOR, REPLACEMENT, 1, 3), invalid, 14);
        _expectHoldingFailure(_request(TrustKernelTypes.HoldingKind.REKEY, REPLACEMENT, INVESTOR, 1, 3), invalid, 14);
        require(suite.balanceOf(INVESTOR) == 10 && suite.balanceOf(REPLACEMENT) == 10, "unmoved wallets");
    }

    function testIssueSeparatesAssessmentDenialsAndFailures() public {
        TrustKernelTypes.HoldingRequest memory issue =
            _request(TrustKernelTypes.HoldingKind.ISSUE, INVESTOR, address(0), 10, 1);
        bytes4 rejected = IERCTrustKernel.TrustRejected.selector;
        bytes4 operational = IERCTrustKernel.TrustOperationalFailure.selector;

        suite.setAssessment(false, true, false);
        suite.register(INVESTOR, address(0));
        _expectHoldingFailure(issue, rejected, 101);
        suite.register(INVESTOR, IDENTITY);
        _expectHoldingFailure(issue, operational, 403);

        suite.setAssessment(false, false, true);
        _expectHoldingFailure(issue, rejected, 100);
        suite.setAssessment(true, false, true);
        _expectHoldingFailure(issue, operational, 402);

        suite.setAssessment(false, true, false);
        suite.register(address(adapter), address(0));
        _expectHoldingFailure(
            _request(TrustKernelTypes.HoldingKind.ISSUE, address(adapter), address(0), 1, 1), operational, 405
        );
        require(suite.totalSupply() == 0, "no refused issuance");
        suite.setAssessment(false, false, false);
        require(adapter.executeHoldingOperation(issue) != bytes32(0), "issued after policy recovers");
    }

    function testIssuanceFailureRollsBackMovementAndNonce() public {
        TrustKernelTypes.HoldingRequest memory issue =
            _request(TrustKernelTypes.HoldingKind.ISSUE, INVESTOR, address(0), 10, 1);
        bytes4 operational = IERCTrustKernel.TrustOperationalFailure.selector;
        suite.setMintBehavior(TrexV5AdapterFixture.MintBehavior.Refuse);
        _expectHoldingFailure(issue, operational, 400);
        suite.setMintBehavior(TrexV5AdapterFixture.MintBehavior.NoNotification);
        _expectHoldingFailure(issue, operational, 401);
        suite.setMintBehavior(TrexV5AdapterFixture.MintBehavior.WrongBalance);
        _expectHoldingFailure(issue, operational, 401);
        require(suite.balanceOf(INVESTOR) == 0 && suite.totalSupply() == 0, "rolled-back issuance");
        require(adapter.holdingReceiptHash(issue.operationId) == bytes32(0), "no failed receipt");

        suite.setMintBehavior(TrexV5AdapterFixture.MintBehavior.Normal);
        require(adapter.executeHoldingOperation(issue) != bytes32(0), "same valid request after rollback");
        require(suite.balanceOf(INVESTOR) == 10 && suite.totalSupply() == 10, "one issuance");
    }

    function testPausedRekeyLeavesTheRequestAvailable() public {
        _holding(TrustKernelTypes.HoldingKind.ISSUE, INVESTOR, address(0), 10, 1);
        TrustKernelTypes.HoldingRequest memory rekey =
            _request(TrustKernelTypes.HoldingKind.REKEY, INVESTOR, REPLACEMENT, 1, 2);
        suite.setPaused(true);
        _expectHoldingFailure(rekey, IERCTrustKernel.TrustOperationalFailure.selector, 404);
        require(suite.balanceOf(INVESTOR) == 10 && suite.balanceOf(REPLACEMENT) == 0, "paused wallet balances");
        require(adapter.holdingReceiptHash(rekey.operationId) == bytes32(0), "no receipt while paused");

        suite.setPaused(false);
        require(adapter.executeHoldingOperation(rekey) != bytes32(0), "same valid request after pause");
        require(suite.balanceOf(INVESTOR) == 0 && suite.balanceOf(REPLACEMENT) == 10, "whole balance replaced");
    }

    function _recoveryAction(bytes32 caseId, address source, uint256 amount, uint256 nonce)
        private
        view
        returns (TrustKernelTypes.ActionRequest memory request)
    {
        (bytes32 root, uint64 epoch) = adapter.dependencyState();
        request.domain = TrustKernelTypes.DOMAIN;
        request.action = TrustKernelTypes.ActionKind.RECOVER;
        request.caseId = caseId;
        request.subject = INVESTOR;
        request.source = source;
        request.destination = REPLACEMENT;
        request.amount = amount;
        request.provenanceCommitment = BASIS;
        request.entitlementCommitment = keccak256(abi.encode(caseId));
        request.authorityRef = AUTHORITY;
        request.authorityEpoch = 1;
        request.dependencyRoot = root;
        request.dependencyEpoch = epoch;
        request.nonce = nonce;
        request.validBefore = uint48(block.timestamp + 1);
        request.actionId = adapter.deriveActionId(request);
    }

    function _expectSameHolderRecoveryDenied(TrustKernelTypes.ActionRequest memory request) private {
        (bool ok, bytes memory response) =
            address(adapter).call(abi.encodeCall(adapter.executeRegulatoryAction, (request)));
        bytes memory expected = abi.encodeWithSelector(IERCTrustKernel.TrustRejected.selector, request.actionId, 101);
        require(!ok && keccak256(response) == keccak256(expected), "same holder recovery");
    }

    function _unsealedReference(address governor, bool full)
        private
        returns (TrexV5TrustRule rule, TrexV5TrustTracker tracker)
    {
        suite = new TrexV5AdapterFixture();
        adapter = new ERC3643V5Adapter(address(suite), governor, full);
        rule = new TrexV5TrustRule(address(adapter), address(suite));
        tracker = new TrexV5TrustTracker(address(adapter), address(suite));
        suite.connect(adapter, rule, tracker);
        suite.register(INVESTOR, IDENTITY);
        suite.register(REPLACEMENT, IDENTITY);
        suite.register(address(adapter), address(999));
    }

    function _expectInvalidSeal(address rule, address tracker) private {
        _expectOperationalFailure(
            abi.encodeCall(
                adapter.activateSeal,
                (rule, tracker, TrexV5Sealing.Configuration(BASIS, 0, 0, 0, 0), new TrexV5ProfileTypes.ImportEntry[](0))
            ),
            302
        );
    }

    function _expectHoldingFailure(TrustKernelTypes.HoldingRequest memory request, bytes4 selector, uint16 expected)
        private
    {
        (bool ok, bytes memory data) = address(adapter).call(abi.encodeCall(adapter.executeHoldingOperation, (request)));
        uint256 expectedLength = selector == IERCTrustKernel.TrustOperationalFailure.selector ? 100 : 68;
        require(!ok && data.length == expectedLength && bytes4(data) == selector, "holding failure type");
        bytes32 id;
        uint256 reason;
        assembly ("memory-safe") {
            id := mload(add(data, 0x24))
            reason := mload(add(data, 0x44))
        }
        require(id == request.operationId && reason == expected, "holding failure reason");
    }

    function _expectOperationalFailure(bytes memory payload, uint16 expected) private {
        (bool ok, bytes memory data) = address(adapter).call(payload);
        require(
            !ok && data.length == 100 && bytes4(data) == IERCTrustKernel.TrustOperationalFailure.selector,
            "operational failure"
        );
        uint256 reason;
        assembly ("memory-safe") { reason := mload(add(data, 0x44)) }
        require(reason == expected, "operational failure reason");
    }

    function _request(TrustKernelTypes.HoldingKind kind, address account, address to, uint256 amount, uint256 nonce)
        private
        view
        returns (TrustKernelTypes.HoldingRequest memory request)
    {
        (bytes32 root, uint64 epoch) = adapter.dependencyState();
        request = TrustKernelTypes.HoldingRequest({
            domain: TrustKernelTypes.DOMAIN,
            operationId: bytes32(0),
            operation: kind,
            account: account,
            counterparty: to,
            amount: amount,
            dependencyRoot: root,
            dependencyEpoch: epoch,
            referenceCommitment: BASIS,
            authorityRef: ISSUER,
            authorityEpoch: 1,
            nonce: nonce,
            validAfter: 0,
            validBefore: uint48(block.timestamp + 1)
        });
        request.operationId = adapter.deriveHoldingOperationId(request);
    }

    function _holding(TrustKernelTypes.HoldingKind kind, address account, address to, uint256 amount, uint256 nonce)
        private
    {
        TrustKernelTypes.HoldingRequest memory request = _request(kind, account, to, amount, nonce);
        bytes32 receiptHash = adapter.executeHoldingOperation(request);
        require(
            receiptHash != bytes32(0) && adapter.holdingReceiptHash(request.operationId) == receiptHash,
            "holding receipt"
        );
        (bool replay, bytes memory response) =
            address(adapter).call(abi.encodeCall(adapter.executeHoldingOperation, (request)));
        require(
            !replay && response.length >= 4 && bytes4(response) == IERCTrustKernel.TrustReplay.selector,
            "holding replay"
        );
    }
}
