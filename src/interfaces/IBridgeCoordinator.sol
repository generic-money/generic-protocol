// SPDX-License-Identifier: BUSL-1.1
pragma solidity >=0.8.0;

interface IBridgeCoordinator {
    event BridgedOut(
        uint16 bridgeType,
        uint256 indexed destChainId,
        address indexed sender,
        bytes32 indexed remoteRecipient,
        uint256 amount,
        bytes32 messageId
    );

    event BridgedIn(
        uint16 bridgeType,
        uint256 indexed srcChainId,
        bytes32 indexed remoteSender,
        address indexed recipient,
        uint256 amount,
        bytes32 messageId
    );

    struct Message {
        bytes32 omnichainSender;
        bytes32 omnichainRecipient;
        uint256 amount;
    }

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

    function settleInboundBridge(
        uint16 bridgeType,
        uint256 chainId,
        bytes32 remoteSender,
        bytes calldata message,
        bytes32 messageId
    )
        external;
}
