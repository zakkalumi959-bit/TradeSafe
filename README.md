TradeSafe is a decentralized escrow smart contract system built on Stacks blockchain that protects both buyers and sellers in local marketplace transactions. It provides secure, trustless transactions between parties who don't know each other by holding funds in escrow until both parties fulfill their obligations.

## Overview

TradeSafe acts as a neutral intermediary that holds the buyer's payment in escrow until the seller delivers the goods or services as agreed. This eliminates the risk of fraud for both parties and ensures fair transactions in local marketplaces.

## Key Features

### 🔐 Secure Escrow System
- Funds are locked in the smart contract until transaction conditions are met
- Multiple security checkpoints prevent unauthorized fund releases
- Built-in dispute resolution mechanism

### 💰 Multi-Currency Support
- Support for STX and SIP-010 tokens
- Flexible payment options for different market needs
- Automatic fee calculation and distribution

### 📋 Comprehensive Listing Management
- Create detailed product/service listings
- Set custom terms and conditions
- Define delivery timeframes and requirements

### ⚖️ Fair Dispute Resolution
- Built-in arbitration system
- Evidence submission capabilities
- Fair resolution for disputed transactions

### 🕐 Time-Based Protection
- Automatic timeouts to prevent indefinite locks
- Grace periods for both buyers and sellers
- Emergency release mechanisms

## System Components

### Listings
- **Create Listing**: Sellers create listings with item details, price, and terms
- **Browse Listings**: Buyers can view available items and their conditions
- **Listing Status**: Track the status of each listing (active, in-escrow, completed, disputed)

### Escrow Process
1. **Initiate Purchase**: Buyer deposits funds to start escrow
2. **Seller Confirmation**: Seller confirms the order and begins fulfillment
3. **Delivery**: Seller marks item as delivered
4. **Release**: Buyer confirms receipt and releases escrow funds
5. **Completion**: Funds are transferred to seller, transaction completed

### Dispute Resolution
- Either party can raise disputes during the escrow period
- Evidence submission system for dispute cases
- Arbitrator assignment and resolution process
- Fair fund distribution based on dispute outcomes

## Smart Contract Functions

### Core Operations
- `create-listing`: Create a new marketplace listing
- `purchase-item`: Initiate escrow for a specific listing
- `confirm-delivery`: Seller confirms item delivery
- `release-escrow`: Buyer releases funds to seller
- `dispute-transaction`: Raise a dispute on active escrow

### Management Functions
- `cancel-listing`: Cancel an active listing
- `withdraw-escrow`: Emergency fund recovery (time-based)
- `resolve-dispute`: Administrative dispute resolution
- `update-listing`: Modify listing details

### Query Functions
- `get-listing`: Retrieve listing details
- `get-escrow`: Get escrow transaction information
- `get-user-stats`: User transaction history and ratings

## Security Features

- **Multi-signature Protection**: Critical operations require multiple confirmations
- **Time-lock Mechanisms**: Automatic release after specified timeframes
- **Fund Recovery**: Emergency mechanisms for stuck transactions
- **Audit Trail**: Complete transaction history and event logging

## Getting Started

### Prerequisites
- Clarinet CLI installed
- Stacks wallet for testing
- Basic understanding of Clarity smart contracts

### Installation
```bash
git clone <repository>
cd TradeSafe
clarinet check
```

### Testing
```bash
clarinet test
```

### Deployment
```bash
clarinet deploy
```

## Usage Example

1. Seller creates a listing for a laptop at 500 STX
2. Buyer finds the listing and initiates purchase by depositing 500 STX
3. Seller sees the escrow and ships the laptop
4. Buyer receives laptop and releases the escrow
5. Seller receives 500 STX (minus fees)

## Technical Details

- **Blockchain**: Stacks
- **Language**: Clarity
- **Token Standards**: STX, SIP-010
- **Security**: Multi-sig, time-locks, dispute resolution

## Contributing

This is a demonstration project showing escrow marketplace functionality on Stacks blockchain.

## License

MIT License - See LICENSE file for details

---

*TradeSafe: Secure local marketplace transactions with blockchain-powered escrow protection.*