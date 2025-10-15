# Interface Specification: IBridgeAdapter

## 1. Overview

### Purpose
Standard interface that all bridge adapters must implement to integrate with the BridgeCoordinator. This ensures consistent interaction patterns regardless of the underlying bridge protocol (LayerZero, CCTP, native bridges, etc.). Adapters handle message passing, not token management. The coordinator controls routing and permissions.

## 2. Interface Definition

```solidity
interface IBridgeAdapter {
    // Core bridging function
    function bridge(
        uint256 chainId,
        bytes32 receiver,
        bytes calldata message,
        bytes calldata bridgeParams
    ) external payable returns (bytes32 messageId);

    // Fee estimation
    function estimateBridgeFee(
        uint256 chainId,
        bytes calldata message,
        bytes calldata bridgeParams
    ) external view returns (uint256 nativeFee);

    // Bridge type identifier
    function bridgeType() external view returns (uint16);

    // Coordinator reference
    function bridgeCoordinator() external view returns (address);
}
```

## 3. Function Descriptions

### bridge()
```solidity
function bridge(
    uint256 chainId,
    bytes32 receiver,
    bytes calldata message,
    bytes calldata bridgeParams
) external payable returns (bytes32 messageId);
```
Sends a message to a specified chain through the bridge protocol. The adapter handles protocol-specific message encoding and transmission. Parameters:
- `chainId`: The destination chain ID where the message should be sent
- `receiver`: The address (as bytes32) that will receive the message on the destination chain
- `message`: The encoded message data to be transmitted
- `bridgeParams`: Protocol-specific parameters required for the bridge operation
- Returns: A unique identifier for tracking the bridged message

### estimateBridgeFee()
```solidity
function estimateBridgeFee(
    uint256 chainId,
    bytes calldata message,
    bytes calldata bridgeParams
) external view returns (uint256 nativeFee);
```
Estimates the native token fee required to bridge a message to the specified chain. Used by the coordinator to calculate costs before executing bridge operations. Parameters:
- `chainId`: The destination chain ID for fee estimation
- `message`: The message data that would be bridged (affects fee calculation)
- `bridgeParams`: Protocol-specific parameters that may affect fee calculation
- Returns: The estimated fee in native tokens (wei) required for the bridge operation

### bridgeType()
```solidity
function bridgeType() external view returns (uint16);
```
Returns the unique identifier for the bridge protocol this adapter implements. This ensures the coordinator can route messages correctly based on bridge type.

### bridgeCoordinator()
```solidity
function bridgeCoordinator() external view returns (address);
```
Returns the address of the bridge coordinator this adapter is connected to. This ensures all adapters maintain a reference to their coordinator for callbacks.

## 4. Implementation Requirements

### Core Requirements
- Adapters handle message passing, not token management
- Must implement all four interface functions: `bridge()`, `estimateBridgeFee()`, `bridgeType()`, and `bridgeCoordinator()`
- Should validate message parameters and revert with clear error messages for invalid inputs
- Must return a unique `messageId` for tracking cross-chain messages
- Should handle protocol-specific encoding/decoding of messages and parameters

### Integration Requirements
- `bridgeType()` must return a consistent uint16 identifier for the protocol
- `bridgeCoordinator()` must return the address of the coordinator that deployed/configured the adapter
- Adapters should be stateless regarding routing decisions - the coordinator controls which chains are supported
- Fee estimation should be accurate to prevent transaction failures due to insufficient fees

### Security Considerations
- Only the configured coordinator should be able to call `bridge()` function
- Adapters should validate that `receiver` addresses are properly formatted for the destination chain
- Protocol-specific validation should be performed on `bridgeParams` to prevent malicious usage
