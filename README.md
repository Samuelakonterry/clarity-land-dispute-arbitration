# Clarity Land Dispute Arbitration

A decentralized land dispute arbitration system built on the Stacks blockchain using Clarity smart contracts.

## Overview

This project provides a transparent and fair mechanism for resolving land disputes through blockchain-based arbitration. The system enables parties to submit disputes, present evidence, and receive impartial rulings from staked mediators.

## Features

### Core Functionality
- **Dispute Case Management**: Create and track land dispute cases with detailed information
- **Evidence Tracking**: Submit and verify evidence with immutable on-chain storage
- **Mediator Staking**: Mediators must stake tokens to participate in arbitration
- **Voting Mechanism**: Weighted voting system based on mediator stakes
- **Transparent Rulings**: All decisions are recorded on-chain for complete transparency
- **Dispute Resolution**: Final verdict publishing with automatic mediator rewards

### Key Benefits
- **Decentralization**: No central authority controls the arbitration process
- **Transparency**: All actions and decisions are publicly verifiable
- **Fairness**: Staking mechanisms incentivize honest mediator behavior
- **Immutability**: Evidence and rulings cannot be altered after submission
- **Accountability**: All participants are cryptographically identified

## Smart Contracts

### arbitration-engine.clar
The main contract that coordinates the entire dispute resolution process:
- Dispute case creation and management
- Mediator registration and stake management
- Evidence submission and tracking
- Voting and consensus mechanisms
- Final verdict publication
- Reward distribution

## Technical Stack

- **Blockchain**: Stacks
- **Smart Contract Language**: Clarity
- **Development Framework**: Clarinet
- **Testing**: Vitest

## Project Structure

```
clarity-land-dispute-arbitration/
├── contracts/
│   └── arbitration-engine.clar
├── tests/
│   └── arbitration-engine.test.ts
├── settings/
│   ├── Devnet.toml
│   ├── Testnet.toml
│   └── Mainnet.toml
├── Clarinet.toml
├── package.json
└── README.md
```

## Getting Started

### Prerequisites
- Clarinet CLI installed
- Node.js (v16 or higher)
- npm or yarn

### Installation

1. Clone the repository:
```bash
git clone <repository-url>
cd clarity-land-dispute-arbitration
```

2. Install dependencies:
```bash
npm install
```

### Development

Check contract syntax:
```bash
clarinet check
```

Run tests:
```bash
npm test
```

Start local development environment:
```bash
clarinet integrate
```

## Usage

### Creating a Dispute
1. Call `create-dispute` with land details and parties involved
2. Submit initial evidence using `submit-evidence`
3. Mediators can register to arbitrate the case

### Arbitration Process
1. Mediators stake tokens to participate
2. Evidence is reviewed and additional submissions are accepted
3. Mediators cast votes based on evidence
4. Final verdict is determined by weighted voting
5. Rewards are distributed to mediators

## Security Considerations

- All mediators must stake tokens to participate
- Evidence submissions are timestamped and immutable
- Voting weights are proportional to stake amounts
- Only authorized parties can submit evidence for their cases
- Contract owner has limited administrative functions

## License

MIT

## Contributing

Contributions are welcome! Please open an issue or submit a pull request.

## Contact

For questions or support, please open an issue in the repository.
