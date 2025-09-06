# Interface Specification: IBridgeAdapter

## 1. Overview

### Purpose
Standard interface that all bridge adapters must implement to integrate with the USDMBridgeHub. This ensures consistent interaction patterns regardless of the underlying bridge protocol (LayerZero, CCTP, native bridges, etc.).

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
    
    // Chain support check
    function isChainSupported(
        uint256 chainId
    ) external view returns (bool);
    
    // Adapter identification
    function adapterType() external pure returns (string memory);
}
```

## 3. Function Descriptions

### bridge()
Initiates a bridge transaction to the destination chain. Each adapter implements this differently based on its underlying protocol (LayerZero message, CCTP burn, native bridge deposit, etc.).

### estimateBridgeFee()
Returns the native token fee required for bridging. This allows the hub to collect the correct fee from users.

### isChainSupported()
Checks if this adapter supports bridging to a specific chain. The hub uses this to validate routing decisions.

### adapterType()
Returns a string identifier for the adapter type (e.g., "LayerZero", "CCTP", "ArbitrumNative"). Used for logging and monitoring.

## 4. Implementation Requirements

- Adapters must handle the actual token locking/burning based on their bridge type
- Must emit `BridgeInitiated` event for tracking
- Should validate all inputs and revert with clear error messages
- Must be stateless where possible to allow for easy upgrades