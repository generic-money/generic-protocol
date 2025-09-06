# Contract Specification: LayerZeroAdapter

## 1. Overview

### Purpose
Default bridge adapter for USDM that uses LayerZero's OFT (Omnichain Fungible Token) standard. This adapter serves as the primary bridging mechanism for most chains, providing reliable cross-chain messaging with built-in security features.

### Key Features
- Implements `IBridgeAdapter` interface
- Uses LayerZero OFT for cross-chain messaging
- Default adapter for chains without specific requirements
- Supports all LayerZero-enabled chains

## 2. Core Functionality

### Bridge Implementation
- Integrates with LayerZero endpoint contracts
- Handles message encoding for OFT transfers
- Manages gas estimation for destination chain execution
- Provides reliable delivery with LayerZero's messaging guarantees

### Supported Chains
Supports all chains where LayerZero is deployed, including:
- Arbitrum, Optimism, Polygon, Avalanche
- Base, BSC, zkSync Era
- And all future LayerZero deployments

## 3. Configuration

### Constructor Parameters
- `lzEndpoint`: LayerZero endpoint address on current chain
- `usdmToken`: Reference to USDM token contract
- `trustedRemotes`: Mapping of chain IDs to trusted remote addresses

### Adapter Parameters
The `adapterParams` in bridge calls can specify:
- Gas limit for destination execution
- Airdrop amount (for gas on destination)
- Custom LayerZero adapter parameters

## 4. Security Features

- **Trusted Remotes**: Only accepts messages from pre-configured USDM contracts on other chains
- **Non-blocking**: Failed messages don't block the channel
- **Rate Limiting**: Inherits rate limiting from USDMBridgeHub
- **Pausable**: Can be paused via the hub in emergencies