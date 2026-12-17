// SPDX-License-Identifier: MIT
pragma solidity ^0.8.13;

import {Test} from "forge-std/Test.sol";
import {Escrow} from "../src/Escrow.sol";

contract EscrowTest is Test {
    Escrow public escrow;
    address buyer = address(0xB1);
    address seller = address(0x5E);
    address arbiter = address(0xA2);

    address stranger = address(0x99);

    function setUp() public {
        escrow = new Escrow();
        vm.deal(buyer, 100 ether);
    }

    function test_CreateDeal() public {
        uint256[] memory amounts = new uint256[](2);
        amounts[0] = 1 ether;
        amounts[1] = 2 ether;

        vm.prank(buyer);
        uint256 id = escrow.createDeal{value: 3 ether}(seller, arbiter, amounts);

        assertEq(id, 1);
        assertEq(address(escrow).balance, 3 ether);
    }

    function test_RevertWhen_WrongDeposit() public {
        uint256[] memory amounts = new uint256[](1);
        amounts[0] = 1 ether;

        vm.prank(buyer);
        vm.expectRevert("Deposit must equal total");
        escrow.createDeal{value: 2 ether}(seller, arbiter, amounts);
    }

    function _createDeal() internal returns (uint256 id) {
        uint256[] memory amounts = new uint256[](2);
        amounts[0] = 1 ether;
        amounts[1] = 2 ether;

        vm.prank(buyer);
        id = escrow.createDeal{value: 3 ether}(seller, arbiter, amounts);
    }

    function test_SellerSubmits() public {
        uint256 id = _createDeal();

        vm.prank(seller);
        escrow.submitMilestone(id, 0);

        (, Escrow.Status status, uint256 submittedAt) = escrow.milestones(id, 0);
        assertEq(uint256(status), uint256(Escrow.Status.Submitted));
        assertEq(submittedAt, block.timestamp);
    }

    function test_RevertWhen_StrangerSubmits() public {
        uint256 id = _createDeal();

        vm.prank(stranger);
        vm.expectRevert("Only seller");
        escrow.submitMilestone(id, 0);
    }

    function test_BuyerApprovesAndSellerGetsPaid() public {
        uint256 id = _createDeal();

        vm.prank(seller);
        escrow.submitMilestone(id, 0);

        uint256 before = seller.balance;
        vm.prank(buyer);
        escrow.approveMilestone(id, 0);

        assertEq(seller.balance, before + 1 ether);
        assertEq(address(escrow).balance, 2 ether);
    }

    function test_RevertWhen_StrangerApproves() public {
        uint256 id = _createDeal();

        vm.prank(seller);
        escrow.submitMilestone(id, 0);

        vm.prank(stranger);
        vm.expectRevert("Only buyer");
        escrow.approveMilestone(id, 0);
    }

    function test_RevertWhen_ApproveBeforeSubmit() public {
        uint256 id = _createDeal();

        vm.prank(buyer);
        vm.expectRevert("Not submitted");
        escrow.approveMilestone(id, 0);
    }

    //DAY 6
    function _submit(uint256 id) internal {
        vm.prank(seller);
        escrow.submitMilestone(id, 0);
    }

    function test_SellerClaimsAfterTimeout() public {
        uint256 id = _createDeal();
        _submit(id);

        vm.warp(block.timestamp + 7 days);

        uint256 before = seller.balance;
        vm.prank(seller);
        escrow.claimAfterTimeout(id, 0);

        assertEq(seller.balance, before + 1 ether);
    }

    function test_RevertWhen_ClaimTooEarly() public {
        uint256 id = _createDeal();
        _submit(id);

        vm.warp(block.timestamp + 6 days);

        vm.prank(seller);
        vm.expectRevert("Too early");
        escrow.claimAfterTimeout(id, 0);
    }

    function test_BuyerDisputes() public {
        uint256 id = _createDeal();
        _submit(id);

        vm.prank(buyer);
        escrow.dispute(id, 0);

        (, Escrow.Status status,) = escrow.milestones(id, 0);
        assertEq(uint256(status), uint256(Escrow.Status.Disputed));
    }

    function test_RevertWhen_DisputeAfterDeadline() public {
        uint256 id = _createDeal();
        _submit(id);

        vm.warp(block.timestamp + 7 days);

        vm.prank(buyer);
        vm.expectRevert("Review period over");
        escrow.dispute(id, 0);
    }

    function test_ArbiterReleasesToSeller() public {
        uint256 id = _createDeal();
        _submit(id);
        vm.prank(buyer);
        escrow.dispute(id, 0);

        uint256 before = seller.balance;
        vm.prank(arbiter);
        escrow.resolveDispute(id, 0, true);

        assertEq(seller.balance, before + 1 ether);
    }

    function test_ArbiterRefundsBuyer() public {
        uint256 id = _createDeal();
        _submit(id);
        vm.prank(buyer);
        escrow.dispute(id, 0);

        uint256 before = buyer.balance;
        vm.prank(arbiter);
        escrow.resolveDispute(id, 0, false);

        assertEq(buyer.balance, before + 1 ether);
        (, Escrow.Status status,) = escrow.milestones(id, 0);
        assertEq(uint256(status), uint256(Escrow.Status.Refunded));
    }

    function test_RevertWhen_StrangerResolves() public {
        uint256 id = _createDeal();
        _submit(id);
        vm.prank(buyer);
        escrow.dispute(id, 0);

        vm.prank(stranger);
        vm.expectRevert("Only arbiter");
        escrow.resolveDispute(id, 0, true);
    }

    function _status(uint256 id, uint256 index) internal view returns (Escrow.Status status) {
        (, status,) = escrow.milestones(id, index);
    }

    // Full normal flow: 3 milestones, each submitted and approved in turn
    function test_HappyPath_FullDeal() public {
        uint256[] memory amounts = new uint256[](3);
        amounts[0] = 1 ether;
        amounts[1] = 2 ether;
        amounts[2] = 3 ether;
        uint256 buyerStart = buyer.balance;
        uint256 sellerStart = seller.balance;

        // 1. Buyer deposits the full 6 ether
        vm.prank(buyer);
        uint256 id = escrow.createDeal{value: 6 ether}(seller, arbiter, amounts);

        assertEq(buyer.balance, buyerStart - 6 ether);
        assertEq(address(escrow).balance, 6 ether);

        // 2. For each milestone: submit, then approve
        uint256 expectedEscrow = 6 ether;
        for (uint256 i = 0; i < 3; i++) {
            assertEq(uint256(_status(id, i)), uint256(Escrow.Status.Pending));

            vm.prank(seller);
            escrow.submitMilestone(id, i);
            assertEq(uint256(_status(id, i)), uint256(Escrow.Status.Submitted));

            vm.prank(buyer);
            escrow.approveMilestone(id, i);
            assertEq(uint256(_status(id, i)), uint256(Escrow.Status.Released));

            expectedEscrow -= amounts[i];
            assertEq(address(escrow).balance, expectedEscrow);
        }
        // 3. End state: seller has everything, escrow is empty
        assertEq(seller.balance, sellerStart + 6 ether);
        assertEq(address(escrow).balance, 0);
        assertEq(buyer.balance, buyerStart - 6 ether);
    }
    // ---- createDeal: bad input ----

    function test_RevertWhen_SellerIsZeroAddress() public {
        uint256[] memory amounts = new uint256[](1);
        amounts[0] = 1 ether;

        vm.prank(buyer);
        vm.expectRevert("Zero address");
        escrow.createDeal(address(0), arbiter, amounts);
    }

    function test_RevertWhen_ArbiterIsZeroAddress() public {
        uint256[] memory amounts = new uint256[](1);
        amounts[0] = 1 ether;

        vm.prank(buyer);
        vm.expectRevert("Zero address");
        escrow.createDeal(seller, address(0), amounts);
    }

    function test_RevertWhen_BuyerIsSeller() public {
        uint256[] memory amounts = new uint256[](1);
        amounts[0] = 1 ether;

        vm.prank(seller);
        vm.expectRevert("Buyer is seller");
        escrow.createDeal(seller, arbiter, amounts);
    }

    function test_RevertWhen_NoMilestones() public {
        uint256[] memory amounts = new uint256[](0);

        vm.prank(buyer);
        vm.expectRevert("No milestones");
        escrow.createDeal(seller, arbiter, amounts);
    }

    function test_RevertWhen_ZeroAmountMilestone() public {
        uint256[] memory amounts = new uint256[](2);
        amounts[0] = 1 ether;
        amounts[1] = 0;

        vm.prank(buyer);
        vm.expectRevert("Zero amount");
        escrow.createDeal{value: 1 ether}(seller, arbiter, amounts);
    }

    // ---- submitMilestone ----

    function test_RevertWhen_SubmitBadIndex() public {
        uint256 id = _createDeal();

        vm.prank(seller);
        vm.expectRevert("Bad index");
        escrow.submitMilestone(id, 5);
    }

    function test_RevertWhen_SubmitTwice() public {
        uint256 id = _createDeal();
        _submit(id);

        vm.prank(seller);
        vm.expectRevert("Not pending");
        escrow.submitMilestone(id, 0);
    }

    function test_RevertWhen_BuyerSubmits() public {
        uint256 id = _createDeal();

        vm.prank(buyer);
        vm.expectRevert("Only seller");
        escrow.submitMilestone(id, 0);
    }

    // ---- approveMilestone ----

    function test_RevertWhen_ApproveTwice() public {
        uint256 id = _createDeal();
        _submit(id);

        vm.prank(buyer);
        escrow.approveMilestone(id, 0);

        // second approval must fail: no double payment
        vm.prank(buyer);
        vm.expectRevert("Not submitted");
        escrow.approveMilestone(id, 0);
    }

    function test_RevertWhen_ApproveDisputedMilestone() public {
        uint256 id = _createDeal();
        _submit(id);

        vm.prank(buyer);
        escrow.dispute(id, 0);

        vm.prank(buyer);
        vm.expectRevert("Not submitted");
        escrow.approveMilestone(id, 0);
    }

    function test_RevertWhen_SellerApproves() public {
        uint256 id = _createDeal();
        _submit(id);

        vm.prank(seller);
        vm.expectRevert("Only buyer");
        escrow.approveMilestone(id, 0);
    }

    // ---- claimAfterTimeout ----

    function test_RevertWhen_ClaimTwice() public {
        uint256 id = _createDeal();
        _submit(id);
        vm.warp(block.timestamp + 7 days);

        vm.prank(seller);
        escrow.claimAfterTimeout(id, 0);

        // second claim must fail: no double payment
        vm.prank(seller);
        vm.expectRevert("Not submitted");
        escrow.claimAfterTimeout(id, 0);
    }

    function test_RevertWhen_ClaimDisputedMilestone() public {
        uint256 id = _createDeal();
        _submit(id);

        vm.prank(buyer);
        escrow.dispute(id, 0);

        vm.warp(block.timestamp + 8 days);

        vm.prank(seller);
        vm.expectRevert("Not submitted");
        escrow.claimAfterTimeout(id, 0);
    }

    // ---- dispute ----

    function test_RevertWhen_SellerDisputes() public {
        uint256 id = _createDeal();
        _submit(id);

        vm.prank(seller);
        vm.expectRevert("Only buyer");
        escrow.dispute(id, 0);
    }

    // ---- resolveDispute ----

    function test_RevertWhen_ResolveNotDisputed() public {
        uint256 id = _createDeal();
        _submit(id);

        vm.prank(arbiter);
        vm.expectRevert("Not disputed");
        escrow.resolveDispute(id, 0, true);
    }

    function test_RevertWhen_ResolveTwice() public {
        uint256 id = _createDeal();
        _submit(id);
        vm.prank(buyer);
        escrow.dispute(id, 0);

        vm.prank(arbiter);
        escrow.resolveDispute(id, 0, true);

        vm.prank(arbiter);
        vm.expectRevert("Not disputed");
        escrow.resolveDispute(id, 0, true);
    }

    function test_RevertWhen_BuyerResolves() public {
        uint256 id = _createDeal();
        _submit(id);
        vm.prank(buyer);
        escrow.dispute(id, 0);

        vm.prank(buyer);
        vm.expectRevert("Only arbiter");
        escrow.resolveDispute(id, 0, false);
    }

    // ---- milestones are independent ----

    function test_MilestonesAreIndependent() public {
        uint256 id = _createDeal();

        // dispute milestone 0
        _submit(id);
        vm.prank(buyer);
        escrow.dispute(id, 0);

        // milestone 1 is untouched and still works normally
        assertEq(uint256(_status(id, 1)), uint256(Escrow.Status.Pending));

        vm.prank(seller);
        escrow.submitMilestone(id, 1);
        vm.prank(buyer);
        escrow.approveMilestone(id, 1);

        assertEq(uint256(_status(id, 0)), uint256(Escrow.Status.Disputed));
        assertEq(uint256(_status(id, 1)), uint256(Escrow.Status.Released));
        assertEq(address(escrow).balance, 1 ether); // milestone 0 still locked
    }

    function testFuzz_CreateDeal(uint256 a, uint256 b) public {
        a = bound(a, 1, 10 ether);
        b = bound(b, 1, 10 ether);

        uint256[] memory amounts = new uint256[](2);
        amounts[0] = a;
        amounts[1] = b;

        vm.prank(buyer);
        escrow.createDeal{value: a + b}(seller, arbiter, amounts);
        assertEq(address(escrow).balance, a + b);
    }

    // day 10
    function test_ReentrancyBlocked() public {
        ReentrantSeller attacker = new ReentrantSeller(escrow);

        uint256[] memory amounts = new uint256[](2);
        amounts[0] = 1 ether;
        amounts[1] = 1 ether;

        vm.prank(buyer);
        uint256 id = escrow.createDeal{value: 2 ether}(address(attacker), arbiter, amounts);

        attacker.setTarget(id, 0);
        attacker.submit();
        vm.warp(block.timestamp + 8 days);
        attacker.claim();

        assertEq(address(attacker).balance, 1 ether);
        assertEq(address(escrow).balance, 1 ether);
        assertFalse(attacker.reenterWorked());
    }
}

contract ReentrantSeller {
    Escrow public escrow;
    uint256 public dealId;
    uint256 public index;
    bool public reenterWorked;

    constructor(Escrow _escrow) {
        escrow = _escrow;
    }

    function setTarget(uint256 _dealId, uint256 _index) external {
        dealId = _dealId;
        index = _index;
    }

    function submit() external {
        escrow.submitMilestone(dealId, index);
    }

    function claim() external {
        escrow.claimAfterTimeout(dealId, index);
    }

    receive() external payable {
        try escrow.claimAfterTimeout(dealId, index) {
            reenterWorked = true;
        } catch {}
    }
}
