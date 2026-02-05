# Havilah Upgradeable Smart Contract

A Starknet smart contract demonstrating the upgradeable contract pattern. This project shows how to upgrade a deployed contract's implementation while preserving all stored data.

## What is an Upgradeable Contract?

In Starknet, contracts are split into two parts:
- **Contract Class**: The code/logic (like a blueprint)
- **Contract Instance**: The deployed contract with storage (like a building)

When you upgrade a contract, you replace the class (blueprint) but keep the instance (building) with all its data intact.

## Project Structure

```
├── src/
│   ├── lib.cairo           # Module exports
│   ├── havilah_v0.cairo    # Version 0 - Basic features
│   └── havilah_v1.cairo    # Version 1 - Enhanced features
├── tests/
│   └── test_havilah.cairo  # Test suite
├── Scarb.toml              # Package config
└── README.md
```

## Features

### Version 0 (Initial)
- Owner-based access control
- Deposit and withdraw funds
- Transfer ownership
- Upgrade to newer versions

### Version 1 (Upgraded)
All V0 features plus:
- Pause/unpause the contract
- Set maximum withdrawal limits
- Add/remove admin roles

## Prerequisites

- [Scarb](https://docs.swmansion.com/scarb/) (Cairo package manager)
- [Starknet Foundry](https://foundry-rs.github.io/starknet-foundry/) (for testing)
- [starkli](https://github.com/xJonathanLEI/starkli) (for deployment)

## Quick Start

### 1. Build the Contract

```bash
scarb build
```

### 2. Run Tests

```bash
snforge test
```

## Deployment Guide

### Step 1: Start Local Devnet

```bash
starknet-devnet --seed 0
```

### Step 2: Set Up Account

```bash
# Export devnet account (uses pre-funded account from seed 0)
export STARKNET_RPC=http://127.0.0.1:5050
export STARKNET_ACCOUNT=~/.starkli-wallets/deployer/account.json
export STARKNET_KEYSTORE=~/.starkli-wallets/deployer/keystore.json
```

### Step 3: Declare Contract Classes

```bash
# Declare V0
starkli declare target/dev/havilah_upgradeable_HavilahV0.contract_class.json

# Declare V1
starkli declare target/dev/havilah_upgradeable_HavilahV1.contract_class.json
```

### Step 4: Deploy V0

```bash
# Deploy with your address as owner
starkli deploy <V0_CLASS_HASH> <OWNER_ADDRESS>
```

### Step 5: Interact with Contract

```bash
# Check version (should return 0)
starkli call <CONTRACT_ADDRESS> version

# Deposit funds
starkli invoke <CONTRACT_ADDRESS> deposit u256:1000

# Check balance
starkli call <CONTRACT_ADDRESS> get_balance <YOUR_ADDRESS>
```

### Step 6: Upgrade to V1

```bash
# Upgrade (only owner can do this)
starkli invoke <CONTRACT_ADDRESS> upgrade <V1_CLASS_HASH>

# Verify version (should return 1)
starkli call <CONTRACT_ADDRESS> version

# Your balance is still there!
starkli call <CONTRACT_ADDRESS> get_balance <YOUR_ADDRESS>
```

### Step 7: Use V1 Features

```bash
# Set max withdrawal limit
starkli invoke <CONTRACT_ADDRESS> set_max_withdrawal u256:500

# Pause the contract
starkli invoke <CONTRACT_ADDRESS> pause

# Add an admin
starkli invoke <CONTRACT_ADDRESS> add_admin <ADMIN_ADDRESS>
```

## How Upgrades Work

```
┌─────────────────┐     ┌─────────────────┐
│   HavilahV0     │     │   HavilahV1     │
│   (Class)       │     │   (Class)       │
└────────┬────────┘     └────────┬────────┘
         │                       │
         │  replace_class_syscall│
         │  ─────────────────────│
         ▼                       ▼
┌─────────────────────────────────────────┐
│         Contract Instance               │
│  ┌───────────────────────────────────┐  │
│  │     Storage (Preserved!)          │  │
│  │  - owner: 0x123...                │  │
│  │  - balances: {user: 1000}         │  │
│  │  - total_deposits: 1000           │  │
│  └───────────────────────────────────┘  │
└─────────────────────────────────────────┘
```

## Key Concepts

1. **Class Hash**: Unique identifier for contract code
2. **replace_class_syscall**: System call to swap contract implementation
3. **Storage Persistence**: Data remains unchanged after upgrade
4. **Access Control**: Only owner can trigger upgrades

## Security Considerations

- Only the owner can upgrade the contract
- V1 storage extends V0 (never modify existing storage layout)
- Zero address and zero class hash checks prevent accidents
- Pausability allows emergency stops

## License

MIT
