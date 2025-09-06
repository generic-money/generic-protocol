# Contract Specification: USDMBridgeHub

## Architecture Overview

```mermaid
graph TB
    subgraph "Ethereum Mainnet"
        USDM[USDM Token Contract]
        
        BridgeHub["USDMBridgeHub
        • Locks/Unlocks USDM
        • Bridge Registry
        • Route Selection
        • Emergency Pause"]
        
        Interface["IBridgeAdapter Interface
        • bridge()
        • estimateFees()
        • adapterType()"]
        
        LayerZero["LayerZero Adapter
        (Default)"]
        Native[Native Bridge Adapter]
        
        USDM -.->|Lock USDM| BridgeHub
        BridgeHub --> Interface
        Interface --> LayerZero
        Interface --> Native
    end
    
    BridgeHub -->|Message to Mint| L2["L2 Chains
    Mint USDM"]
    L2 -->|Message to Unlock| BridgeHub
```

## 1. Overview

### Purpose

The USDMBridgeHub is the central vault and routing layer for all USDM cross-chain bridging operations on L1. It locks USDM tokens when bridging out and unlocks them when bridging back, while managing multiple bridge adapters through a unified interface. The hub never burns USDM - it only locks/unlocks on L1, while L2 contracts handle minting/burning.

### Key Features

- Single entry point for all USDM bridging operations
- Locks USDM on L1 when bridging out, unlocks when bridging back
- Maintains whitelist of supported chains
- Registry of multiple bridge adapters with hot-swap capability
- Default LayerZero with per-chain override options
- Emergency pause and rate limiting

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
- `defaultAdapter` - LayerZero adapter used when no preferred adapter set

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
- Controller can register/unregister adapters

## 3. Main Functions

### User Functions

- `bridge(chainId, recipient, amount, params)` - Bridge USDM to another chain
- `estimateBridgeFee(chainId, amount)` - Get fee estimate for bridging
- `isChainSupported(chainId)` - Returns `supportedChains[chainId]`

### Receiver Functions (Called by Adapters)

- `receiveMessage(srcChainId, sender, recipient, amount, nonce)` - Process incoming bridge message from L2
- `processUnlock(recipient, amount, messageId)` - Internal function to unlock USDM after validation

### Admin Functions

- `setSupportedChain(chainId, supported)` - Add/remove chain from whitelist
- `registerAdapter(adapter)` - Add new bridge adapter
- `setPreferredAdapter(chainId, adapter)` - Set adapter for specific chain
- `setPaused(paused)` - Emergency pause mechanism
- `setRateLimit(limit, window)` - Configure rate limiting

## 4. Security Features

- **Rate Limiting**: Per-user and global limits to prevent excessive bridging
- **Emergency Pause**: Can halt all bridging operations
- **Adapter Isolation**: Compromised adapter cannot affect others
- **Access Control**: Only controller can modify adapter registry
- **Message Validation**: Only registered adapters can call receiveMessage()
- **Replay Protection**: Nonce tracking prevents processing same message twice
- **Amount Verification**: Validates unlock amounts match original bridge amounts

## 5. Integration Points

- **USDM Token**: Transfers tokens to/from hub for locking/unlocking (no burn on L1)
- **Controller**: Uses protocol controller for access control
- **Bridge Adapters**: Each adapter handles specific bridge protocol
- **L2 Contracts**: Separate contracts on L2 handle minting/burning USDM
