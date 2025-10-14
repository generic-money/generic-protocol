// SPDX-License-Identifier: BUSL-1.1
pragma solidity >=0.8.0;

/**
 * @title IBridgeCoordinator
 * @notice Interface for coordinating cross-chain bridge operations for share tokens
 * @dev Manages routing between different bridge adapters and handles inbound/outbound bridging
 */
interface IBridgeCoordinator {
    /**
     * @notice Emitted when shares are bridged out to another chain
     * @param bridgeType The type of bridge protocol used for the operation
     * @param destChainId The destination chain ID where shares were sent
     * @param sender The address that initiated the bridge operation
     * @param remoteRecipient The recipient address on the destination chain (as bytes32)
     * @param amount The amount of shares bridged out
     * @param messageId Unique identifier for tracking the bridge message
     */
    event BridgedOut(
        uint16 bridgeType,
        uint256 indexed destChainId,
        address indexed sender,
        bytes32 indexed remoteRecipient,
        uint256 amount,
        bytes32 messageId
    );

    /**
     * @notice Emitted when shares are bridged in from another chain
     * @param bridgeType The type of bridge protocol used for the operation
     * @param srcChainId The source chain ID where shares were sent from
     * @param remoteSender The sender address on the source chain (as bytes32)
     * @param recipient The recipient address on this chain that received the shares
     * @param amount The amount of shares bridged in
     * @param messageId Unique identifier for tracking the bridge message
     */
    event BridgedIn(
        uint16 bridgeType,
        uint256 indexed srcChainId,
        bytes32 indexed remoteSender,
        address indexed recipient,
        uint256 amount,
        bytes32 messageId
    );

    /**
     * @notice Structure representing a cross-chain bridge message
     * @param omnichainSender The sender address encoded as bytes32 for cross-chain compatibility
     * @param omnichainRecipient The recipient address encoded as bytes32 for cross-chain compatibility
     * @param amount The amount of tokens being bridged
     */
    struct Message {
        bytes32 omnichainSender;
        bytes32 omnichainRecipient;
        uint256 amount;
    }

    /**
     * @notice Bridges shares to another chain using the specified bridge protocol
     * @dev Restricts (lock or burn) shares on this chain and sends a message to release equivalent shares
     * on destination chain
     * @param bridgeType The identifier for the bridge protocol to use (must have registered adapter)
     * @param chainId The destination chain ID
     * @param remoteRecipient The recipient address on the destination chain (encoded as bytes32)
     * @param amount The amount of shares to bridge
     * @param bridgeParams Protocol-specific parameters required by the bridge adapter
     * @return messageId Unique identifier for tracking the cross-chain message
     */
    function bridge(
        uint16 bridgeType,
        uint256 chainId,
        bytes32 remoteRecipient,
        uint256 amount,
        bytes calldata bridgeParams
    )
        external
        payable
        returns (bytes32 messageId);

    /**
     * @notice Settles an inbound bridge operation by releasing (unlocking or minting) shares to the recipient
     * @dev Called by bridge adapters when receiving cross-chain messages to complete bridge-in operations
     * @param bridgeType The identifier for the bridge protocol that received the message
     * @param chainId The source chain ID where the bridge operation originated
     * @param remoteSender The original sender address on the source chain (encoded as bytes32)
     * @param message The encoded bridge message containing recipient and amount data
     * @param messageId Unique identifier for tracking the cross-chain message
     */
    function settleInboundBridge(
        uint16 bridgeType,
        uint256 chainId,
        bytes32 remoteSender,
        bytes calldata message,
        bytes32 messageId
    )
        external;
}
