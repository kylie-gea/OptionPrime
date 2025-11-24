# OptionPrime

An AMM pool providing liquidity for synthetic Bitcoin options and derivatives trading on the Stacks layer.

## Overview

OptionPrime is a decentralized options protocol built on the Stacks blockchain that enables users to trade synthetic Bitcoin call and put options. The protocol uses an automated market maker (AMM) model where liquidity providers deposit STX to underwrite options contracts, earning premiums from option buyers.

## Features

- **Call and Put Options**: Trade both call and put options on synthetic BTC
- **Automated Premium Pricing**: Dynamic premium calculation based on time to expiry, intrinsic value, and moneyness
- **LP Token System**: Fungible LP tokens represent liquidity provider shares in the pool
- **Collateral Management**: Automatic collateral locking ensures all options are fully backed
- **Protocol Fee System**: 0.3% fee on premiums supports protocol development
- **Emergency Pause**: Admin can pause contract operations for security
- **Flexible Expiry**: Options can be created with 1-30 day expiration windows

## Technical Specifications

- **Blockchain**: Stacks
- **Language**: Clarity 3
- **Epoch**: Latest
- **Price Oracle**: Centralized (admin-controlled)
- **LP Token**: Fungible token (`lp-token`)

### Protocol Parameters

| Parameter | Value | Description |
|-----------|-------|-------------|
| Basis Points | 10,000 | Base for percentage calculations |
| Min Premium Rate | 0.5% (50 bp) | Minimum option premium |
| Protocol Fee Rate | 0.3% (30 bp) | Fee on option premiums |
| Min Expiry | 144 blocks | ~1 day minimum option duration |
| Max Expiry | 4,320 blocks | ~30 days maximum option duration |

### Error Codes

