# Threat Model - CrossBorder Escrow Core

## Assets
- ETH locked in the contract for each deal

## Actors
- Buyer, Seller, Arbiter, and any outside attacker

## Threats and mitigations

### 1. A stranger moves the funds
- Threat: someone who is not the buyer, seller or arbiter calls a function
- Mitigation: every function checks msg.sender (only the buyer approves, only the seller submits, only the arbiter resolves)
- Tests: test_RevertWhen_StrangerApproves, StrangerSubmits, StrangerResolves

### 2. Double payment
- Threat: the seller gets paid twice for the same milestone
- Mitigation: the milestone status changes before any ETH is sent, so a second call fails
- Tests: test_RevertWhen_ApproveTwice, ClaimTwice, ResolveTwice

### 3. Reentrancy
- Threat: a malicious seller contract calls back into the escrow while it is being paid
- Mitigation: status is updated before the transfer (checks, then effects, then interactions)
- Tests: test_ReentrancyBlocked (attacker contract gets only 1 ETH). Slither found no reentrancy issue

### 4. Buyer disappears after delivery
- Threat: the seller delivers, but the buyer never approves
- Mitigation: after the 7-day review period, the seller can claim the payment
- Tests: test_SellerClaimsAfterTimeout, test_RevertWhen_ClaimTooEarly

### 5. Invalid or wrong deposit
- Threat: a deal is created with the wrong amount, empty addresses or zero-value milestones
- Mitigation: createDeal requires msg.value to equal the sum of the milestones, rejects zero addresses, zero amounts, empty milestone lists, and buyer equal to seller
- Tests: test_RevertWhen_WrongDeposit, ZeroAmountMilestone, NoMilestones, SellerIsZeroAddress, ArbiterIsZeroAddress, BuyerIsSeller, testFuzz_CreateDeal

### 6. Dispute abuse
- Threat: the buyer disputes at the last moment, or the wrong party disputes or approves
- Mitigation: a dispute is only possible during the 7-day review period and only by the buyer; a disputed milestone can no longer be approved or claimed
- Tests: test_RevertWhen_DisputeAfterDeadline, SellerDisputes, SellerApproves, ApproveDisputedMilestone, ClaimDisputedMilestone

### 7. Arbiter power
- Threat: the arbiter tries to take the funds or acts on a milestone that is not disputed
- Mitigation: the arbiter can only choose between paying the seller and refunding the buyer, only on a disputed milestone, and only once
- Tests: test_RevertWhen_BuyerResolves, ResolveNotDisputed, ResolveTwice, test_ArbiterReleasesToSeller, test_ArbiterRefundsBuyer

### 8. Timestamp manipulation
- Threat: a validator shifts block.timestamp to cheat the 7-day timer
- Mitigation: validators can only shift the time by seconds, which is tiny compared to 7 days. Slither flags this as informational
- Tests: test_RevertWhen_ClaimTooEarly

## Known limitations
- The arbiter is trusted: if the arbiter never resolves a dispute, the disputed funds stay locked (a future version could add an arbiter timeout or a multi-arbiter vote)
- If the seller never submits a milestone, the buyer has no way to cancel and recover that milestone's funds (a future version could add a cancellation deadline)
- ETH only: no stablecoins, so the value can change with the ETH price
- The 7-day review period is fixed for every deal
- Not audited by a professional firm and only tested locally and on the Sepolia testnet, so it is a prototype and not for real money

## Tools used
- Foundry (forge) for 40 tests, including fuzz tests and a reentrancy attack test
- Slither for static analysis: no high or medium findings, compiler version pinned to 0.8.39


## Summary table

| Threat | Risk | How it's handled |
|---|---|---|
| Reentrancy on payout | Attacker re-enters during `_pay` and drains funds | State is updated before the ETH transfer; test_ReentrancyBlocked |
| Unauthorized actions | Stranger approves, submits or resolves | Role checks per function; Stranger* tests |
| Buyer = seller | Fake deal, self-dealing | createDeal reverts "Buyer is seller" (seen live on Sepolia) |
| Double payment | Approve or claim twice | Status checks; ApproveTwice, ClaimTwice, ResolveTwice tests |
| Wrong deposit | Funds stuck or underfunded | msg.value must equal sum of milestones; WrongDeposit test |
| Seller never gets paid | Buyer ignores a submitted milestone | claimAfterTimeout after the review period |
| Bad seller | Seller submits fake work | Buyer can dispute; arbiter decides |
| Corrupt arbiter | Arbiter sides with one party | Residual risk: trust assumption; future work (multisig or DAO arbiter) |
| Timestamp manipulation | Validator shifts time by seconds | Accepted: review period is days |
| Failed ETH transfer | Receiver rejects payment | require(ok) reverts the whole call |
