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

    struct ChainConfig {
        bytes32 remoteCoordinator;
        mapping(uint16 bridgeType => bytes32) remoteAdapters;
    }

    mapping(uint256 chainId => ChainConfig) public chainConfigs;

    struct BridgeConfig {
        IBridgeAdapter localAdapter;
    }

    mapping(uint16 bridgeType => BridgeConfig) public bridgeConfigs;

    struct Message {
        bytes32 omnichainRecipient;
        uint256 amount;
    }

    constructor() {
        _disableInitializers();
    }

    function initialize(address _shareToken) external initializer {
        require(_shareToken != address(0), "Invalid token");
        shareToken = _shareToken;
    }

    function bridge(
        uint16 bridgeType,
        uint256 chainId,
        bytes32 omnichainRecipient,
        uint256 amount,
        bytes calldata bridgeParams
    )
        external
        payable
        nonReentrant
        returns (bytes32 messageId)
    {
        IBridgeAdapter adapter = bridgeConfigs[bridgeType].localAdapter;
        require(address(adapter) != address(0), "Invalid bridge type");
        require(chainConfigs[chainId].remoteCoordinator != bytes32(0), "Invalid chain");
        require(omnichainRecipient != bytes32(0), "Invalid recipient");
        require(amount > 0, "Amount must be >0");

        // Do we need this check?
        // require(msg.value >= adapter.estimateBridgeFee(chainId, amount, bridgeParams), "Insufficient fee");

        bytes32 remoteAdapter = chainConfigs[chainId].remoteAdapters[bridgeType];
        require(remoteAdapter != bytes32(0), "No bridge type adapter for chain");

        Message memory message = Message(omnichainRecipient, amount);
        messageId = adapter.bridge{ value: msg.value }(chainId, remoteAdapter, abi.encode(message), bridgeParams);

        _restrictTokens(msg.sender, amount);

        emit BridgedOutbound(bridgeType, chainId, msg.sender, omnichainRecipient, amount, messageId);
    }

    function settleInboundBridge(
        uint16 bridgeType,
        uint256 chainId,
        bytes32 omnichainSender,
        bytes calldata message,
        bytes32 messageId
    )
        external
        nonReentrant
    {
        require(msg.sender == address(bridgeConfigs[bridgeType].localAdapter), "Only adapter");
        require(omnichainSender == chainConfigs[chainId].remoteCoordinator, "Invalid sender");

        Message memory decoded = abi.decode(message, (Message));
        address recipient = decodeOmnichainAddress(decoded.omnichainRecipient);
        require(recipient != address(0), "Invalid recipient");
        require(decoded.amount > 0, "Invalid amount");

        _releaseTokens(recipient, decoded.amount);

        emit BridgedInbound(bridgeType, chainId, omnichainSender, recipient, decoded.amount, messageId);
    }

    // Setters

    function setLocalBridgeAdapter(IBridgeAdapter adapter) external onlyOwner {
        require(adapter.bridgeCoordinator() == address(this), "Invalid adapter");
        bridgeConfigs[adapter.bridgeType()].localAdapter = adapter;
    }

    function setRemoteAdapter(uint16 bridgeType, uint256 chainId, bytes32 adapter) external onlyOwner {
        chainConfigs[chainId].remoteAdapters[bridgeType] = adapter;
    }

    function setRemoteCoordinator(uint256 chainId, bytes32 coordinator) external onlyOwner {
        chainConfigs[chainId].remoteCoordinator = coordinator;
    }

    function supportsBridgeTypeFor(uint16 bridgeType, uint256 chainId) external view returns (bool) {
        bool localAdapter = address(bridgeConfigs[bridgeType].localAdapter) != address(0);
        bool remoteAdapter = chainConfigs[chainId].remoteAdapters[bridgeType] != bytes32(0);
        bool remoteCoordinator = chainConfigs[chainId].remoteCoordinator != bytes32(0);
        return localAdapter && remoteAdapter && remoteCoordinator;
    }

    // Utils

    function encodeOmnichainAddress(address addr) public pure returns (bytes32) {
        return bytes32(uint256(uint160(addr)));
    }

    function decodeOmnichainAddress(bytes32 oAddr) public pure returns (address) {
        return address(uint160(uint256(oAddr)));
    }

    // Internal functions

    // Override to implement escrow lock or burn logic
    function _restrictTokens(address owner, uint256 amount) internal virtual {
        IERC20(shareToken).safeTransferFrom(owner, address(this), amount);
    }

    // Override to implement escrow unlock or mint logic
    function _releaseTokens(address receiver, uint256 amount) internal virtual {
        IERC20(shareToken).safeTransfer(receiver, amount);
    }
}
