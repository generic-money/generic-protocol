// SPDX-License-Identifier: BUSL-1.1
pragma solidity 0.8.29;

import { SafeERC20, IERC20 } from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import { Bytes32AddressLib } from "../utils/Bytes32AddressLib.sol";

import { AccessControlUpgradeable } from "@openzeppelin/contracts-upgradeable/access/AccessControlUpgradeable.sol";
import {
    ReentrancyGuardTransientUpgradeable
} from "@openzeppelin/contracts-upgradeable/utils/ReentrancyGuardTransientUpgradeable.sol";

import { IBridgeAdapter } from "../interfaces/IBridgeAdapter.sol";
import { IBridgeCoordinator } from "../interfaces/IBridgeCoordinator.sol";

/**
 * @title BridgeCoordinator
 * @notice Coordinates cross-chain bridging of share tokens through multiple bridge protocols
 * @dev Base implementation that handles routing between bridge adapters and manages cross-chain operations.
 * Inheriting contracts should override _restrictTokens and _releaseTokens for custom token logic.
 */
contract BridgeCoordinator is AccessControlUpgradeable, ReentrancyGuardTransientUpgradeable, IBridgeCoordinator {
    using SafeERC20 for IERC20;

    /**
     * @notice The role that manages bridge configuration
     */
    bytes32 public constant MANAGER_ROLE = keccak256("MANAGER_ROLE");
    /**
     * @notice The role that manages emergency actions
     */
    bytes32 public constant EMERGENCY_ROLE = keccak256("EMERGENCY_ROLE");

    /**
     * @notice The address of the share token that this coordinator manages
     */
    address public shareToken;

    /**
     * @notice Configuration for the local bridge adapter
     * @dev Includes the adapter instance and a mapping of inbound-only adapters
     * @param adapter The local bridge adapter contract
     * @param isInboundOnly Mapping of adapter addresses that are allowed only for inbound messages
     */
    struct LocalConfig {
        IBridgeAdapter adapter;
        mapping(address => bool) isInboundOnly;
    }

    /**
     * @notice Configuration for a remote bridge adapter on another chain
     * @dev Includes the adapter identifier and a mapping of inbound-only adapters
     * @param adapter The remote bridge adapter address encoded as bytes32
     * @param isInboundOnly Mapping of remote adapter identifiers that are allowed only for inbound messages
     */
    struct RemoteConfig {
        bytes32 adapter;
        mapping(bytes32 => bool) isInboundOnly;
    }

    /**
     * @notice Encapsulates both local and remote configurations for a specific bridge type
     * @dev Maps chain IDs to their respective remote configurations
     * @param local The local bridge adapter configuration
     * @param remote Mapping of chain IDs to their remote bridge adapter configurations
     */
    struct BridgeTypeConfig {
        LocalConfig local;
        mapping(uint256 chainId => RemoteConfig) remote;
    }

    /**
     * @notice Mapping of bridge types to their respective configurations
     */
    mapping(uint16 bridgeType => BridgeTypeConfig) internal bridgeTypes;

    /**
     * @notice Mapping of message IDs to their failed execution message hashes
     * @dev Used to track messages that failed during inbound settlement for potential rollback
     */
    mapping(bytes32 messageId => bytes32 messageHash) public failedMessageExecutions;

    /**
     * @notice Enum representing the type of cross-chain message
     */
    enum MessageType {
        BRIDGE,
        ROLLBACK
    }

    /**
     * @notice Structure representing a cross-chain bridge message
     * @param messageType The type of the message (BRIDGE or ROLLBACK)
     * @param data The payload of the message
     */
    struct Message {
        MessageType messageType;
        bytes data;
    }

    /**
     * @notice Structure representing the data for a bridge operation
     * @param omnichainSender The sender address on the source chain (as bytes32)
     * @param omnichainRecipient The recipient address on the destination chain (as bytes32)
     * @param amount The amount of tokens to bridge
     */
    struct BridgeMessage {
        bytes32 omnichainSender;
        bytes32 omnichainRecipient;
        uint256 amount;
    }

    /**
     * @notice Structure representing the data for a rollback operation
     * @param rollbackedMessageId The original message ID that is being rollbacked
     * @param omnichainRecipient The recipient address on the destination chain (as bytes32)
     * @param amount The amount of tokens to rollback
     */
    struct RollbackMessage {
        bytes32 rollbackedMessageId;
        bytes32 omnichainRecipient;
        uint256 amount;
    }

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
     * @notice Emitted when a rollback bridge operation is initiated
     * @param bridgeType The type of bridge protocol used for the operation
     * @param destChainId The destination chain ID
     * @param remoteRecipient The recipient address on the destination chain (as bytes32)
     * @param amount The amount of shares to rollback
     * @param rollbackedMessageId The original message ID that is being rollbacked
     * @param messageId The unique identifier for tracking the rollback message
     */
    event RollbackedOut(
        uint16 bridgeType,
        uint256 destChainId,
        bytes32 remoteRecipient,
        uint256 amount,
        bytes32 indexed rollbackedMessageId,
        bytes32 indexed messageId
    );
    /**
     * @notice Emitted when a rollback bridge operation is settled inbound
     * @param bridgeType The type of bridge protocol used for the operation
     * @param srcChainId The source chain ID
     * @param recipient The recipient address on this chain that received the rolled back shares
     * @param amount The amount of shares rolled back in
     * @param rollbackedMessageId The original message ID that is being rollbacked
     * @param messageId The unique identifier for tracking the rollback message
     */
    event RollbackedIn(
        uint16 bridgeType,
        uint256 srcChainId,
        address recipient,
        uint256 amount,
        bytes32 indexed rollbackedMessageId,
        bytes32 indexed messageId
    );
    /**
     * @notice Emitted when execution of an inbound message fails
     * @param messageId Unique identifier for tracking the failed message
     */
    event MessageExecutionFailed(bytes32 indexed messageId);

    /**
     * @notice Thrown when share token address is zero during initialization
     */
    error ZeroShareToken();
    /**
     * @notice Thrown when admin address is zero during initialization
     */
    error ZeroAdmin();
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
     * @notice Thrown when attempting to swap inbound adapter that is not in the inbound-only list
     */
    error AdapterNotInInboundList();
    /**
     * @notice Thrown when there is no recorded failed message execution for a given message ID
     */
    error NoFailedMessageExecution();
    /**
     * @notice Thrown when the rollback message data does not match a failed message
     */
    error InvalidMessageData();
    /**
     * @notice Thrown when tryReleaseTokens is called by an external address
     */
    error CallerNotSelf();

    /**
     * @notice Constructor that disables initializers for the implementation contract
     * @dev Prevents the implementation contract from being initialized directly
     */
    constructor() {
        _disableInitializers();
    }

    /**
     * @notice Initializes the BridgeCoordinator with share token and admin
     * @dev Can only be called once due to initializer modifier
     * @param _shareToken The address of the share token to be managed by this coordinator
     * @param _admin The address to be granted DEFAULT_ADMIN_ROLE for managing the coordinator
     */
    function initialize(address _shareToken, address _admin) external initializer {
        require(_shareToken != address(0), ZeroShareToken());
        require(_admin != address(0), ZeroAdmin());
        shareToken = _shareToken;
        _grantRole(DEFAULT_ADMIN_ROLE, _admin);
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
        IBridgeAdapter adapter = bridgeTypes[bridgeType].local.adapter;
        bytes32 remoteAdapter = bridgeTypes[bridgeType].remote[chainId].adapter;
        require(address(adapter) != address(0), NoLocalBridgeAdapter());
        require(remoteAdapter != bytes32(0), NoRemoteBridgeAdapter());

        require(remoteRecipient != bytes32(0), InvalidRemoteRecipient());
        require(amount > 0, InvalidAmount());

        bytes memory bridgeMessageData =
            encodeBridgeMessage(encodeOmnichainAddress(msg.sender), remoteRecipient, amount);

        messageId = adapter.bridge{ value: msg.value }(chainId, remoteAdapter, bridgeMessageData, bridgeParams);

        _restrictTokens(msg.sender, amount);

        emit BridgedOut(bridgeType, chainId, msg.sender, remoteRecipient, amount, messageId);
    }

    /**
     * @notice Initiates a rollback of a failed inbound bridge operation
     * @dev Validates the failed message and sends a rollback message to the source chain
     * @param bridgeType The identifier for the bridge protocol to use (must have registered adapter)
     * @param chainId The destination chain ID
     * @param originalRemoteSender The original sender address on the source chain (encoded as bytes32)
     * @param originalOmnichainRecipient The original recipient address on this chain (encoded as bytes32)
     * @param originalAmount The amount of shares to rollback
     * @param originalMessageId Unique identifier of the original cross-chain message
     * @param bridgeParams Protocol-specific parameters required by the bridge adapter
     * @return rollbackMessageId Unique identifier for tracking the rollback cross-chain message
     */
    function rollback(
        uint16 bridgeType,
        uint256 chainId,
        bytes32 originalRemoteSender,
        bytes32 originalOmnichainRecipient,
        uint256 originalAmount,
        bytes32 originalMessageId,
        bytes calldata bridgeParams
    )
        external
        payable
        nonReentrant
        returns (bytes32 rollbackMessageId)
    {
        IBridgeAdapter adapter = bridgeTypes[bridgeType].local.adapter;
        bytes32 remoteAdapter = bridgeTypes[bridgeType].remote[chainId].adapter;
        require(address(adapter) != address(0), NoLocalBridgeAdapter());
        require(remoteAdapter != bytes32(0), NoRemoteBridgeAdapter());

        {
            bytes memory bridgeMessageData =
                encodeBridgeMessage(originalRemoteSender, originalOmnichainRecipient, originalAmount);
            bytes32 failedMessageExecution = failedMessageExecutions[originalMessageId];
            require(failedMessageExecution != bytes32(0), NoFailedMessageExecution());
            require(failedMessageExecution == _failedMessageHash(chainId, bridgeMessageData), InvalidMessageData());
            delete failedMessageExecutions[originalMessageId];
        }

        bytes memory rollbackMessageData =
            encodeRollbackMessage(originalMessageId, originalRemoteSender, originalAmount);

        rollbackMessageId =
            adapter.bridge{ value: msg.value }(chainId, remoteAdapter, rollbackMessageData, bridgeParams);

        emit RollbackedOut(
            bridgeType, chainId, originalRemoteSender, originalAmount, originalMessageId, rollbackMessageId
        );
    }

    /**
     * @notice Settles an inbound bridge operation by releasing shares to the recipient
     * @dev Called by bridge adapters (either current or inbound-only) when receiving cross-chain messages.
     * Validates that both the calling adapter and remote sender are authorized for the bridge type and chain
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
        LocalConfig storage localConfig = bridgeTypes[bridgeType].local;
        require(msg.sender == address(localConfig.adapter) || localConfig.isInboundOnly[msg.sender], OnlyLocalAdapter());
        RemoteConfig storage remoteConfig = bridgeTypes[bridgeType].remote[chainId];
        require(remoteSender == remoteConfig.adapter || remoteConfig.isInboundOnly[remoteSender], OnlyRemoteAdapter());

        address recipient;
        uint256 amount;

        Message memory message = abi.decode(messageData, (Message));
        if (message.messageType == MessageType.ROLLBACK) {
            RollbackMessage memory rollbackMessage = abi.decode(message.data, (RollbackMessage));
            recipient = decodeOmnichainAddress(rollbackMessage.omnichainRecipient);
            amount = rollbackMessage.amount;
            emit RollbackedIn(bridgeType, chainId, recipient, amount, rollbackMessage.rollbackedMessageId, messageId);
        } else {
            BridgeMessage memory bridgeMessage = abi.decode(message.data, (BridgeMessage));
            recipient = decodeOmnichainAddress(bridgeMessage.omnichainRecipient);
            amount = bridgeMessage.amount;
            emit BridgedIn(bridgeType, chainId, bridgeMessage.omnichainSender, recipient, amount, messageId);
        }

        try this.tryReleaseTokens(recipient, amount) { }
        catch {
            failedMessageExecutions[messageId] = _failedMessageHash(chainId, messageData);
            emit MessageExecutionFailed(messageId);
        }
    }

    /**
     * @notice External function to attempt releasing tokens
     * @dev Called via try/catch in settleInboundBridge to handle failures gracefully
     * @param recipient The address from which shares are being restricted
     * @param amount The amount of shares to restrict
     */
    function tryReleaseTokens(address recipient, uint256 amount) external {
        require(msg.sender == address(this), CallerNotSelf());
        require(recipient != address(0), InvalidRecipient());
        require(amount > 0, InvalidAmount());
        _releaseTokens(recipient, amount);
    }

    /**
     * @notice Sets a local bridge adapter into inbound-only list for a specific bridge type
     * @dev Only callable by MANAGER_ROLE. Validates adapter configuration if non-zero address provided.
     * When replacing an existing adapter, the old adapter is marked as inbound-only to prevent disruption of pending
     * operations
     * @param bridgeType The identifier for the bridge protocol
     * @param adapter The local bridge adapter address to mark as inbound-only
     * @param isInboundOnly Whether to mark the adapter as inbound-only (true) or remove it from inbound-only list
     * (false)
     */
    function setIsInboundOnlyLocalBridgeAdapter(
        uint16 bridgeType,
        IBridgeAdapter adapter,
        bool isInboundOnly
    )
        external
        onlyRole(MANAGER_ROLE)
    {
        if (isInboundOnly) {
            require(adapter.bridgeCoordinator() == address(this), CoordinatorMismatch());
            require(adapter.bridgeType() == bridgeType, BridgeTypeMismatch());
        }
        bridgeTypes[bridgeType].local.isInboundOnly[address(adapter)] = isInboundOnly;
    }

    /**
     * @notice Sets a remote bridge adapter into inbound-only list for a specific bridge type and chain
     * @dev Only callable by MANAGER_ROLE.
     * @param bridgeType The identifier for the bridge protocol
     * @param chainId The destination chain ID
     * @param adapter The remote bridge adapter address (encoded as bytes32) to mark as inbound-only
     * @param isInboundOnly Whether to mark the adapter as inbound-only (true) or remove it from inbound-only list
     * (false)
     */
    function setIsInboundOnlyRemoteBridgeAdapter(
        uint16 bridgeType,
        uint256 chainId,
        bytes32 adapter,
        bool isInboundOnly
    )
        external
        onlyRole(MANAGER_ROLE)
    {
        bridgeTypes[bridgeType].remote[chainId].isInboundOnly[adapter] = isInboundOnly;
    }

    /**
     * @notice Swaps an existing inbound-only adapter for the outbound local bridge adapter for a specific bridge type
     * @dev Only callable by MANAGER_ROLE. Previous adapter is marked as inbound-only.
     * @param bridgeType The identifier for the bridge protocol
     * @param adapter The new local bridge adapter contract
     */
    function swapOutboundLocalBridgeAdapter(
        uint16 bridgeType,
        IBridgeAdapter adapter
    )
        external
        onlyRole(MANAGER_ROLE)
    {
        LocalConfig storage config = bridgeTypes[bridgeType].local;
        if (address(adapter) != address(0)) {
            require(config.isInboundOnly[address(adapter)], AdapterNotInInboundList());
            config.isInboundOnly[address(adapter)] = false;
        }
        address oldAdapter = address(config.adapter);
        if (oldAdapter != address(0)) {
            config.isInboundOnly[oldAdapter] = true;
        }
        config.adapter = adapter;
    }

    /**
     * @notice Swaps an existing inbound-only adapter for the outbound remote bridge adapter for a specific bridge type
     * and chain
     * @dev Only callable by MANAGER_ROLE. Previous adapter is marked as inbound-only.
     * @param bridgeType The identifier for the bridge protocol
     * @param chainId The destination chain ID
     * @param adapter The new remote bridge adapter address (encoded as bytes32)
     */
    function swapOutboundRemoteBridgeAdapter(
        uint16 bridgeType,
        uint256 chainId,
        bytes32 adapter
    )
        external
        onlyRole(MANAGER_ROLE)
    {
        RemoteConfig storage config = bridgeTypes[bridgeType].remote[chainId];
        if (adapter != bytes32(0)) {
            require(config.isInboundOnly[adapter], AdapterNotInInboundList());
            config.isInboundOnly[adapter] = false;
        }
        bytes32 oldAdapter = config.adapter;
        if (oldAdapter != bytes32(0)) {
            config.isInboundOnly[oldAdapter] = true;
        }
        config.adapter = adapter;
    }

    /**
     * @notice Emergency function to forcefully remove a local bridge adapter configuration
     * @dev Only callable by EMERGENCY_ROLE. Use with extreme caution as this will prevent any operations using this
     * adapter
     * @param bridgeType The identifier for the bridge protocol
     */
    function forceRemoveLocalBridgeAdapter(uint16 bridgeType) external onlyRole(EMERGENCY_ROLE) {
        delete bridgeTypes[bridgeType].local.adapter;
    }

    /**
     * @notice Emergency function to forcefully remove a remote bridge adapter configuration
     * @dev Only callable by EMERGENCY_ROLE. Use with extreme caution as this will prevent any operations using this
     * adapter
     * @param bridgeType The identifier for the bridge protocol
     * @param chainId The remote chain ID
     */
    function forceRemoveRemoteBridgeAdapter(
        uint16 bridgeType,
        uint256 chainId
    )
        external
        onlyRole(EMERGENCY_ROLE)
    {
        delete bridgeTypes[bridgeType].remote[chainId].adapter;
    }

    /**
     * @notice Emergency function to forcefully remove a local bridge adapter from the inbound-only list
     * @dev Only callable by EMERGENCY_ROLE. Use with extreme caution as this will prevent any pending inbound
     * operations from this adapter
     * @param bridgeType The identifier for the bridge protocol
     * @param adapter The local bridge adapter address to remove from inbound-only list
     */
    function forceRemoveInboundOnlyLocalBridgeAdapter(
        uint16 bridgeType,
        address adapter
    )
        external
        onlyRole(EMERGENCY_ROLE)
    {
        delete bridgeTypes[bridgeType].local.isInboundOnly[adapter];
    }

    /**
     * @notice Emergency function to forcefully remove a remote bridge adapter from the inbound-only list
     * @dev Only callable by EMERGENCY_ROLE. Use with extreme caution as this will prevent any pending inbound
     * operations from this adapter
     * @param bridgeType The identifier for the bridge protocol
     * @param chainId The remote chain ID
     * @param adapter The remote bridge adapter address (encoded as bytes32) to remove from inbound-only list
     */
    function forceRemoveInboundOnlyRemoteBridgeAdapter(
        uint16 bridgeType,
        uint256 chainId,
        bytes32 adapter
    )
        external
        onlyRole(EMERGENCY_ROLE)
    {
        delete bridgeTypes[bridgeType].remote[chainId].isInboundOnly[adapter];
    }

    /**
     * @notice Checks if a specific bridge type is supported for a destination chain
     * @dev Returns true only if both local and remote adapters are configured
     * @param bridgeType The identifier for the bridge protocol
     * @param chainId The destination chain ID to check support for
     * @return True if the bridge type is supported for the specified chain, false otherwise
     */
    function supportsBridgeTypeFor(uint16 bridgeType, uint256 chainId) external view returns (bool) {
        bool localAdapter = address(bridgeTypes[bridgeType].local.adapter) != address(0);
        bool remoteAdapter = bridgeTypes[bridgeType].remote[chainId].adapter != bytes32(0);
        return localAdapter && remoteAdapter;
    }

    /**
     * @notice Returns the local bridge adapter for a specific bridge type
     * @param bridgeType The identifier for the bridge protocol
     * @return The local bridge adapter contract
     */
    function localBridgeAdapter(uint16 bridgeType) external view returns (IBridgeAdapter) {
        return bridgeTypes[bridgeType].local.adapter;
    }

    /**
     * @notice Checks if a local bridge adapter is marked as inbound-only for a specific bridge type
     * @param bridgeType The identifier for the bridge protocol
     * @param adapter The local bridge adapter address to check
     * @return True if the adapter is inbound-only, false otherwise
     */
    function isInboundOnlyLocalBridgeAdapter(uint16 bridgeType, address adapter) external view returns (bool) {
        return bridgeTypes[bridgeType].local.isInboundOnly[adapter];
    }

    /**
     * @notice Returns the remote bridge adapter address for a specific bridge type and chain
     * @param bridgeType The identifier for the bridge protocol
     * @param chainId The remote chain ID
     * @return The remote bridge adapter address encoded as bytes32
     */
    function remoteBridgeAdapter(uint16 bridgeType, uint256 chainId) external view returns (bytes32) {
        return bridgeTypes[bridgeType].remote[chainId].adapter;
    }

    /**
     * @notice Checks if a remote bridge adapter is marked as inbound-only for a specific bridge type and chain
     * @param bridgeType The identifier for the bridge protocol
     * @param chainId The remote chain ID
     * @param adapter The remote bridge adapter address (encoded as bytes32) to check
     * @return True if the adapter is inbound-only, false otherwise
     */
    function isInboundOnlyRemoteBridgeAdapter(
        uint16 bridgeType,
        uint256 chainId,
        bytes32 adapter
    )
        external
        view
        returns (bool)
    {
        return bridgeTypes[bridgeType].remote[chainId].isInboundOnly[adapter];
    }

    /**
     * @notice Encodes an EVM address to bytes32 for cross-chain compatibility
     * @param addr The EVM address to encode
     * @return The address encoded as bytes32
     */
    function encodeOmnichainAddress(address addr) public pure returns (bytes32) {
        return Bytes32AddressLib.toBytes32WithLowAddress(addr);
    }

    /**
     * @notice Decodes a bytes32 value back to an EVM address
     * @param oAddr The bytes32 encoded address
     * @return The decoded EVM address
     */
    function decodeOmnichainAddress(bytes32 oAddr) public pure returns (address) {
        return Bytes32AddressLib.toAddressFromLowBytes(oAddr);
    }

    /**
     * @notice Encodes a BRIDGE type message for cross-chain transmission
     * @param remoteSender The address initiating the bridge operation (encoded as bytes32)
     * @param remoteRecipient The recipient address on the destination chain (encoded as bytes32)
     * @param amount The amount of shares to bridge
     */
    function encodeBridgeMessage(
        bytes32 remoteSender,
        bytes32 remoteRecipient,
        uint256 amount
    )
        public
        pure
        returns (bytes memory)
    {
        return abi.encode(
            Message({
                messageType: MessageType.BRIDGE,
                data: abi.encode(
                    BridgeMessage({
                        omnichainSender: remoteSender, omnichainRecipient: remoteRecipient, amount: amount
                    })
                )
            })
        );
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

    function _failedMessageHash(uint256 chainId, bytes memory messageData) internal pure returns (bytes32) {
        // forge-lint: disable-next-line(asm-keccak256)
        return keccak256(abi.encode(chainId, messageData));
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
