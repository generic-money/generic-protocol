# Interface Specification: IBridgeAdapter

## 1. Overview

### Purpose
Standard interface that all bridge adapters must implement to integrate with the ShareBridgeCoordinator. This ensures consistent interaction patterns regardless of the underlying bridge protocol (LayerZero, CCTP, native bridges, etc.). Adapters don't maintain routing logic or chain whitelists - the coordinator controls all bridging permissions. However, adapters do maintain necessary operational state like remote contract addresses and bridge-specific configuration.

## 2. Interface Definition

```solidity
interface IBridgeAdapter {
    // Events
    event BridgeInitiated(
        bytes32 indexed messageId,
        uint256 indexed destChainId,
        address indexed recipient,
        uint256 amount
    );
    
    // Core bridging function
    function bridge(
        uint256 destChainId,
        address recipient,
        uint256 amount,
        bytes calldata adapterParams
    ) external payable returns (bytes32 messageId);
    
    // Fee estimation
    function estimateBridgeFee(
        uint256 destChainId,
        uint256 amount,
        bytes calldata adapterParams
    ) external view returns (uint256 nativeFee);
    
    // Adapter identification
    function adapterType() external pure returns (string memory);
    
    // Coordinator reference
    function bridgeCoordinator() external view returns (address);
}
```

## 3. Function Descriptions

### bridge()
Initiates a bridge transaction to the destination chain. Each adapter implements this differently based on its underlying protocol (LayerZero message, native bridge call, etc.). The adapter assumes the hub has already validated chain support.

### estimateBridgeFee()
Returns the native token fee required for bridging. This allows the hub to collect the correct fee from users.

### adapterType()
Returns a string identifier for the adapter type (e.g., "LayerZero", "CCTP", "ArbitrumNative"). Used for logging and monitoring.

### bridgeCoordinator()
Returns the address of the ShareBridgeCoordinator contract this adapter is connected to. This ensures all adapters maintain a reference to their coordinator, enabling proper L2→L1 callbacks when messages are received from other chains.

## 4. Implementation Requirements

- Adapters only handle message passing, not token management
- Must emit `BridgeInitiated` event for tracking
- Should validate message parameters and revert with clear error messages
- No routing state - no chain whitelists or routing decisions
- Must maintain operational state - remote addresses, bridge configuration
