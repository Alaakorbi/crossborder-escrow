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
        uint256 id=_createDeal();
        _submit(id);

        vm.warp(block.timestamp + 7 days);

        uint256 before = seller.balance;
        vm.prank(seller);
        escrow.claimAfterTimeout(id, 0);

        assertEq(seller.balance, before + 1 ether);
    }

    function test_RevertWhen_ClaimTooEarly() public{
        uint256 id = _createDeal();
        _submit(id);

        vm.warp(block.timestamp + 6 days);

        vm.prank(seller);
        vm.expectRevert("Too early");
        escrow.claimAfterTimeout(id, 0);
    }
    function test_BuyerDisputes() public{
        uint256 id = _createDeal();
        _submit(id);

        vm.prank(buyer);
        escrow.dispute(id, 0);

        (, Escrow.Status status, ) = escrow.milestones(id, 0);
        assertEq(uint256(status), uint256(Escrow.Status.Disputed));
        
    }

    function test_RevertWhen_DisputeAfterDeadline() public{
        uint256 id = _createDeal();
        _submit(id);

        vm.warp(block.timestamp + 7 days);
        
        vm.prank(buyer);
        vm.expectRevert("Review period over");
        escrow.dispute(id, 0);
    }

    function test_ArbiterRealeaseToSeller() public {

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
        (, Escrow.Status status, ) = escrow.milestones(id, 0);
        assertEq(uint256(status), uint256(Escrow.Status.Refunded));
    }

    function test_RevertWhen_StrangerResolves() public{
        uint256 id = _createDeal();
        _submit(id);
        vm.prank(buyer);
        escrow.dispute(id, 0);

        vm.prank(stranger);
        vm.expectRevert("Only arbiter");
        escrow.resolveDispute(id, 0, true);
    }
}