| Code | Constant | Description |
|------|----------|-------------|
| u100 | err-owner-only | Caller is not contract owner |
| u101 | err-not-enough-balance | Insufficient balance for operation |
| u102 | err-invalid-amount | Invalid amount provided |
| u103 | err-pool-empty | Pool has no available liquidity |
| u104 | err-option-not-found | Option ID does not exist |
| u105 | err-option-expired | Option has already expired |
| u106 | err-option-not-expired | Option has not yet expired |
| u107 | err-not-option-owner | Caller does not own the option |
| u108 | err-invalid-strike | Invalid strike price |
| u109 | err-invalid-expiry | Expiry outside allowed range |
| u110 | err-insufficient-collateral | Pool lacks collateral for option |
| u111 | err-already-exercised | Option already exercised/expired |
| u112 | err-paused | Contract is paused |

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) v2.0 or higher
- [Stacks CLI](https://docs.stacks.co/references/stacks-cli) (for deployment)

### Setup

1. Clone the repository:
```bash
git clone https://github.com/your-org/OptionPrime.git
cd OptionPrime
```

2. Install dependencies and verify setup:
```bash
cd OptionPrime_contract
clarinet check
```

3. Run tests:
```bash
clarinet test
```

4. Start local development console:
```bash
clarinet console
```

## Usage Examples

### Adding Liquidity

Deposit STX into the pool to become a liquidity provider:

```clarity
;; Add 1,000 STX to the pool
(contract-call? .OptionPrime add-liquidity u1000000000)
```

### Removing Liquidity

Withdraw your share of the pool by burning LP tokens:

```clarity
;; Remove liquidity by burning 500 LP tokens
(contract-call? .OptionPrime remove-liquidity u500000000)
```

### Buying a Call Option

Purchase a call option on synthetic BTC:

```clarity
;; Buy a call option
;; Parameters: option-type, strike-price (in micro-units), expiry-blocks, size
(contract-call? .OptionPrime buy-option "call" u55000000000 u720 u100000000)
```

### Buying a Put Option

Purchase a put option for downside protection:

```clarity
;; Buy a put option
(contract-call? .OptionPrime buy-option "put" u45000000000 u1440 u100000000)
```

### Getting an Option Quote

Check the premium cost before purchasing:

```clarity
;; Get quote for a call option
(contract-call? .OptionPrime get-option-quote "call" u55000000000 u720 u100000000)

;; Returns: { premium, protocol-fee, total-cost, collateral-required }
```

### Exercising an Option

Exercise an in-the-money option before expiry:

```clarity
;; Exercise option with ID 0
(contract-call? .OptionPrime exercise-option u0)
```

### Expiring Worthless Options

Anyone can call this to free up locked collateral:

```clarity
;; Expire option with ID 5 (must be past expiry block)
(contract-call? .OptionPrime expire-option u5)
```

### Checking Pool Statistics

View current pool state and metrics:

```clarity
(contract-call? .OptionPrime get-pool-stats)

;; Returns:
;; {
;;   pool-balance: uint,
;;   total-lp-supply: uint,
;;   oracle-price: uint,
;;   protocol-fees: uint,
;;   locked-collateral: uint,
;;   available-liquidity: uint,
;;   is-paused: bool
;; }
```

## Contract Functions Documentation

### Public Functions

#### `add-liquidity (amount uint) -> (response uint uint)`
Deposit STX into the liquidity pool and receive LP tokens proportional to your share.

**Parameters:**
- `amount`: Amount of STX to deposit (in micro-STX)

**Returns:** Number of LP tokens minted

---

#### `remove-liquidity (lp-amount uint) -> (response uint uint)`
Burn LP tokens to withdraw your share of available pool liquidity.

**Parameters:**
- `lp-amount`: Number of LP tokens to burn

**Returns:** Amount of STX returned

---

#### `buy-option (option-type (string-ascii 4)) (strike-price uint) (expiry-blocks uint) (size uint) -> (response uint uint)`
Purchase a new call or put option.

**Parameters:**
- `option-type`: "call" or "put"
- `strike-price`: Strike price in micro-units (e.g., u50000000000 = $50,000)
- `expiry-blocks`: Number of blocks until expiration (144-4320)
- `size`: Option size/notional amount

**Returns:** Unique option ID

---

#### `exercise-option (option-id uint) -> (response uint uint)`
Exercise an in-the-money option before expiration to receive payout.

**Parameters:**
- `option-id`: ID of the option to exercise

**Returns:** Payout amount in STX

---

#### `expire-option (option-id uint) -> (response bool uint)`
Mark an expired option as settled, freeing locked collateral. Can be called by anyone.

**Parameters:**
- `option-id`: ID of the expired option

**Returns:** Boolean success status

---

#### `set-oracle-price (new-price uint) -> (response bool uint)`
**Admin only.** Update the oracle price for BTC.

**Parameters:**
- `new-price`: New price in micro-units

---

#### `set-paused (paused bool) -> (response bool uint)`
**Admin only.** Pause or unpause contract operations.

**Parameters:**
- `paused`: true to pause, false to unpause

---

#### `withdraw-fees (recipient principal) -> (response uint uint)`
**Admin only.** Withdraw accumulated protocol fees.

**Parameters:**
- `recipient`: Address to receive fees

**Returns:** Amount of fees withdrawn

### Read-Only Functions

#### `get-pool-stats () -> tuple`
Returns comprehensive pool statistics including balance, LP supply, oracle price, fees, and collateral status.

---

#### `get-option (option-id uint) -> (optional tuple)`
Retrieve details for a specific option including owner, type, strike, expiry, size, premium, and exercise status.

---

#### `get-lp-deposit (provider principal) -> uint`
Get the total deposited amount for a liquidity provider.

---

#### `get-lp-balance (account principal) -> uint`
Get the LP token balance for an account.

---

#### `get-option-quote (option-type (string-ascii 4)) (strike-price uint) (expiry-blocks uint) (size uint) -> tuple`
Calculate premium, fees, and collateral required for a potential option purchase.

---

#### `get-lp-value (lp-amount uint) -> uint`
Calculate the current STX value of a given amount of LP tokens.

## Deployment Guide

### Testnet Deployment

1. Configure your Stacks wallet:
```bash
stx make_keychain -t > keychain.json
```

2. Fund your testnet account from the [Stacks Testnet Faucet](https://explorer.stacks.co/sandbox/faucet?chain=testnet)

3. Deploy the contract:
```bash
clarinet deployments generate --testnet
clarinet deployments apply --testnet
```

### Mainnet Deployment

1. Ensure your wallet has sufficient STX for deployment fees

2. Generate mainnet deployment plan:
```bash
clarinet deployments generate --mainnet
```

3. Review the deployment plan in `deployments/default.mainnet-plan.yaml`

4. Apply deployment:
```bash
clarinet deployments apply --mainnet
```

### Post-Deployment Setup

1. **Set Initial Oracle Price**: The contract defaults to $50,000. Update as needed:
```clarity
(contract-call? .OptionPrime set-oracle-price u50000000000)
```

2. **Seed Initial Liquidity**: Add initial liquidity to enable option trading:
```clarity
(contract-call? .OptionPrime add-liquidity u10000000000)
```

3. **Verify Deployment**: Check pool stats to confirm setup:
```clarity
(contract-call? .OptionPrime get-pool-stats)
```

## Security Notes

### Important Considerations

1. **Centralized Oracle Risk**: The oracle price is set by the contract owner. Consider integrating a decentralized oracle (e.g., Redstone, DIA) for production use.

2. **Admin Privileges**: The contract owner can:
   - Update oracle prices
   - Pause/unpause contract
   - Withdraw protocol fees

   Consider implementing a multi-sig or timelock for admin functions.

3. **Collateral Management**: While options are fully collateralized, liquidity providers bear the risk of option payouts. Large directional moves can result in LP losses.

4. **No Partial Withdrawals**: LPs cannot withdraw if doing so would undercollateralize existing options. Withdrawal is limited to available (unlocked) liquidity.

5. **User Option Limit**: Each user can hold a maximum of 50 active options due to list size constraints.

6. **Price Manipulation**: Without external oracle integration, the owner could manipulate prices to affect option payouts.

### Audit Recommendations

Before mainnet deployment:
- Conduct a professional smart contract audit
- Implement integration tests with realistic scenarios
- Consider formal verification for critical functions
- Test edge cases around expiration and exercise timing

### Risk Disclosure

- This protocol is experimental software
- Liquidity providers may lose funds due to option payouts
- Option buyers may lose premiums if options expire worthless
- Oracle manipulation could affect fair pricing and payouts

## Architecture

```
OptionPrime_contract/
├── Clarinet.toml          # Project configuration
├── contracts/
│   └── OptionPrime.clar   # Main contract
└── tests/                 # Test files
```

## License

[Add your license here]

## Contributing

[Add contribution guidelines here]

## Contact

[Add contact information here]
