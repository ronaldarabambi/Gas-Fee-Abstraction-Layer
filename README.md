# Gas Fee Abstraction Layer Smart Contract

## Overview

The Gas Fee Abstraction Layer is a Clarity smart contract that enables users to pay blockchain transaction fees using alternative tokens instead of STX. This improves user experience by allowing flexibility in fee payment methods while maintaining security and decentralization through a relayer system.

## Key Features

### 🪙 Multi-Token Support
- Support for multiple ERC-20 compatible tokens as gas payment methods
- Configurable exchange rates for each supported token
- Daily usage limits to prevent abuse
- Automatic rate updates by contract owner

### 🔄 Relayer Network
- Decentralized relayer system for processing transactions
- Stake-based relayer registration (minimum 1 STX)
- Reputation tracking for relayer performance
- Relayers earn fees by processing user transactions

### 🔒 Security Features
- **Nonce-based protection**: Prevents replay attacks
- **Transaction expiry**: Time-limited transaction validity
- **Pausable contract**: Emergency stop mechanism
- **Access control**: Owner-only administrative functions
- **Daily limits**: Per-token usage caps that reset automatically

### 💰 Fee Management
- Configurable protocol fees (default 0.5%)
- Automatic STX equivalent calculations
- Token reserve tracking and management
- Transparent fee structure

## Contract Architecture

### Data Structures

#### Supported Tokens Map
```clarity
{
  enabled: bool,           // Token active status
  stx-rate: uint,         // Token amount per 1 STX
  decimals: uint,         // Token decimal places
  daily-limit: uint,      // Max STX equivalent per day
  used-today: uint,       // Current day usage
  last-reset: uint        // Last reset block height
}
```

#### Relayer Map
```clarity
{
  authorized: bool,       // Authorization status
  stake: uint,           // Staked STX amount
  completed-txs: uint,   // Total transactions processed
  reputation: uint       // Reputation score
}
```

#### Transaction Records
```clarity
{
  token: principal,        // Token used for payment
  amount: uint,           // Token amount paid
  stx-equivalent: uint,   // STX value
  relayer: principal,     // Processing relayer
  block-height: uint,     // Block of transaction
  completed: bool         // Completion status
}
```

## Core Functions

### User Functions

#### `pay-gas-with-token`
Allows users to pay transaction fees using supported tokens.

**Parameters:**
- `token` (principal): Token contract address
- `amount` (uint): Token amount to pay
- `nonce` (uint): User's current nonce
- `expiry` (uint): Block height expiry

**Returns:** `{stx-equivalent: uint, fee: uint, nonce: uint}`

**Example:**
```clarity
(contract-call? .gas-abstraction pay-gas-with-token 
  .token-contract 
  u1000000 
  u0 
  u1000)
```

### Relayer Functions

#### `register-relayer`
Register as a relayer by staking the minimum required STX.

**Returns:** `bool`

#### `relay-transaction`
Process a user's gas payment transaction.

**Parameters:**
- `user` (principal): User address
- `token` (principal): Payment token
- `amount` (uint): Token amount
- `nonce` (uint): Transaction nonce

#### `unregister-relayer`
Unregister and withdraw staked STX.

### Admin Functions

#### `add-supported-token`
Add a new token to the supported tokens list.

**Parameters:**
- `token` (principal): Token contract
- `stx-rate` (uint): Exchange rate
- `decimals` (uint): Token decimals
- `daily-limit` (uint): Daily usage cap

#### `update-token-rate`
Update the exchange rate for a supported token.

**Parameters:**
- `token` (principal): Token to update
- `new-rate` (uint): New exchange rate

#### `set-protocol-fee`
Adjust the protocol fee percentage (max 10%).

**Parameters:**
- `new-fee` (uint): Fee in basis points (50 = 0.5%)

#### `set-paused`
Pause or unpause the contract.

**Parameters:**
- `pause` (bool): Pause status

#### `withdraw-reserve`
Withdraw accumulated token reserves.

**Parameters:**
- `token` (principal): Token to withdraw
- `amount` (uint): Amount to withdraw
- `recipient` (principal): Recipient address

### Read-Only Functions

- `get-token-info`: Retrieve token configuration
- `get-relayer-info`: Get relayer details
- `get-user-nonce`: Check user's current nonce
- `get-transaction`: Retrieve transaction record
- `calculate-stx-equivalent`: Convert token to STX value
- `calculate-fee`: Compute protocol fee
- `is-token-supported`: Check token support status

## Error Codes

| Code | Error | Description |
|------|-------|-------------|
| u100 | `err-owner-only` | Caller is not contract owner |
| u101 | `err-invalid-token` | Token not found |
| u102 | `err-insufficient-balance` | Insufficient balance |
| u103 | `err-invalid-amount` | Invalid amount provided |
| u104 | `err-token-not-supported` | Token not supported |
| u105 | `err-relayer-not-authorized` | Relayer not authorized |
| u106 | `err-nonce-used` | Nonce already used |
| u107 | `err-expired` | Transaction expired |
| u108 | `err-invalid-rate` | Invalid exchange rate |

## Usage Examples

### For Users

1. **Check if token is supported:**
```clarity
(contract-call? .gas-abstraction is-token-supported .my-token)
```

2. **Calculate required token amount:**
```clarity
(contract-call? .gas-abstraction calculate-stx-equivalent .my-token u1000000)
```

3. **Pay gas with token:**
```clarity
(contract-call? .gas-abstraction pay-gas-with-token 
  .my-token 
  u5000000 
  u0 
  u2000)
```

### For Relayers

1. **Register as relayer:**
```clarity
(contract-call? .gas-abstraction register-relayer)
```

2. **Process transaction:**
```clarity
(contract-call? .gas-abstraction relay-transaction 
  'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM
  .token-contract 
  u1000000 
  u0)
```

### For Administrators

1. **Add supported token:**
```clarity
(contract-call? .gas-abstraction add-supported-token 
  .new-token 
  u2000000  ;; 2 tokens per STX
  u6        ;; 6 decimals
  u100000000) ;; 100 STX daily limit
```

2. **Update exchange rate:**
```clarity
(contract-call? .gas-abstraction update-token-rate .my-token u2500000)
```

## Security Considerations

1. **Nonce Management**: Always use sequential nonces to prevent replay attacks
2. **Expiry Times**: Set reasonable expiry blocks (typically 10-100 blocks)
3. **Daily Limits**: Monitor token usage to prevent system abuse
4. **Rate Updates**: Regularly update exchange rates to reflect market conditions
5. **Relayer Stakes**: Ensure adequate stake amounts to incentivize honest behavior

