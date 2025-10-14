// SPDX-License-Identifier: BUSL-1.1
pragma solidity 0.8.29;

import { SafeERC20, IERC20 } from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";

import { Ownable2StepUpgradeable } from "@openzeppelin/contracts-upgradeable/access/Ownable2StepUpgradeable.sol";
import { ReentrancyGuardTransientUpgradeable } from
    "@openzeppelin/contracts-upgradeable/utils/ReentrancyGuardTransientUpgradeable.sol";

import { IBridgeAdapter } from "../interfaces/IBridgeAdapter.sol";
import { IBridgeCoordinator } from "../interfaces/IBridgeCoordinator.sol";

contract BridgeCoordinator is Ownable2StepUpgradeable, ReentrancyGuardTransientUpgradeable, IBridgeCoordinator {
    using SafeERC20 for IERC20;

    address public shareToken;

    mapping(uint16 bridgeType => IBridgeAdapter) public localBridgeAdapters;
    mapping(uint16 bridgeType => mapping(uint256 chainId => bytes32)) public remoteBridgeAdapters;

    struct Message {
        bytes32 omnichainSender;
        bytes32 omnichainRecipient;
        uint256 amount;
    }

    error ZeroShareToken();
    error ZeroOwner();
    error NoLocalBridgeAdapter();
    error NoRemoteBridgeAdapter();
    error InvalidRecipient();
    error InvalidRemoteRecipient();
    error InvalidAmount();
    error InsufficientFee();
    error OnlyLocalAdapter();
    error OnlyRemoteAdapter();
    error CoordinatorMismatch();
    error BridgeTypeMismatch();

    constructor() {
        _disableInitializers();
    }

    function initialize(address _shareToken, address _owner) external initializer {
        require(_shareToken != address(0), ZeroShareToken());
        require(_owner != address(0), ZeroOwner());
        shareToken = _shareToken;
        _transferOwnership(_owner);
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
        nonReentrant
        returns (bytes32 messageId)
    {
        IBridgeAdapter adapter = localBridgeAdapters[bridgeType];
        require(address(adapter) != address(0), NoLocalBridgeAdapter());
        bytes32 remoteAdapter = remoteBridgeAdapters[bridgeType][chainId];
        require(remoteAdapter != bytes32(0), NoRemoteBridgeAdapter());
        require(remoteRecipient != bytes32(0), InvalidRemoteRecipient());
        require(amount > 0, InvalidAmount());

        bytes memory messageData = abi.encode(Message(encodeOmnichainAddress(msg.sender), remoteRecipient, amount));
        require(msg.value >= adapter.estimateBridgeFee(chainId, messageData, bridgeParams), InsufficientFee());

        messageId = adapter.bridge{ value: msg.value }(chainId, remoteAdapter, messageData, bridgeParams);

        _restrictTokens(msg.sender, amount);

        emit BridgedOut(bridgeType, chainId, msg.sender, remoteRecipient, amount, messageId);
    }

    function settleInboundBridge(
        uint16 bridgeType,
        uint256 chainId,
        bytes32 remoteSender,
        bytes calldata messageData,
        bytes32 messageId
    )
        external
        nonReentrant
    {
        require(msg.sender == address(localBridgeAdapters[bridgeType]), OnlyLocalAdapter());
        require(remoteSender == remoteBridgeAdapters[bridgeType][chainId], OnlyRemoteAdapter());

        Message memory message = abi.decode(messageData, (Message));
        address recipient = decodeOmnichainAddress(message.omnichainRecipient);
        require(recipient != address(0), InvalidRecipient());
        require(message.amount > 0, InvalidAmount());

        _releaseTokens(recipient, message.amount);

        emit BridgedIn(bridgeType, chainId, message.omnichainSender, recipient, message.amount, messageId);
    }

    // Setters

    function setLocalBridgeAdapter(uint16 bridgeType, IBridgeAdapter adapter) external onlyOwner {
        if (address(adapter) != address(0)) {
            require(adapter.bridgeCoordinator() == address(this), CoordinatorMismatch());
            require(adapter.bridgeType() == bridgeType, BridgeTypeMismatch());
        }
        localBridgeAdapters[bridgeType] = adapter;
    }

    function setRemoteBridgeAdapter(uint16 bridgeType, uint256 chainId, bytes32 adapter) external onlyOwner {
        remoteBridgeAdapters[bridgeType][chainId] = adapter;
    }

    // Getters

    function supportsBridgeTypeFor(uint16 bridgeType, uint256 chainId) external view returns (bool) {
        bool localAdapter = address(localBridgeAdapters[bridgeType]) != address(0);
        bool remoteAdapter = remoteBridgeAdapters[bridgeType][chainId] != bytes32(0);
        return localAdapter && remoteAdapter;
    }

    // Utils

    function encodeOmnichainAddress(address addr) public pure returns (bytes32) {
        return bytes32(uint256(uint160(addr)));
    }

    function decodeOmnichainAddress(bytes32 oAddr) public pure returns (address) {
        return address(uint160(uint256(oAddr)));
    }

    // Internal functions

    // Override to implement burn logic
    function _restrictTokens(address owner, uint256 amount) internal virtual {
        IERC20(shareToken).safeTransferFrom(owner, address(this), amount);
    }

    // Override to implement mint logic
    function _releaseTokens(address receiver, uint256 amount) internal virtual {
        IERC20(shareToken).safeTransfer(receiver, amount);
    }
}
