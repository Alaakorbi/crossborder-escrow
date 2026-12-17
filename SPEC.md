# CrossBorder Escrow Core - spec

## Roles
- Buyer: deposits funds, approves milestones
- Seller: submits milestones, receives payment
- Arbiter: resolves disputes

## Payment
- ETH only (simple, no tokens)

## Milestone states
- Pending: waiting for the seller to deliver
- Submitted: seller says it is done, review timer starts
- Released: money paid to the seller
- Disputed: buyer objects, arbiter decides
- Refunded: money returned to the buyer

## Rules
- Buyer deposits the full amount when creating the deal
- Seller can submit a milestone only after funding
- Buyer has 7 days after submission to approve or dispute
- If the buyer does nothing for 7 days, anyone can trigger auto-release to the seller
- If disputed, only the arbiter can choose: pay the seller or refund the buyer
- Funds are never stuck once a milestone is submitted, except while a dispute waits for the arbiter (see THREAT_MODEL.md, known limitations)

## Functions (to build)
- createDeal: buyer deposits ETH, sets seller, arbiter, milestone amounts
- submitMilestone: seller marks a milestone as done
- approveMilestone: buyer approves, seller gets paid
- autoRelease: after 7 days of silence, pays the seller
- raiseDispute: buyer disputes a submitted milestone
- resolveDispute: arbiter chooses to pay the seller or refund the buyer