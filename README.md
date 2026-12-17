# Cross-Border Milestone Escrow

A smart contract for trustless payments between strangers. The buyer locks the full payment in the contract, and each milestone is paid out only by a rule: buyer approval, a review-period timeout, or an arbiter's decision.

**Status:** tested, analysed with Slither, deployed and verified on Ethereum Sepolia. **Not audited. Do not use with real money.**

- **Contract (Sepolia):** [`0x8e06171CebE44c5Ca454a49C284e1AB69dB91beA`](https://sepolia.etherscan.io/address/0x8e06171CebE44c5Ca454a49C284e1AB69dB91beA#code)
- **Full report:** [`docs/Escrow_Report_Alaa_Korbi_Final.pdf`](docs/Escrow_Report_Alaa_Korbi_Final.pdf)

## How it works

Roles: **Buyer** (deposits, approves, disputes), **Seller** (submits, claims after timeout), **Arbiter** (resolves disputes only).

Each milestone moves independently: `Pending -> Submitted -> Released`, or `Submitted -> Disputed -> Released / Refunded`.

| Function | Purpose |
|---|---|
| `createDeal(seller, arbiter, amounts[])` | Open a deal; ETH sent must equal the sum of the amounts |
| `submitMilestone(dealID, index)` | Seller marks work as delivered, review period starts |
| `approveMilestone(dealID, index)` | Buyer accepts, seller is paid |
| `dispute(dealID, index)` | Buyer objects within the review period |
| `claimAfterTimeout(dealID, index)` | Seller collects if the buyer stays silent |
| `resolveDispute(dealID, index, releaseToSeller)` | Arbiter pays the seller or refunds the buyer |

## Results

| Check | Result |
|---|---|
| Tests (Foundry) | 35 passed, 0 failed (includes reentrancy attack and fuzz test) |
| Coverage | Lines 100%, statements 100%, functions 100%, branches 85.42% |
| Slither | 7 findings reviewed, 0 after annotation (all false positives or accepted by design) |
| Deployment | Sepolia, source verified on Etherscan (Exact Match) and Sourcify |

## Run it yourself

```bash
git clone https://github.com/Alaakorbi/crossborder-escrow.git
cd crossborder-escrow
forge build
forge test -vv
forge coverage
slither .
```

Requires [Foundry](https://book.getfoundry.sh/) and [Slither](https://github.com/crytic/slither).

## Repository layout

```
src/Escrow.sol        the contract
test/Escrow.t.sol     35 tests
SPEC.md               one-page specification
THREAT_MODEL.md       threats and how each is handled
slither-report.txt    static analysis output
test-summary.txt      test and coverage output
docs/                 final report and screenshots
```

## Known limitations

- A single trusted arbiter decides disputes.
- ETH only (no stablecoins yet).
- Evidence of delivery is off-chain.
- Testnet only, no professional audit.

## Author

Alaa Korbi, December 2026

