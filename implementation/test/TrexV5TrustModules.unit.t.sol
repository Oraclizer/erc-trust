// SPDX-License-Identifier: BSD-3-Clause
pragma solidity 0.8.36;

import {Vm} from "./TrustTestBase.t.sol";
import {
    ITrexV5ModuleEndpoint,
    TrexV5Movement,
    TrexV5MovementKind,
    TrexV5TrustModule,
    TrexV5TrustRule,
    TrexV5TrustTracker
} from "../src/profiles/TrexV5TrustModules.sol";
import {TrexV5EmptyIdentityFactory} from "../src/profiles/TrexV5EmptyIdentityFactory.sol";

contract ModuleEndpointFixture is ITrexV5ModuleEndpoint {
    mapping(address => bool) public isRestricted;
    mapping(address => uint256) public senderLimit;
    bytes32 private _expected;

    function setRestriction(address account, bool restricted) external {
        isRestricted[account] = restricted;
    }

    function setSenderLimit(address account, uint256 limit) external {
        senderLimit[account] = limit;
    }

    function ordinaryTransferLimit(address account) external view returns (uint256) {
        return isRestricted[account] ? 0 : senderLimit[account];
    }

    function record(address from, address to, uint256 amount, uint8 kind) external {
        _expected = keccak256(abi.encode(from, to, amount, kind));
    }

    function consumeMovement(address from, address to, uint256 amount, uint8 kind) external returns (bool) {
        if (_expected != keccak256(abi.encode(from, to, amount, kind))) return false;
        delete _expected;
        return true;
    }
}

contract TrexV5TrustModulesTest {
    Vm private constant vm = Vm(address(uint160(uint256(keccak256("hevm cheat code")))));
    address private constant SENDER = address(101);
    address private constant RECIPIENT = address(102);

    ModuleEndpointFixture private endpoint;
    TrexV5TrustRule private rule;
    TrexV5TrustTracker private tracker;

    function setUp() public {
        endpoint = new ModuleEndpointFixture();
        rule = new TrexV5TrustRule(address(endpoint), address(this));
        tracker = new TrexV5TrustTracker(address(endpoint), address(this));
        rule.bindCompliance(address(this));
        tracker.bindCompliance(address(this));
    }

    function testRuleUsesSenderCapacityAndBothRestrictions() public {
        TrexV5Movement memory movement = _movement(SENDER, RECIPIENT, 4, 1);
        endpoint.setSenderLimit(SENDER, 3);
        require(rule.allowedAmount(movement) == 3, "sender capacity");

        endpoint.setRestriction(SENDER, true);
        require(rule.allowedAmount(movement) == 0, "sender restriction");
        endpoint.setRestriction(SENDER, false);

        endpoint.setRestriction(RECIPIENT, true);
        require(rule.allowedAmount(movement) == 0, "recipient restriction");
        movement.fromWallet = bytes32(0);
        movement.kind = TrexV5MovementKind.MINT;
        require(rule.allowedAmount(movement) == 0, "issuance restriction");

        endpoint.setRestriction(RECIPIENT, false);
        require(rule.allowedAmount(movement) == type(uint256).max, "ordinary issuance");
    }

    function testTrackerConsumesOneExactRecord() public {
        uint8 kind = TrexV5MovementKind.FORCED_TRANSFER;
        endpoint.record(SENDER, RECIPIENT, 4, kind);
        TrexV5Movement memory movement = _movement(SENDER, RECIPIENT, 3, kind);

        _expectTrackerError(movement, TrexV5TrustTracker.UnrecordedMovement.selector);
        movement.amountMax = 4;
        tracker.afterTransfer(movement);
        _expectTrackerError(movement, TrexV5TrustTracker.UnrecordedMovement.selector);
    }

    function testTrackerDistinguishesOrdinaryUnknownAndDelegatedMovements() public {
        TrexV5Movement memory movement = _movement(SENDER, RECIPIENT, 1, 1);
        tracker.afterTransfer(movement);
        movement.kind = 255;
        tracker.afterTransfer(movement);
        movement.kind = TrexV5MovementKind.DELEGATION;
        _expectTrackerError(movement, TrexV5TrustTracker.DelegationDisabled.selector);
    }

    function testOnlyBoundComplianceCanNotifyTracker() public {
        TrexV5Movement memory movement = _movement(SENDER, RECIPIENT, 1, 1);
        vm.prank(SENDER);
        _expectTrackerError(movement, TrexV5TrustModule.UnauthorizedCompliance.selector);

        tracker.unbindCompliance(address(this));
        _expectTrackerError(movement, TrexV5TrustModule.UnauthorizedCompliance.selector);
        tracker.bindCompliance(address(this));
        tracker.afterTransfer(movement);
    }

    function testEmptyFactoryReturnsNoIdentity() public {
        TrexV5EmptyIdentityFactory factory = new TrexV5EmptyIdentityFactory();
        require(factory.getIdentity(abi.encode(SENDER)) == address(0), "identity");
        (address identity, uint8 status) = factory.getIdentityIncludingRevoked(abi.encode(RECIPIENT));
        require(identity == address(0) && status == 0, "identity status");
        require(factory.identityTypeOf(SENDER) == 0, "identity type");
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

    function _expectTrackerError(TrexV5Movement memory movement, bytes4 selector) private {
        (bool ok, bytes memory data) = address(tracker).call(abi.encodeCall(tracker.afterTransfer, (movement)));
        require(!ok && data.length >= 4 && bytes4(data) == selector, "tracker reversal");
    }
}
