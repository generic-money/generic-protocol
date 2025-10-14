// SPDX-License-Identifier: BUSL-1.1
pragma solidity >=0.8.0;

/**
 * @title IBridgeAdapter
 * @notice Standard interface that all bridge adapters must implement to integrate with the BridgeCoordinator
 * @dev Adapters handle message passing, not token management. The coordinator controls routing and permissions.
 */
interface IBridgeAdapter {
    /**
     * @notice Sends a message to a specified chain through the bridge protocol
     * @dev The adapter handles protocol-specific message encoding and transmission
     * @param chainId The destination chain ID where the message should be sent
     * @param receiver The address (as bytes32) that will receive the message on the destination chain
     * @param message The encoded message data to be transmitted
     * @param bridgeParams Protocol-specific parameters required for the bridge operation
     * @return messageId A unique identifier for tracking the bridged message
     */
    function bridge(
        uint256 chainId,
        bytes32 receiver,
        bytes calldata message,
        bytes calldata bridgeParams
    )
        external
        payable
        returns (bytes32 messageId);

    /**
     * @notice Estimates the native token fee required to bridge a message to the specified chain
     * @dev Used by the coordinator to calculate costs before executing bridge operations
     * @param chainId The destination chain ID for fee estimation
     * @param message The message data that would be bridged (affects fee calculation)
     * @param bridgeParams Protocol-specific parameters that may affect fee calculation
     * @return nativeFee The estimated fee in native tokens (wei) required for the bridge operation
     */
    function estimateBridgeFee(
        uint256 chainId,
        bytes calldata message,
        bytes calldata bridgeParams
    )
        external
        view
        returns (uint256 nativeFee);

    /**
     * @notice Returns the unique identifier for the bridge protocol this adapter implements
     * @dev This ensures the coordinator can route messages correctly based on bridge type
     * @return The bridge type as a uint16
     */
    function bridgeType() external view returns (uint16);

    /**
     * @notice Returns the address of the bridge coordinator this adapter is connected to
     * @dev This ensures all adapters maintain a reference to their coordinator for callbacks
     * @return The address of the ShareBridgeCoordinator contract
     */
    function bridgeCoordinator() external view returns (address);
}
