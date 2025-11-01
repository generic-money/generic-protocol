// SPDX-License-Identifier: BUSL-1.1
pragma solidity >=0.8.0;

/**
 * @title IBridgeCoordinatorL1Outbound
 * @notice Interface for the L1 outbound bridge coordinator that manages cross-chain transfers
 * @dev Handles outbound bridging operations from Layer 1 to destination chains for GUSD transfers
 */
interface IBridgeCoordinatorL1Outbound {
    /**
     * @notice Initiates a cross-chain bridge transfer from L1 to a destination chain
     * @dev Executes the bridge operation using the specified bridge type and parameters
     * @param bridgeType The type of bridge to use for the transfer (e.g., LayerZero, other protocols)
     * @param chainId The destination chain ID where tokens will be bridged
     * @param onBehalf The address on L1 that is initiating the bridge on behalf of the recipient
     * @param remoteRecipient The recipient address on the destination chain (encoded as bytes32)
     * @param amount The amount of tokens to bridge to the destination chain
     * @param bridgeParams Additional parameters required by the specific bridge implementation
     * @return messageId Unique identifier for the cross-chain message/transaction
     */
    function bridge(
        uint16 bridgeType,
        uint256 chainId,
        address onBehalf,
        bytes32 remoteRecipient,
        uint256 amount,
        bytes calldata bridgeParams
    )
        external
        payable
        returns (bytes32 messageId);

    /**
     * @notice Performs a predeposit operation for a future bridge transfer
     * @dev Allows depositing funds in advance for later bridging to the specified chain
     * @param chainNickname Human-readable identifier for the destination chain
     * @param onBehalf The address initiating the predeposit operation
     * @param remoteRecipient The intended recipient address on the destination chain (encoded as bytes32)
     * @param amount The amount of tokens to predeposit for future bridging
     */
    function predeposit(
        bytes32 chainNickname,
        address onBehalf,
        bytes32 remoteRecipient,
        uint256 amount
    )
        external;
}
