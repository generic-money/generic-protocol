# Contract Specification: LayerZeroAdapter

## 1. Overview

### Purpose
Default bridge adapter for the ERC-7575 share token that uses LayerZero's **OApp** (Omnichain Application) for cross-chain messaging. This adapter purely handles message passing between chains - it does NOT hold or manage tokens. The ShareBridgeCoordinator handles all token locking/unlocking, while this adapter only sends and receives cross-chain messages via LayerZero.

### Key Features
- Implements `IBridgeAdapter` interface
- Uses LayerZero **OApp** for cross-chain messaging (to be implemented)
- Does NOT hold tokens - only passes messages
- Default adapter used by ShareBridgeCoordinator

## 2. Core Functionality

### Basic Implementation
Currently provides a minimal implementation of the IBridgeAdapter interface with:
- `bridge()` - Initiates bridge transaction (empty implementation)
- `estimateBridgeFee()` - Returns fee estimate (returns 0)
- `adapterType()` - Returns adapter type identifier (returns empty string)
- `bridgeCoordinator()` - Returns the connected coordinator address (auto-generated getter)

### State
- `address public immutable coordinator` - Reference to the ShareBridgeCoordinator contract

## 3. Constructor

### Parameters
- `_bridgeCoordinator`: Reference to ShareBridgeCoordinator for callbacks

## 4. Future Implementation

The full LayerZero integration will include:
- LayerZero OApp inheritance
- Message encoding/decoding
- Cross-chain message handling
- Trusted remote configuration
- Chain ID mappings
- Security settings (DVNs, executors)

## 5. Message Flow (To Be Implemented)

### L1 → L2 Flow:
1. ShareBridgeCoordinator calls `adapter.bridge()` with recipient and amount
2. LayerZeroAdapter encodes the message
3. Sends message via LayerZero endpoint to L2
4. L2 LayerZero adapter receives and processes message
5. L2 adapter triggers minting to recipient

### L2 → L1 Flow:
1. L2 burns the bridged share token and sends the message via LayerZero
2. L1 LayerZeroAdapter receives the message
3. Adapter decodes message (recipient, amount, nonce)
4. Calls `bridgeCoordinator.receiveMessage()` to trigger unlock
5. ShareBridgeCoordinator unlocks share tokens to the recipient

## 6. Security Features (To Be Implemented)

- **Trusted Remotes**: Only accepts messages from pre-configured share-token contracts on other chains
- **Non-blocking**: Failed messages don't block the channel
- **Message-only**: Adapter never holds tokens, only passes messages
- **Access Control**: Only callable by ShareBridgeCoordinator
