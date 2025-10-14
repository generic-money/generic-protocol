// SPDX-License-Identifier: BUSL-1.1
pragma solidity >=0.8.0;

/**
 * @title IBridgeAdapter
 * @notice Standard interface that all bridge adapters must implement to integrate with the BridgeCoordinator
 * @dev Adapters handle message passing, not token management. The coordinator controls routing and permissions.
 */
interface IBridgeAdapter {
    function bridge(
        uint256 chainId,
        bytes32 receiver,
        bytes calldata message,
        bytes calldata bridgeParams
    )
        external
        payable
        returns (bytes32 messageId);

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
