# Halving Finance 

A decentralized Bitcoin-backed lending platform built on the Stacks blockchain. Halving Finance enables users to leverage their Bitcoin holdings as collateral to borrow stablecoins without selling their BTC.

## Overview

Halving Finance brings Bitcoin-backed lending to life using Stacks' unique ability to interact with Bitcoin's state. Users can deposit STX (or wrapped BTC) as collateral and borrow against it, while maintaining exposure to Bitcoin's potential upside.

### Key Features

- **Overcollateralized Loans**: 150% collateralization ratio ensures protocol solvency
- **Competitive Interest Rates**: 5% annual interest rate on borrowed funds
- **Automated Liquidations**: Loans automatically liquidatable at 130% health ratio
- **Transparent & Trustless**: All logic executed on-chain via Clarity smart contracts
- **Bitcoin-Native**: Built specifically for the Stacks ecosystem

## Smart Contract Architecture

### Core Functions

#### For Borrowers

- `deposit-collateral-and-borrow`: Deposit collateral and take out a loan in one transaction
- `repay-loan`: Repay borrowed amount plus accrued interest
- `add-collateral`: Add more collateral to improve loan health ratio

#### For Liquidators

- `liquidate-loan`: Liquidate undercollateralized positions and receive collateral at a discount

#### Read-Only Functions

- `get-loan`: View loan details for any address
- `get-loan-health`: Check the health ratio of a loan
- `calculate-max-borrow`: Calculate maximum borrowable amount for given collateral
- `is-liquidatable`: Check if a loan can be liquidated

## How It Works

### 1. Deposit & Borrow
```clarity
(contract-call? .halving-finance deposit-collateral-and-borrow u1500 u1000)
```

Deposit 1,500 STX as collateral and borrow 1,000 STX (assuming 150% collateralization).

### 2. Monitor Your Loan
```clarity
(contract-call? .halving-finance get-loan-health tx-sender)
```

Returns your loan's health ratio. Stay above 130% to avoid liquidation.

### 3. Repay
```clarity
(contract-call? .halving-finance repay-loan u1050)
```

Repay your loan (principal + interest) to unlock your collateral.

## Risk Parameters

| Parameter | Value | Description |
|-----------|-------|-------------|
| Collateral Ratio | 150% | Minimum collateral required (need $150 collateral for $100 loan) |
| Liquidation Threshold | 130% | Loans can be liquidated below this ratio |
| Interest Rate | 5% APR | Annual interest rate on borrowed amounts |
| Protocol Fee | 5% of interest | Fee taken by protocol on interest payments |

## Installation & Setup

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) installed
- Stacks wallet (for mainnet deployment)

### Local Development

1. Clone the repository:
```bash
git clone https://github.com/lizzy850/Halving-Finance.git
cd halving-finance
```

2. Install dependencies:
```bash
clarinet install
```

3. Run tests:
```bash
clarinet test
```

4. Start local console:
```bash
clarinet console
```

### Project Structure
```
halving-finance/
├── contracts/
│   └── halving-finance.clar       # Main lending contract
├── tests/
│   └── halving-finance_test.ts    # Unit tests
├── Clarinet.toml                  # Project configuration
└── README.md                      # This file
```

## Usage Examples

### Example 1: Basic Loan Flow
```clarity
;; 1. User deposits 2000 STX and borrows 1200 STX
(contract-call? .halving-finance deposit-collateral-and-borrow u2000 u1200)

;; 2. Check loan health after some time
(contract-call? .halving-finance get-loan-health 'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM)

;; 3. Repay the loan
(contract-call? .halving-finance repay-loan u1260)
```

### Example 2: Liquidation Scenario
```clarity
;; Check if a user's loan is liquidatable
(contract-call? .halving-finance is-liquidatable 'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM)

;; If yes, liquidate and receive collateral
(contract-call? .halving-finance liquidate-loan 'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM)
```

## Security Considerations

- **Audits**: This contract should undergo professional security audits before mainnet deployment
- **Oracle Risk**: Current version uses STX as both collateral and borrowed asset. Production version should integrate price oracles
- **Liquidation Risk**: Users must actively monitor their loan health ratios
- **Smart Contract Risk**: As with all DeFi protocols, smart contract bugs can lead to loss of funds

## Roadmap

- [ ] Core lending mechanics
- [ ] Interest calculation
- [ ] Liquidation system
- [ ] Price oracle integration
- [ ] Support for wrapped BTC collateral
- [ ] Multiple asset support (stablecoins)
- [ ] Flash loan resistance
- [ ] Governance token
- [ ] Insurance fund

## Deployment

### Testnet Deployment
```bash
clarinet deployments generate --testnet
clarinet deployments apply --testnet
```

### Mainnet Deployment
```bash
clarinet deployments generate --mainnet
clarinet deployments apply --mainnet
```