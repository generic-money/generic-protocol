// SPDX-License-Identifier: BUSL-1.1
pragma solidity >=0.8.0;

/**
 * @title IBridgeAdapter
 * @notice Standard interface that all bridge adapters must implement to integrate with the ShareBridgeCoordinator
 * @dev Adapters handle message passing, not token management. The hub controls routing and permissions.
 */
interface IBridgeAdapter {
    /**
     * @notice Emitted when a bridge transaction is initiated
     * @param messageId Unique identifier for the bridge message
     * @param destChainId Destination chain identifier
     * @param recipient Address receiving tokens on destination chain
     * @param amount Amount of tokens being bridged
     */
    event BridgeInitiated(
        bytes32 indexed messageId, uint256 indexed destChainId, address indexed recipient, uint256 amount
    );

    /**
     * @notice Initiates a bridge transaction to the destination chain
     * @dev Each adapter implements this differently based on its underlying protocol
     * @param destChainId The destination chain ID
     * @param recipient Address to receive tokens on destination chain
     * @param amount Amount of tokens to bridge
     * @param adapterParams Bridge-specific parameters
     * @return messageId Unique identifier for tracking the bridge transaction
     */
    function bridge(
        uint256 destChainId,
        address recipient,
        uint256 amount,
        bytes calldata adapterParams
    )
        external
        payable
        returns (bytes32 messageId);

    /**
     * @notice Returns the native token fee required for bridging
     * @param destChainId The destination chain ID
     * @param amount Amount of tokens to bridge
     * @param adapterParams Bridge-specific parameters
     * @return nativeFee The fee amount in native tokens
     */
    function estimateBridgeFee(
        uint256 destChainId,
        uint256 amount,
        bytes calldata adapterParams
    )
        external
        view
        returns (uint256 nativeFee);

    /**
     * @notice Returns a string identifier for the adapter type
     * @return The adapter type identifier (e.g., "LayerZero", "CCTP")
     */
    function adapterType() external pure returns (string memory);

    /**
     * @notice Returns the address of the bridge coordinator this adapter is connected to
     * @dev This ensures all adapters maintain a reference to their coordinator for callbacks
     * @return The address of the ShareBridgeCoordinator contract
     */
    function bridgeCoordinator() external view returns (address);
}
