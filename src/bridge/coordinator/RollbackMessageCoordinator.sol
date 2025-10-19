// SPDX-License-Identifier: BUSL-1.1
pragma solidity 0.8.29;

import { BaseBridgeCoordinator } from "./BaseBridgeCoordinator.sol";

abstract contract RollbackMessageCoordinator is BaseBridgeCoordinator {
    /**
     * @notice Emitted when a rollback bridge operation is initiated
     * @param remoteRecipient The recipient address on the destination chain (as bytes32)
     * @param amount The amount of shares to rollback
     * @param rollbackedMessageId The original message ID that is being rollbacked
     * @param messageId The unique identifier for tracking the rollback message
     */
    event RollbackedOut(
        bytes32 remoteRecipient, uint256 amount, bytes32 indexed rollbackedMessageId, bytes32 indexed messageId
    );
    /**
     * @notice Emitted when a rollback bridge operation is settled inbound
     * @param recipient The recipient address on this chain that received the rolled back shares
     * @param amount The amount of shares rolled back in
     * @param rollbackedMessageId The original message ID that is being rollbacked
     * @param messageId The unique identifier for tracking the rollback message
     */
    event RollbackedIn(
        address recipient, uint256 amount, bytes32 indexed rollbackedMessageId, bytes32 indexed messageId
    );

    /**
     * @notice Thrown when the decoded recipient address is zero
     */
    error RollbackMessage_InvalidRecipient();
    /**
     * @notice Thrown when the bridge amount is zero
     */
    error RollbackMessage_InvalidAmount();
    /**
     * @notice Thrown when there is no recorded failed message execution for a given message ID
     */
    error RollbackMessage_NoFailedMessageExecution();
    /**
     * @notice Thrown when the rollback message data does not match a failed message
     */
    error RollbackMessage_InvalidFailedMessageData();
    /**
     * @notice Thrown when the original message is not of type BRIDGE
     */
    error RollbackMessage_InvalidMessageType();

    /**
     * @notice Initiates a rollback of a failed inbound bridge operation
     * @dev Validates the failed message and sends a rollback message to the source chain
     * @param bridgeType The identifier for the bridge protocol to use (must have registered adapter)
     * @param originalChainId The chain id of the failed message
     * @param originalMessageData The original bridge message data that failed execution
     * @param originalMessageId Unique identifier of the original cross-chain message
     * @param bridgeParams Protocol-specific parameters required by the bridge adapter
     * @return rollbackMessageId Unique identifier for tracking the rollback cross-chain message
     */
    function rollback(
        uint16 bridgeType,
        uint256 originalChainId,
        bytes calldata originalMessageData,
        bytes32 originalMessageId,
        bytes calldata bridgeParams
    )
        external
        payable
        nonReentrant
        returns (bytes32 rollbackMessageId)
    {
        bytes32 failedMessageExecution = failedMessageExecutions[originalMessageId];
        require(failedMessageExecution != bytes32(0), RollbackMessage_NoFailedMessageExecution());
        require(
            failedMessageExecution == _failedMessageHash(originalChainId, originalMessageData),
            RollbackMessage_InvalidFailedMessageData()
        );
        delete failedMessageExecutions[originalMessageId];

        Message memory originalMessage = abi.decode(originalMessageData, (Message));
        require(originalMessage.messageType == MessageType.BRIDGE, RollbackMessage_InvalidMessageType());
        BridgeMessage memory bridgeMessage = abi.decode(originalMessage.data, (BridgeMessage));

        bytes memory rollbackMessageData =
            encodeRollbackMessage(originalMessageId, bridgeMessage.omnichainSender, bridgeMessage.amount);

        rollbackMessageId = _dispatchMessage(bridgeType, originalChainId, rollbackMessageData, bridgeParams);

        emit RollbackedOut(bridgeMessage.omnichainSender, bridgeMessage.amount, originalMessageId, rollbackMessageId);
    }

    /**
     * @notice Settles an inbound rollback bridge message
     * @dev Decodes the rollback message and releases shares to the recipient on this chain
     * @param messageData The encoded rollback bridge message containing recipient and amount data
     * @param messageId Unique identifier for tracking the cross-chain message
     */
    function _settleInboundRollbackMessage(bytes memory messageData, bytes32 messageId) internal {
        RollbackMessage memory message = abi.decode(messageData, (RollbackMessage));
        address recipient = decodeOmnichainAddress(message.omnichainRecipient);
        uint256 amount = message.amount;

        require(recipient != address(0), RollbackMessage_InvalidRecipient());
        require(amount > 0, RollbackMessage_InvalidAmount());
        _releaseTokens(recipient, amount);
        emit RollbackedIn(recipient, amount, message.rollbackedMessageId, messageId);
    }

    /**
     * @notice Encodes a ROLLBACK type message for cross-chain transmission
     * @param rollbackedMessageId The original message ID that is being rolled back
     * @param remoteRecipient The recipient address on the destination chain (encoded as bytes32)
     * @param amount The amount of shares to rollback
     */
    function encodeRollbackMessage(
        bytes32 rollbackedMessageId,
        bytes32 remoteRecipient,
        uint256 amount
    )
        public
        pure
        returns (bytes memory)
    {
        return abi.encode(
            Message({
                messageType: MessageType.ROLLBACK,
                data: abi.encode(
                    RollbackMessage({
                        rollbackedMessageId: rollbackedMessageId, omnichainRecipient: remoteRecipient, amount: amount
                    })
                )
            })
        );
    }
}
