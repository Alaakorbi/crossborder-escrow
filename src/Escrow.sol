// SPDX-License-Identifier: MIT
pragma solidity ^0.8.13;

contract Escrow {
    enum Status { Pending, Submitted, Released, Disputed, Refunded }

    struct Milestone {
        uint256 amount;
        Status status;
        uint256 submittedAt;
    }

    struct Deal {
        address buyer;
        address seller;
        address arbiter;
    }

    uint256 public dealCount;
    mapping(uint256 => Deal) public deals;
    mapping(uint256 => Milestone[]) public milestones;

    event DealCreated(uint256 indexed dealID, address buyer, address seller, uint256 total);
    function createDeal(
        address seller,
        address arbiter,
        uint256[] calldata amounts
    )external payable returns (uint256 dealID) {
        require(seller != address(0) && arbiter != address(0), "Zero address");
        require(msg.sender != seller, "Buyer is seller");
        require(amounts.length > 0, "No milestones");

        uint256 total = 0;
        for (uint256 i=0; i < amounts.length; i++){
            require(amounts[i] >0 , "Zero amount");
            total += amounts[i];
        }
        require(msg.value == total, "Deposit must equal total");

        dealCount++;
        dealID = dealCount;
        deals[dealID] = Deal(msg.sender, seller, arbiter);

        for (uint256 i=0; i < amounts.length; i++){
            milestones[dealID].push(Milestone(amounts[i], Status.Pending, 0));
        }
        emit DealCreated(dealID, msg.sender, seller, total);
    }

    function submitMilestone(uint256 dealID, uint256 index) external{
        require(msg.sender == deals[dealID].seller, "Only seller");
        require(index < milestones[dealID].length, "bad index");

        Milestone storage m =milestones[dealID][index];
        require(m.status == Status.Pending, "Not pending");

        m.status = Status.Submitted;
        m.submittedAt = block.timestamp;
    }

    function approveMilestone(uint256 dealID, uint256 index) external{
        require(msg.sender == deals[dealID].buyer, "Only buyer");
        require(index < milestones[dealID].length, "Not submitted");

        Milestone storage m = milestones[dealID][index];
        require(m.status == Status.Submitted, "Not submitted");

        m.status = Status.Released; //state chnage before sending money
        (bool ok,) = payable(deals[dealID].seller).call{value: m.amount}("");
        require(ok, "Payment failed");
    }
    uint256 public constant REVIEW_PERIOD = 7 days;
    function _pay(address to, uint256 amount) internal {
        (bool ok, ) = payable(to).call{value: amount}("");
        require(ok, "Payment failed");
    }
    //seller: byer did not respond in 7 days -> seller takes the money
    function claimAfterTimeout(uint256 dealID, uint256 index) external {
        require(msg.sender == deals[dealID].seller, "Only seller");
        require(index < milestones[dealID].length, "Bad index");

        Milestone storage m = milestones[dealID][index];
        require(m.status == Status.Submitted, "Not submitted");
        require(block.timestamp >= m.submittedAt + REVIEW_PERIOD, "Too early");

        m.status = Status.Released;
        _pay(deals[dealID].seller, m.amount);
    }
    // Buyer: not happy with the work -> freeze the milestone
    function dispute(uint256 dealID, uint256 index) external {
        require(msg.sender == deals[dealID].buyer, "Only buyer");
        require(index < milestones[dealID].length, "Bad index");

        Milestone storage m = milestones[dealID][index];
        require(m.status == Status.Submitted, "Not submitted");
        require(block.timestamp < m.submittedAt + REVIEW_PERIOD, "Review period over");

        m.status = Status.Disputed;
    }
    // Arbiter: decides who gets the money (seller = release, buyer = refund)
    function resolveDispute(uint256 dealID, uint256 index, bool releaseToSeller) external {
        require(msg.sender == deals[dealID].arbiter, "Only arbiter");
        require(index < milestones[dealID].length, "Bad index");

        Milestone storage m = milestones[dealID][index];
        require(m.status == Status.Disputed, "Not disputed");

        if (releaseToSeller) {
            m.status = Status.Released;
            _pay(deals[dealID].seller, m.amount);
        } else {
            m.status = Status.Refunded;
            _pay(deals[dealID].buyer, m.amount);
        }
    }
}