// SPDX-License-Identifier: BUSL-1.1
pragma solidity >=0.8.0;

interface IBridgeCoordinator {
    event BridgedOutbound(
        uint16 bridgeType,
        uint256 indexed destChainId,
        address indexed sender,
        bytes32 indexed remoteRecipient,
        uint256 amount,
        bytes32 messageId
    );

    event BridgedInbound(
        uint16 bridgeType,
        uint256 indexed srcChainId,
        bytes32 indexed remoteSender,
        address indexed recipient,
        uint256 amount,
        bytes32 messageId
    );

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
