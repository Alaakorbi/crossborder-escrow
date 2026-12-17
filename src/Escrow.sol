// SPDX-License-Identifier: MIT
pragma solidity ^0.8.39;

/// @title Milestone-based escrow with timeout, dispute and refund
/// @notice A buyer locks ETH for a seller. Money is released per milestone.
contract Escrow {
    // ---------------------------------------------------------------
    // Types
    // ---------------------------------------------------------------
    /// @dev Life of one milestone:
    /// Pending -> Submitted -> Released
    /// Submitted -> Disputed -> Released or Refunded
    enum Status {
        Pending,
        Submitted,
        Released,
        Disputed,
        Refunded
    }

    struct Milestone {
        uint256 amount; // wei locked for this milestone
        Status status; // current state
        uint256 submittedAt; // time the seller submitted (starts the timer)
    }

    struct Deal {
        address buyer;
        address seller;
        address arbiter; // neutral person who resolves disputes
    }
    // ---------------------------------------------------------------
    // Storage
    // ---------------------------------------------------------------
    /// @notice Time the buyer has to approve or dispute after a submission
    uint256 public constant REVIEW_PERIOD = 7 days;
    uint256 public dealCount;
    mapping(uint256 => Deal) public deals;
    mapping(uint256 => Milestone[]) public milestones;
    // ---------------------------------------------------------------
    // Events
    // ---------------------------------------------------------------
    event DealCreated(uint256 indexed dealID, address buyer, address seller, uint256 total);

    // ---------------------------------------------------------------
    // Buyer: create a deal
    // ---------------------------------------------------------------
    /// @notice Create a deal and deposit the full amount
    /// @param seller Who gets paid
    /// @param arbiter Who decides disputes
    /// @param amounts One amount (in wei) per milestone
    function createDeal(address seller, address arbiter, uint256[] calldata amounts)
        external
        payable
        returns (uint256 dealID)
    {
        require(seller != address(0) && arbiter != address(0), "Zero address");
        require(msg.sender != seller, "Buyer is seller");
        require(amounts.length > 0, "No milestones");
        // Add up the milestones; every one must be above zero
        uint256 total = 0;
        for (uint256 i = 0; i < amounts.length; i++) {
            require(amounts[i] > 0, "Zero amount");
            total += amounts[i];
        }
        // The deposit must match the total exactly

        require(msg.value == total, "Deposit must equal total");
        dealCount++;
        dealID = dealCount;
        deals[dealID] = Deal(msg.sender, seller, arbiter);
        for (uint256 i = 0; i < amounts.length; i++) {
            milestones[dealID].push(Milestone(amounts[i], Status.Pending, 0));
        }
        emit DealCreated(dealID, msg.sender, seller, total);
    }

    // ---------------------------------------------------------------
    // Seller: submit work
    // ---------------------------------------------------------------
    /// @notice Seller says the milestone is done; starts the 7-day timer
    //slither-disable-next-line timestamp//
    function submitMilestone(uint256 dealID, uint256 index) external {
        require(msg.sender == deals[dealID].seller, "Only seller");
        require(index < milestones[dealID].length, "Bad index");
        Milestone storage m = milestones[dealID][index];
        require(m.status == Status.Pending, "Not pending");
        m.status = Status.Submitted;
        m.submittedAt = block.timestamp;
    }

    // ---------------------------------------------------------------
    // Buyer: approve or dispute
    // ---------------------------------------------------------------
    /// @notice Buyer accepts the work; seller is paid
    //slither-disable-next-line timestamp//
    function approveMilestone(uint256 dealID, uint256 index) external {
        require(msg.sender == deals[dealID].buyer, "Only buyer");
        require(index < milestones[dealID].length, "Bad index");
        Milestone storage m = milestones[dealID][index];
        require(m.status == Status.Submitted, "Not submitted");
        m.status = Status.Released; // change state BEFORE sending money
        _pay(deals[dealID].seller, m.amount);
    }

    /// @notice Buyer rejects the work within the review period; money is frozen
    //slither-disable-next-line timestamp//
    function dispute(uint256 dealID, uint256 index) external {
        require(msg.sender == deals[dealID].buyer, "Only buyer");
        require(index < milestones[dealID].length, "Bad index");
        Milestone storage m = milestones[dealID][index];
        require(m.status == Status.Submitted, "Not submitted");
        require(block.timestamp < m.submittedAt + REVIEW_PERIOD, "Review period over");
        m.status = Status.Disputed;
    }

    // ---------------------------------------------------------------
    // Seller: auto-release after the deadline
    // ---------------------------------------------------------------
    /// @notice If the buyer stayed silent for 7 days, the seller takes the money
    //slither-disable-next-line timestamp//
    function claimAfterTimeout(uint256 dealID, uint256 index) external {
        require(msg.sender == deals[dealID].seller, "Only seller");
        require(index < milestones[dealID].length, "Bad index");
        Milestone storage m = milestones[dealID][index];
        require(m.status == Status.Submitted, "Not submitted");
        require(block.timestamp >= m.submittedAt + REVIEW_PERIOD, "Too early");
        m.status = Status.Released;

        _pay(deals[dealID].seller, m.amount);
    }

    // ---------------------------------------------------------------
    // Arbiter: decide a dispute
    // ---------------------------------------------------------------
    /// @notice Arbiter decides: true = pay seller, false = refund buyer
    //slither-disable-next-line timestamp//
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

    // ---------------------------------------------------------------
    // Internal helper
    // ---------------------------------------------------------------
    /// @dev Send ETH and revert if the transfer fails
    //slither-disable-next-line arbitrary-send-eth,low-level-calls//
    function _pay(address to, uint256 amount) internal {
        (bool ok,) = payable(to).call{value: amount}("");
        require(ok, "Payment failed");
    }
    
}
