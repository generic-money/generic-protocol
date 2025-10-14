// SPDX-License-Identifier: BUSL-1.1
pragma solidity 0.8.29;

import { SafeERC20, IERC20 } from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";

import { Ownable2StepUpgradeable } from "@openzeppelin/contracts-upgradeable/access/Ownable2StepUpgradeable.sol";
import { ReentrancyGuardTransientUpgradeable } from
    "@openzeppelin/contracts-upgradeable/utils/ReentrancyGuardTransientUpgradeable.sol";

import { IBridgeAdapter } from "../interfaces/IBridgeAdapter.sol";
import { IBridgeCoordinator } from "../interfaces/IBridgeCoordinator.sol";

/**
 * @title BridgeCoordinator
 * @notice Coordinates cross-chain bridging of share tokens through multiple bridge protocols
 * @dev Base implementation that handles routing between bridge adapters and manages cross-chain operations.
 * Inheriting contracts should override _restrictTokens and _releaseTokens for custom token logic.
 */
contract BridgeCoordinator is Ownable2StepUpgradeable, ReentrancyGuardTransientUpgradeable, IBridgeCoordinator {
    using SafeERC20 for IERC20;

    /**
     * @notice The address of the share token that this coordinator manages
     */
    address public shareToken;
    /**
     * @notice Mapping from bridge type to local bridge adapter implementation
     */
    mapping(uint16 bridgeType => IBridgeAdapter) public localBridgeAdapters;
    /**
     * @notice Mapping from bridge type and chain ID to remote bridge adapter address
     */
    mapping(uint16 bridgeType => mapping(uint256 chainId => bytes32)) public remoteBridgeAdapters;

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
     * @notice Thrown when share token address is zero during initialization
     */
    error ZeroShareToken();
    /**
     * @notice Thrown when owner address is zero during initialization
     */
    error ZeroOwner();
    /**
     * @notice Thrown when no local bridge adapter is configured for the specified bridge type
     */
    error NoLocalBridgeAdapter();
    /**
     * @notice Thrown when no remote bridge adapter is configured for the bridge type and chain ID
     */
    error NoRemoteBridgeAdapter();
    /**
     * @notice Thrown when the decoded recipient address is zero
     */
    error InvalidRecipient();
    /**
     * @notice Thrown when the remote recipient parameter is zero
     */
    error InvalidRemoteRecipient();
    /**
     * @notice Thrown when the bridge amount is zero
     */
    error InvalidAmount();
    /**
     * @notice Thrown when the provided fee is insufficient for the bridge operation
     */
    error InsufficientFee();
    /**
     * @notice Thrown when caller is not the expected local bridge adapter
     */
    error OnlyLocalAdapter();
    /**
     * @notice Thrown when remote sender is not the expected remote bridge adapter
     */
    error OnlyRemoteAdapter();
    /**
     * @notice Thrown when bridge adapter's coordinator doesn't match this contract
     */
    error CoordinatorMismatch();
    /**
     * @notice Thrown when bridge adapter's type doesn't match the expected type
     */
    error BridgeTypeMismatch();

    /**
     * @notice Constructor that disables initializers for the implementation contract
     * @dev Prevents the implementation contract from being initialized directly
     */
    constructor() {
        _disableInitializers();
    }

    /**
     * @notice Initializes the BridgeCoordinator with share token and owner
     * @dev Can only be called once due to initializer modifier
     * @param _shareToken The address of the share token to be managed by this coordinator
     * @param _owner The address that will own this coordinator contract
     */
    function initialize(address _shareToken, address _owner) external initializer {
        require(_shareToken != address(0), ZeroShareToken());
        require(_owner != address(0), ZeroOwner());
        shareToken = _shareToken;
        _transferOwnership(_owner);
    }

    /**
     * @notice Bridges shares to another chain using the specified bridge protocol
     * @dev Restricts shares on this chain and sends a message to release equivalent shares on destination chain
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

    /**
     * @notice Settles an inbound bridge operation by releasing shares to the recipient
     * @dev Called by bridge adapters when receiving cross-chain messages to complete bridge-in operations
     * @param bridgeType The identifier for the bridge protocol that received the message
     * @param chainId The source chain ID where the bridge operation originated
     * @param remoteSender The original sender address on the source chain (encoded as bytes32)
     * @param messageData The encoded bridge message containing recipient and amount data
     * @param messageId Unique identifier for tracking the cross-chain message
     */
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

    /**
     * @notice Sets or updates the local bridge adapter for a specific bridge type
     * @dev Only callable by owner. Validates adapter configuration if non-zero address provided
     * @param bridgeType The identifier for the bridge protocol
     * @param adapter The bridge adapter contract address (can be zero to remove)
     */
    function setLocalBridgeAdapter(uint16 bridgeType, IBridgeAdapter adapter) external onlyOwner {
        if (address(adapter) != address(0)) {
            require(adapter.bridgeCoordinator() == address(this), CoordinatorMismatch());
            require(adapter.bridgeType() == bridgeType, BridgeTypeMismatch());
        }
        localBridgeAdapters[bridgeType] = adapter;
    }

    /**
     * @notice Sets the remote bridge adapter address for a specific bridge type and chain
     * @dev Only callable by owner. Used to configure cross-chain routing
     * @param bridgeType The identifier for the bridge protocol
     * @param chainId The destination chain ID
     * @param adapter The remote adapter address encoded as bytes32
     */
    function setRemoteBridgeAdapter(uint16 bridgeType, uint256 chainId, bytes32 adapter) external onlyOwner {
        remoteBridgeAdapters[bridgeType][chainId] = adapter;
    }

    /**
     * @notice Checks if a specific bridge type is supported for a destination chain
     * @dev Returns true only if both local and remote adapters are configured
     * @param bridgeType The identifier for the bridge protocol
     * @param chainId The destination chain ID to check support for
     * @return True if the bridge type is supported for the specified chain, false otherwise
     */
    function supportsBridgeTypeFor(uint16 bridgeType, uint256 chainId) external view returns (bool) {
        bool localAdapter = address(localBridgeAdapters[bridgeType]) != address(0);
        bool remoteAdapter = remoteBridgeAdapters[bridgeType][chainId] != bytes32(0);
        return localAdapter && remoteAdapter;
    }

    /**
     * @notice Encodes an EVM address to bytes32 for cross-chain compatibility
     * @param addr The EVM address to encode
     * @return The address encoded as bytes32
     */
    function encodeOmnichainAddress(address addr) public pure returns (bytes32) {
        return bytes32(uint256(uint160(addr)));
    }

    /**
     * @notice Decodes a bytes32 value back to an EVM address
     * @param oAddr The bytes32 encoded address
     * @return The decoded EVM address
     */
    function decodeOmnichainAddress(bytes32 oAddr) public pure returns (address) {
        return address(uint160(uint256(oAddr)));
    }

    /**
     * @notice Restricts tokens when bridging out (default implementation transfers to coordinator)
     * @dev Virtual function that inheriting contracts can override to implement burn logic
     * @param owner The address that owns the tokens to be restricted
     * @param amount The amount of tokens to restrict
     */
    function _restrictTokens(address owner, uint256 amount) internal virtual {
        IERC20(shareToken).safeTransferFrom(owner, address(this), amount);
    }

    /**
     * @notice Releases tokens when bridging in (default implementation transfers from coordinator)
     * @dev Virtual function that inheriting contracts can override to implement mint logic
     * @param receiver The address that should receive the released tokens
     * @param amount The amount of tokens to release
     */
    function _releaseTokens(address receiver, uint256 amount) internal virtual {
        IERC20(shareToken).safeTransfer(receiver, amount);
    }
}
