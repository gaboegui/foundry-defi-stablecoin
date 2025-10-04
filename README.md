# Foundry DeFi Stablecoin

This project implements a decentralized stablecoin system using Foundry. The stablecoin, named "GaBo USD Decentralized SC" (G-USDC), is pegged to the US dollar and backed by exogenous collateral (wETH and wBTC).

## Core Contracts

### `DescentralizedStableCoin.sol`

This contract implements the G-USDC stablecoin as an ERC20 token. It includes standard ERC20 functions as well as `mint` and `burn` functions that can only be called by the owner of the contract, the `DSCEngine`.

### `DSCEngine.sol`

This is the core contract of the system and manages all the logic for minting, burning, and collateralization.

**Key Functionality:**

*   **Collateral Management:** Users can deposit wETH and wBTC as collateral. The contract tracks the amount of collateral deposited by each user.
*   **Minting:** Users can mint G-USDC against their deposited collateral, but only if their health factor remains above a minimum threshold. The system is designed to be overcollateralized, meaning the value of the collateral must be significantly higher than the value of the minted stablecoins.
*   **Burning:** Users can burn G-USDC to redeem their collateral.
*   **Liquidation:** If a user's health factor falls below the minimum threshold, other users can liquidate their position to maintain the system's stability. Liquidators are rewarded with a portion of the liquidated collateral.
*   **Price Feeds:** The contract uses Chainlink price feeds to determine the value of the collateral in USD.

## Fuzz Testing

The project includes fuzz tests to ensure the robustness and security of the system. Fuzz testing is a technique where random inputs are provided to the system to find unexpected behavior or vulnerabilities.

*   **`Handler.t.sol`:** This contract defines the functions that are called by the fuzz tester. It includes functions for depositing collateral, redeeming collateral, and minting G-USDC.
*   **`InvariantsTest.t.sol`:** This contract defines the invariants of the system, which are conditions that should always be true. The main invariant is that the total supply of G-USDC should always be less than or equal to the total value of the collateral.
*   **`OpenInvariantsTest.t.sol`:** This contract is similar to `InvariantsTest.t.sol` but is designed to be run with `fail_on_revert = false` in `foundry.toml`. This allows for a more superficial test of the overall contract functionality.

## Foundry

**Foundry is a blazing fast, portable and modular toolkit for Ethereum application development written in Rust.**

Foundry consists of:

- **Forge**: Ethereum testing framework (like Truffle, Hardhat and DappTools).
- **Cast**: Swiss army knife for interacting with EVM smart contracts, sending transactions and getting chain data.
- **Anvil**: Local Ethereum node, akin to Ganache, Hardhat Network.
- **Chisel**: Fast, utilitarian, and verbose solidity REPL.

## Documentation

https://book.getfoundry.sh/

## Usage

### Build

```shell
$ forge build
```

### Test

```shell
$ forge test
```

### Format

```shell
$ forge fmt
```

### Gas Snapshots

```shell
$ forge snapshot
```

### Anvil

```shell
$ anvil
```

### Deploy

```shell
$ forge script script/DeployDSC.s.sol:DeployDSC --rpc-url <your_rpc_url> --private-key <your_private_key>
```

### Cast

```shell
$ cast <subcommand>
```

### Help

```shell
$ forge --help
$ anvil --help
$ cast --help
```

## Donations

If you found this project helpful, feel free to follow me or make a donation!

**ETH/Arbitrum/Optimism/Polygon/BSC/etc Address:** `0x2210C9bD79D0619C5d455523b260cc231f1C2F0D`

## Contact

[![Gabriel Eguiguren P. X](https://img.shields.io/badge/Twitter-1DA1F2?style=for-the-badge&logo=twitter&logoColor=white)](https://x.com/GaBoEgui)
[![Gabriel Eguiguren P. Linkedin](https://img.shields.io/badge/LinkedIn-0077B5?style=for-the-badge&logo=linkedin&logoColor=white)](https://www.linkedin.com/in/gabrieleguiguren/)