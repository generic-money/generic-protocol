# Contract Specification: LayerZeroAdapter

## 1. Overview

### Purpose
Default bridge adapter for USDM that uses LayerZero's **OApp** (Omnichain Application) for cross-chain messaging. This adapter purely handles message passing between chains - it does NOT hold or manage tokens. The USDMBridgeHub handles all token locking/unlocking, while this adapter only sends and receives cross-chain messages via LayerZero.

### Key Features
- Implements `IBridgeAdapter` interface
- Uses LayerZero **OApp** for cross-chain messaging only
- No routing state - doesn't maintain chain whitelists or routing logic
- Does NOT hold tokens - only passes messages
- Default adapter used by USDMBridgeHub

## 2. Core Functionality

### Bridge Implementation (OApp Messaging)
- Inherits from LayerZero's `OApp` base contract
- Encodes bridge messages (recipient, amount, nonce)
- Sends messages via LayerZero endpoint
- Receives and decodes messages from other chains
- Calls back to USDMBridgeHub for token operations
- Manages gas estimation for destination chain execution
- Provides reliable delivery with LayerZero's messaging guarantees

### Chain Support Philosophy
- Adapter can technically message any LayerZero-enabled chain
- Hub determines which chains are actually allowed
- Adapter doesn't maintain any chain whitelist

## 3. Configuration & State

### Constructor Parameters
- `lzEndpoint`: LayerZero endpoint address on current chain
- `bridgeHub`: Reference to USDMBridgeHub for callbacks
- `delegate`: Address authorized to configure LayerZero settings

### Operational State (Required)
The adapter maintains essential operational configuration:
- `mapping(uint256 => bytes32) trustedRemotes` - Maps chain IDs to remote USDM contract addresses
- `address lzEndpoint` - LayerZero endpoint for this chain
- `address bridgeHub` - Authorized hub that can call this adapter
- LayerZero security settings (DVNs, executors, etc.)

### Adapter Parameters
The `adapterParams` in bridge calls can specify:
- Gas limit for destination execution
- Airdrop amount (for gas on destination)
- Custom LayerZero adapter parameters

## 4. Message Flow

### L1 → L2 Flow:
1. USDMBridgeHub calls `adapter.bridge()` with recipient and amount
2. LayerZeroAdapter encodes the message
3. Sends message via LayerZero endpoint to L2
4. L2 LayerZero adapter receives and processes message
5. L2 adapter triggers minting to recipient

### L2 → L1 Flow:
1. L2 burns USDM and sends message via LayerZero
2. L1 LayerZeroAdapter receives the message via `_lzReceive()`
3. Adapter decodes message (recipient, amount, nonce)
4. Calls `bridgeHub.receiveMessage()` to trigger unlock
5. USDMBridgeHub unlocks tokens to recipient

## 5. Security Features

- **Trusted Remotes**: Only accepts messages from pre-configured USDM contracts on other chains
- **Non-blocking**: Failed messages don't block the channel
- **No Routing Logic**: Doesn't decide which chains are allowed (hub controls this)
- **Message-only**: Adapter never holds tokens, only passes messages
- **Rate Limiting**: Enforced by USDMBridgeHub, not the adapter
- **Access Control**: Only callable by USDMBridgeHub