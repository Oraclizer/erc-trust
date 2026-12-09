// SPDX-License-Identifier: BSD-3-Clause
pragma solidity 0.8.36;

import {TrustTestBase} from "./TrustTestBase.t.sol";
import {TrustToken} from "../src/TrustToken.sol";
import {IERCTrustKernel, TrustKernelTypes} from "../src/generated/IERCTrustKernel.sol";
import {MockHolderJudgment} from "./mocks/MockHolderJudgment.sol";

contract TrustHoldingFuzzTest is TrustTestBase {
    address internal constant LOST_WALLET = address(0xB01D);
    address internal constant NEW_WALLET = address(0xB02D);

    function setUp() public override {
        super.setUp();
        MockHolderJudgment judge = new MockHolderJudgment(keccak256("FUZZ-JUDGE"));
        judge.setHolder(LOST_WALLET, 1);
        judge.setHolder(NEW_WALLET, 1);
        token = new TrustToken(
            "ERC-TRUST Reference",
            "TRUST",
            18,
            address(this),
            address(this),
            INITIAL_SUPPLY,
            AUTHORITY_REF,
            address(this),
            address(dependency),
            address(judge),
            address(dependency),
            address(dependency),
            SCHEMA
        );
        _registerIssuer();
    }

    /// @dev An issue adds exactly its amount; a redemption within the ordinary capacity removes exactly its
    ///      amount and one above it is reason 15 with nothing changed; the frozen target is untouched.
    function testFuzzIssueAndRedeemKeepTheSupplyAccounting(uint96 issued, uint96 frozen, uint96 redeemed) external {
        uint256 issueAmount = uint256(issued) + 1;
        token.executeHoldingOperation(
            _holding(TrustKernelTypes.HoldingKind.ISSUE, address(this), address(0), issueAmount, 1)
        );
        uint256 balance = INITIAL_SUPPLY + issueAmount;
        _assertEq(token.totalSupply(), balance, "issue adds its amount");
        _assertEq(token.balanceOf(address(this)), balance, "to the account");

        uint256 target = uint256(frozen) + 1;
        TrustKernelTypes.ActionRequest memory freeze = _request(TrustKernelTypes.ActionKind.FREEZE, 2, target);
        token.executeRegulatoryAction(freeze);
        uint256 capacity = target >= balance ? 0 : balance - target;
        uint256 amount = uint256(redeemed) + 1;
        bytes memory call = abi.encodeCall(
            token.executeHoldingOperation,
            (_holding(TrustKernelTypes.HoldingKind.REDEEM, address(this), address(0), amount, 3))
        );
        if (amount <= capacity) {
            (bool ok,) = _call(call);
            _assert(ok, "a redemption within the ordinary capacity applies");
            _assertEq(token.totalSupply(), balance - amount, "redemption removes its amount");
            _assertEq(token.balanceOf(address(this)), balance - amount, "from the account");
        } else {
            _expectInvalid(call, 15, "a redemption above the ordinary capacity");
            _assertEq(token.totalSupply(), balance, "nothing changed");
        }
        _assertEq(
            token.getFrozenTokens(address(this)),
            target > token.balanceOf(address(this)) ? token.balanceOf(address(this)) : target,
            "the frozen target is untouched"
        );
    }

    /// @dev A replacement moves the whole balance at execution when it is at least the request amount, and
    ///      is reason 15 otherwise; the supply never changes.
    function testFuzzRekeyMovesTheWholeBalance(uint96 seeded, uint96 stray, uint96 least) external {
        uint256 seedAmount = uint256(seeded) % (INITIAL_SUPPLY / 2);
        uint256 strayAmount = uint256(stray) % (INITIAL_SUPPLY / 2);
        if (seedAmount > 0) _assert(token.transfer(LOST_WALLET, seedAmount), "seed");
        uint256 amount = uint256(least) + 1;
        TrustKernelTypes.HoldingRequest memory rekey =
            _holding(TrustKernelTypes.HoldingKind.REKEY, LOST_WALLET, NEW_WALLET, amount, 4);
        if (strayAmount > 0) _assert(token.transfer(LOST_WALLET, strayAmount), "stray transfer");
        uint256 balance = seedAmount + strayAmount;
        bytes memory call = abi.encodeCall(token.executeHoldingOperation, (rekey));
        if (balance >= amount) {
            (bool ok,) = _call(call);
            _assert(ok, "the replacement applies");
            _assertEq(token.balanceOf(NEW_WALLET), balance, "the whole balance moves");
            _assertEq(token.balanceOf(LOST_WALLET), 0, "the old wallet is empty");
        } else {
            _expectInvalid(call, 15, "the wallet holds less than the request amount");
            _assertEq(token.balanceOf(LOST_WALLET), balance, "nothing moved");
        }
        _assertEq(token.totalSupply(), INITIAL_SUPPLY, "a replacement keeps the supply");
        _assert(token.supportsInterface(type(IERCTrustKernel).interfaceId), "the kernel interface is unaffected");
    }
}
