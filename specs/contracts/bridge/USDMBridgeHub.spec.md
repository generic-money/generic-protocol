# Contract Specification: USDMBridgeHub

## Architecture Overview

```mermaid
graph TB
    subgraph "Mainnet"
        USDM[USDM]

        BridgeHub["USDMBridgeHub"]

        Interface["IBridgeAdapter Interface"]
        subgraph Adapters["Bridge Adapters"]
            LayerZero["LayerZero Adapter (Default)"]
            Native[Native Bridge Adapter]
        end
        USDM -.->|Lock USDM| BridgeHub
        BridgeHub --> Interface
        Interface --> LayerZero
        Interface --> Native
    end

    Adapters -->|Message to Mint| L2["L2 Chains Mint USDM"]
    L2 -->|Message to Unlock| Adapters

```

## 1. Overview

### Purpose

The USDMBridgeHub is the central vault and routing layer for all USDM cross-chain bridging operations on L1. It locks USDM tokens when bridging out and unlocks them when bridging back, while managing multiple bridge adapters through a unified interface. The hub never burns USDM - it only locks/unlocks on L1, while L2 contracts handle minting/burning. The contract is designed to be minimal with an immutable default adapter set at deployment.

### Key Features

- Single entry point for all USDM bridging operations
- Locks USDM on L1 when bridging out, unlocks when bridging back
- Maintains whitelist of supported chains
- Immutable default LayerZero adapter with per-chain override options
- Minimal governance - only chain support and preferred adapters can be updated

## 2. Core Components

### Token Flow

**Bridging Out (L1 → L2):**

1. User calls `bridge()` on USDMBridgeHub
2. Hub locks USDM tokens from user
3. Hub routes to appropriate adapter
4. Adapter sends message to L2
5. L2 receives message and mints USDM to recipient

**Bridging Back (L2 → L1):**

1. User initiates bridge on L2
2. L2 burns USDM tokens
3. L2 sends message via bridge to L1
4. Bridge adapter receives message on L1
5. Adapter calls `receiveMessage()` on USDMBridgeHub
6. Hub validates and unlocks USDM to recipient

### Chain Support & Routing

**Key Mappings:**

- `supportedChains[chainId]` - Whitelist of chains allowed for bridging
- `preferredAdapter[chainId]` - Optional adapter override for specific chains
- `defaultAdapter` - Immutable LayerZero adapter used when no preferred adapter set (set at deployment)

### Route Selection

```
1. Require supportedChains[chainId] == true
2. If preferredAdapter[chainId] is set, use that adapter
3. Otherwise, use defaultAdapter (LayerZero)
```

### Adapter Management

- All adapters implement `IBridgeAdapter` interface
- Adapters are stateless - they only handle message passing
- Hub maintains all chain support and routing logic
- Preferred adapters can be set per chain (default adapter is immutable)

## 3. Main Functions

### User Functions

- `bridge(chainId, recipient, amount, params)` - Bridge USDM to another chain
- `estimateBridgeFee(chainId, amount)` - Get fee estimate for bridging
- `isChainSupported(chainId)` - Returns `supportedChains[chainId]`

### Receiver Functions (Called by Adapters)

- `receiveMessage(srcChainId, sender, recipient, amount, nonce)` - Process incoming bridge message from L2 and unlock USDM

### Admin Functions

- `setSupportedChain(chainId, supported)` - Add/remove chain from whitelist
- `setPreferredAdapter(chainId, adapter)` - Set adapter for specific chain

## 4. Security Features

- **Adapter Isolation**: Compromised adapter cannot affect others
- **Message Validation**: Only authorized adapters can call receiveMessage()
- **Replay Protection**: Handled at the bridge protocol level (LayerZero, CCTP, etc.)
- **Amount Verification**: Validates unlock amounts match original bridge amounts
- **Minimal Attack Surface**: No pausable functionality, minimal governance

## 5. Integration Points

- **USDM Token**: Transfers tokens to/from hub for locking/unlocking (no burn on L1)
- **Bridge Adapters**: Each adapter handles specific bridge protocol
- **L2 Contracts**: Separate contracts on L2 handle minting/burning USDM
