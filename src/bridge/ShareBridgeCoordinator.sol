// SPDX-License-Identifier: BUSL-1.1
pragma solidity 0.8.29;

import { IERC20 } from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import { SafeERC20 } from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import { AccessControl } from "@openzeppelin/contracts/access/AccessControl.sol";
import { ReentrancyGuardTransient } from "@openzeppelin/contracts/utils/ReentrancyGuardTransient.sol";
import { IBridgeAdapter } from "../interfaces/IBridgeAdapter.sol";

/**
 * @title ShareBridgeCoordinator
 * @notice Central escrow and routing layer for ERC-7575 share tokens bridged across chains
 * @dev Locks the canonical share token when bridging out and unlocks it when bridging back
 */
contract ShareBridgeCoordinator is AccessControl, ReentrancyGuardTransient {
    using SafeERC20 for IERC20;

    // Custom errors
    /**
     * @notice Thrown when a required input parameter is zero
     */
    error ZeroNotValidInput();

    /**
     * @notice Thrown when attempting to bridge to an unsupported chain
     * @param chainId The chain ID that is not supported
     */
    error ChainNotSupported(uint256 chainId);

    /**
     * @notice Thrown when an invalid adapter address is provided
     */
    error InvalidAdapter();

    /**
     * @notice Thrown when insufficient fee is provided for bridging
     */
    error InsufficientFee();

    /**
     * @notice The lane doesn't exist or its paused
     */
    error LaneNotAvailable(bytes32 laneId);

    /**
     * @notice Queue entry is not pending when a force release is attempted.
     * @param laneId Hash identifier derived from the source chain and adapter.
     * @param index FIFO position that was targeted.
     */
    error QueueEntryNotPending(bytes32 laneId, uint64 index);

    // Events

    /**
     * @notice Emitted when a bridge transaction is initiated to another chain
     * @param destChainId The destination chain ID
     * @param recipient Address receiving tokens on destination chain
     * @param amount Amount of share tokens being bridged
     * @param adapter Address of the adapter used for bridging
     * @param messageId Unique identifier for tracking the bridge transaction
     */
    event BridgeInitiated(
        uint256 indexed destChainId, address indexed recipient, uint256 amount, address adapter, bytes32 messageId
    );

    /**
     * @notice Emitted when tokens are unlocked from an incoming bridge
     * @param srcChainId The source chain ID where bridge was initiated
     * @param recipient Address receiving the unlocked tokens
     * @param amount Amount of share tokens unlocked
     * @param messageId Unique identifier of the bridge message
     */
    event BridgeReceived(uint256 indexed srcChainId, address indexed recipient, uint256 amount, bytes32 messageId);

    /**
     * @notice Emitted when chain support status is updated
     * @param chainId The chain ID being updated
     * @param supported Whether the chain is now supported for bridging
     */
    event ChainSupportUpdated(uint256 indexed chainId, bool supported);

    /**
     * @notice Emitted when a preferred adapter is set for a specific chain
     * @param chainId The chain ID for which the adapter is being set
     * @param adapter Address of the preferred adapter (or zero address to use default)
     */
    event PreferredAdapterSet(uint256 indexed chainId, address indexed adapter);

    /**
     * @notice Emitted whenever inbound lane parameters are (re)configured.
     * @param laneId Hash identifier derived from `srcChainId` and `adapter`.
     * @param srcChainId Source chain the lane represents.
     * @param adapter Adapter contract that serves the lane.
     * @param capacity Maximum burst that can be released immediately.
     * @param refillRate Units per second replenished into `available`.
     * @param mode Operational mode applied to the lane.
     */
    event LaneConfigured(
        bytes32 indexed laneId,
        uint256 indexed srcChainId,
        address indexed adapter,
        uint128 capacity,
        uint128 refillRate,
        LaneMode mode
    );

    /**
     * @notice Emitted when a bridge message is queued because a lane lacks immediate capacity.
     * @param laneId Hash identifier derived from the source chain and adapter.
     * @param messageId Adapter-supplied identifier for the queued bridge message.
     * @param recipient Address that will receive tokens once the message is released.
     * @param amount Amount of share tokens locked for the queued message.
     * @param queueIndex FIFO position the message occupies within the lane queue.
     */
    event QueueEnqueued(
        bytes32 indexed laneId,
        bytes32 indexed messageId,
        address indexed recipient,
        uint128 amount,
        uint64 queueIndex
    );

    /**
     * @notice Emitted when a previously queued bridge message is released.
     * @param laneId Hash identifier derived from the source chain and adapter.
     * @param messageId Adapter-supplied identifier for the bridge message.
     * @param recipient Address receiving the unlocked share tokens.
     * @param amount Amount of share tokens released from escrow.
     * @param caller Address that triggered the queue drain.
     */
    event QueueReleased(
        bytes32 indexed laneId,
        bytes32 indexed messageId,
        address indexed recipient,
        uint128 amount,
        address caller
    );

    /// @notice Role identifier for managing bridge configuration
    bytes32 public constant BRIDGE_CONFIG_ROLE = keccak256("BRIDGE_CONFIG_ROLE");

    /// @notice Role identifier allowed to configure inbound lane limiters.
    bytes32 public constant QUEUE_MANAGER_ROLE = keccak256("QUEUE_MANAGER_ROLE");

    /// @notice Role identifier allowed to bypass the rate limiter and force release queued entries.
    bytes32 public constant QUEUE_BYPASS_ROLE = keccak256("QUEUE_BYPASS_ROLE");

    /// @notice Canonical share token held in escrow and locked during outbound bridge requests
    IERC20 public immutable shareToken;
    /// @notice Default bridge adapter (LayerZero in production deploys) used whenever no chain preferred adapter exists
    IBridgeAdapter public immutable defaultAdapter;

    /// @notice Configuration stored per destination chain to govern bridging behaviour
    struct ChainConfig {
        bool supported;
        IBridgeAdapter preferredAdapter;
    }

    /// @notice Lane operating modes controlling how inbound settlements are handled.
    enum LaneMode {
        Active, // auto-release while capacity available; otherwise enqueue
        QueueOnly, // enqueue every settlement regardless of remaining capacity
        Paused // reject inbound settlements entirely
    }

    /**
     * @notice Lifecycle marker for queued bridge messages.
     * @dev Pending entries are still held in escrow, Released have been unlocked, Cancelled require off-chain
     * remediation.
     */
    enum QueueStatus {
        Pending,
        Released,
        Cancelled
    }

    /// @notice Token-bucket limiter guarding a specific `(srcChainId, adapter)` lane
    struct LaneLimiter {
        uint128 capacity; // max burst that can be released immediately
        uint128 refillRate; // units per second added back to available
        uint128 available;
        uint64 lastRefill;
        LaneMode mode;
    }

    /// @notice Metadata persisted for messages deferred by the rate limiter.
    struct QueuedMessage {
        bytes32 messageId;
        address recipient;
        address adapter;
        uint128 amount;
        uint64 enqueueTimestamp;
        QueueStatus status;
    }

    /**
     * @notice Pointers for the per-lane FIFO queue.
     * @dev `head` tracks the next message to process, `tail` the next free slot.
     */
    struct LaneQueuePointers {
        uint64 head;
        uint64 tail;
    }

    /// @notice Registry of per (chainId, adapter) configuration of the rate limiter lane
    mapping(bytes32 laneId => LaneLimiter) public laneLimiters;

    /// @notice Per-lane queue pointers keyed by the `(srcChainId, adapter)` lane hash.
    mapping(bytes32 laneId => LaneQueuePointers) public lanePointers;

    /// @notice Ring buffer storage for queued messages per lane and queue index.
    mapping(bytes32 laneId => mapping(uint256 index => QueuedMessage)) public laneQueue;

    /// @notice Registry of per-chain configuration keyed by the destination `chainId`
    mapping(uint256 chainId => ChainConfig) private chainConfigs;

    /**
     * @notice Returns whether a chain is supported for bridging
     * @param chainId Destination chain identifier
     * @return supported True when the chain is enabled for routing
     */
    function supportedChains(uint256 chainId) public view returns (bool supported) {
        supported = chainConfigs[chainId].supported;
    }

    /**
     * @notice Returns the preferred adapter configured for a chain
     * @param chainId Destination chain identifier
     * @return adapter Address of the adapter override or zero when unset
     */
    function preferredAdapter(uint256 chainId) public view returns (IBridgeAdapter adapter) {
        adapter = chainConfigs[chainId].preferredAdapter;
    }

    /**
     * @notice Initializes the coordinator
     * @param _shareToken Canonical share token held in escrow on this chain
     * @param _defaultAdapter Default adapter for chains without preferred adapter
     * @param _admin Default admin granted configuration permissions
     */
    constructor(address _shareToken, IBridgeAdapter _defaultAdapter, address _admin) {
        if (_shareToken == address(0) || address(_defaultAdapter) == address(0) || _admin == address(0)) {
            revert ZeroNotValidInput();
        }
        shareToken = IERC20(_shareToken);
        defaultAdapter = _defaultAdapter;
        _grantRole(DEFAULT_ADMIN_ROLE, _admin);
        _grantRole(BRIDGE_CONFIG_ROLE, _admin);
        _grantRole(QUEUE_MANAGER_ROLE, _admin);
        _grantRole(QUEUE_BYPASS_ROLE, _admin);
    }

    /**
     * @notice Bridge share tokens to another chain
     * @param chainId Destination chain ID
     * @param recipient Address to receive tokens on destination
     * @param amount Amount of share tokens to bridge
     * @param params Adapter-specific parameters
     * @return messageId Unique identifier for the bridge transaction
     */
    function bridge(
        uint256 chainId,
        address recipient,
        uint256 amount,
        bytes calldata params
    )
        external
        payable
        nonReentrant
        returns (bytes32 messageId)
    {
        if (recipient == address(0)) revert ZeroNotValidInput();
        if (amount == 0) revert ZeroNotValidInput();

        IBridgeAdapter adapter = getAdapter(chainId);
        uint256 feeRequired = adapter.estimateBridgeFee(chainId, amount, params);
        if (msg.value < feeRequired) revert InsufficientFee();

        shareToken.safeTransferFrom(msg.sender, address(this), amount);

        messageId = adapter.bridge{ value: msg.value }(chainId, recipient, amount, params);

        emit BridgeInitiated(chainId, recipient, amount, address(adapter), messageId);
    }

    /**
     * @notice Get fee estimate for bridging
     * @param chainId Destination chain ID
     * @param amount Amount to bridge
     * @param params Adapter-specific parameters forwarded to the adapter
     * @return fee Estimated fee in native tokens
     */
    function estimateBridgeFee(
        uint256 chainId,
        uint256 amount,
        bytes calldata params
    )
        external
        view
        returns (uint256 fee)
    {
        if (amount == 0) revert ZeroNotValidInput();

        IBridgeAdapter adapter = getAdapter(chainId);
        fee = adapter.estimateBridgeFee(chainId, amount, params);
    }

    /**
     * @notice Check if a chain is supported for bridging
     * @param chainId Chain ID to check
     * @return supported Whether the chain is supported
     */
    function isChainSupported(uint256 chainId) external view returns (bool supported) {
        return supportedChains(chainId);
    }

    /**
     * @notice Release canonical share tokens for a validated inbound bridge transfer
     * @param srcChainId Source chain ID that originated the transfer
     * @param recipient Address receiving unlocked share tokens on L1
     * @param amount Amount of share tokens to release
     * @param messageId Adapter-supplied identifier for the bridged message
     */
    function settleInboundBridge(
        uint256 srcChainId,
        address recipient,
        uint256 amount,
        bytes32 messageId
    )
        external
        nonReentrant
    {
        if (recipient == address(0)) revert ZeroNotValidInput();
        if (amount == 0) revert ZeroNotValidInput();

        ChainConfig storage config = chainConfigs[srcChainId];

        if (config.supported == false) {
            revert ChainNotSupported(srcChainId);
        }

        address adapter = address(config.preferredAdapter);

        if (msg.sender != address(defaultAdapter) && msg.sender != adapter) {
            revert InvalidAdapter();
        }

        // Passing the sender as this function can only be called by the adapters
        bytes32 laneId = _laneId(srcChainId, msg.sender);
        LaneLimiter storage limiter = laneLimiters[laneId];

        _refill(limiter);

        if (limiter.capacity == 0 || limiter.mode == LaneMode.Paused) {
            revert LaneNotAvailable(laneId);
        }

        if (amount > type(uint128).max) revert ZeroNotValidInput();
        uint128 castAmount = uint128(amount);

        if (limiter.mode == LaneMode.QueueOnly || castAmount > limiter.available) {
            LaneQueuePointers storage pointers = lanePointers[laneId];
            uint64 index = pointers.tail;

            _enqueueMessage(laneId, index, messageId, recipient, castAmount);

            pointers.tail = index + 1;
            return;
        }

        limiter.available -= castAmount;

        shareToken.safeTransfer(recipient, amount);

        emit BridgeReceived(srcChainId, recipient, amount, messageId);
    }

    /**
     * @notice Refill a lane's available capacity based on elapsed time.
     * @dev Caps `available` at `capacity` and updates `lastRefill` to the current block timestamp.
     * @param limiter Lane limiter reference to mutate.
     */
    function _refill(LaneLimiter storage limiter) internal {
        if (limiter.refillRate == 0) return;

        uint256 elapsed = block.timestamp - limiter.lastRefill;
        if (elapsed == 0) return;

        uint256 refillAmount = elapsed * limiter.refillRate;
        uint256 newAvailable = limiter.available + refillAmount;

        if (newAvailable > limiter.capacity) {
            newAvailable = limiter.capacity;
        }

        limiter.available = uint128(newAvailable);
        limiter.lastRefill = uint64(block.timestamp);
    }

    /**
     * @notice Store a message in the lane queue.
     * @dev Records `msg.sender` as the adapter that submitted the settlement for future auditing.
     * @param laneId Lane hash derived from source chain and adapter.
     * @param index Queue index where the message will sit.
     * @param messageId Adapter-supplied identifier for the bridge message.
     * @param recipient Address that will receive tokens once released.
     * @param amount Amount of shares locked for the message.
     */
    function _enqueueMessage(
        bytes32 laneId,
        uint64 index,
        bytes32 messageId,
        address recipient,
        uint128 amount
    )
        internal
    {
        laneQueue[laneId][index] = QueuedMessage({
            messageId: messageId,
            recipient: recipient,
            adapter: msg.sender,
            amount: amount,
            enqueueTimestamp: uint64(block.timestamp),
            status: QueueStatus.Pending
        });

        emit QueueEnqueued(laneId, messageId, recipient, amount, index);
    }

    /**
     * @notice Process queued messages for a specific lane once capacity becomes available.
     * @param srcChainId Source chain whose lane will be drained.
     * @param adapter Adapter address that identified the lane.
     * @param maxToProcess Maximum number of queued entries to attempt (0 processes all available).
     * @return processed Number of queued messages that were released.
     */
    function claimQueued(
        uint256 srcChainId,
        address adapter,
        uint256 maxToProcess
    )
        external
        returns (uint256 processed)
    {
        if (adapter == address(0)) revert ZeroNotValidInput();

        bytes32 laneId = _laneId(srcChainId, adapter);
        LaneLimiter storage limiter = laneLimiters[laneId];
        if (limiter.capacity == 0 || limiter.mode == LaneMode.Paused) revert LaneNotAvailable(laneId);

        _refill(limiter);

        LaneQueuePointers storage pointers = lanePointers[laneId];
        uint64 head = pointers.head;
        uint64 tail = pointers.tail;

        while (head < tail && (maxToProcess == 0 || processed < maxToProcess)) {
            QueuedMessage storage queued = laneQueue[laneId][head];

            if (queued.status != QueueStatus.Pending) {
                head += 1;
                continue;
            }

            if (queued.amount > limiter.available) {
                break;
            }

            limiter.available -= queued.amount;
            queued.status = QueueStatus.Released;

            shareToken.safeTransfer(queued.recipient, queued.amount);
            emit QueueReleased(laneId, queued.messageId, queued.recipient, queued.amount, msg.sender);

            processed += 1;
            head += 1;
        }

        pointers.head = head;
    }

    /**
     * @notice Force release a queued message, bypassing the lane's current availability.
     * @dev Governance-only escape hatch for vetted settlements while the lane remains throttled.
     * @param srcChainId Source chain whose lane contains the queued entry.
     * @param adapter Adapter address that identified the lane.
     * @param index FIFO position to release.
     */
    function forceClaimQueued(uint256 srcChainId, address adapter, uint64 index)
        external
        onlyRole(QUEUE_BYPASS_ROLE)
    {
        if (adapter == address(0)) revert ZeroNotValidInput();

        bytes32 laneId = _laneId(srcChainId, adapter);
        LaneQueuePointers storage pointers = lanePointers[laneId];
        if (index < pointers.head || index >= pointers.tail) revert QueueEntryNotPending(laneId, index);

        QueuedMessage storage queued = laneQueue[laneId][index];

        if (queued.status != QueueStatus.Pending) revert QueueEntryNotPending(laneId, index);

        uint128 amount = queued.amount;
        address recipient = queued.recipient;
        bytes32 messageId = queued.messageId;

        queued.status = QueueStatus.Released;

        shareToken.safeTransfer(recipient, amount);
        emit QueueReleased(laneId, messageId, recipient, amount, msg.sender);

        if (index == pointers.head) {
            uint64 newHead = index + 1;
            while (newHead < pointers.tail) {
                if (laneQueue[laneId][newHead].status == QueueStatus.Pending) {
                    break;
                }
                newHead++;
            }
            pointers.head = newHead;
        }
    }

    /**
     * @notice Add or remove chain from whitelist
     * @param chainId Chain ID to update
     * @param supported Whether to support the chain
     */
    function setSupportedChain(uint256 chainId, bool supported) external onlyRole(BRIDGE_CONFIG_ROLE) {
        if (chainId == 0) revert ZeroNotValidInput();

        chainConfigs[chainId].supported = supported;

        emit ChainSupportUpdated(chainId, supported);
    }

    /**
     * @notice Set preferred adapter for specific chain
     * @param chainId Chain ID
     * @param adapter Adapter address that must reference this hub
     */
    function setPreferredAdapter(uint256 chainId, address adapter) external onlyRole(BRIDGE_CONFIG_ROLE) {
        if (adapter == address(0)) {
            chainConfigs[chainId].preferredAdapter = IBridgeAdapter(address(0));
            emit PreferredAdapterSet(chainId, address(0));
            return;
        }

        require(IBridgeAdapter(adapter).bridgeCoordinator() == address(this), InvalidAdapter());

        chainConfigs[chainId].preferredAdapter = IBridgeAdapter(adapter);

        emit PreferredAdapterSet(chainId, adapter);
    }

    /**
     * @notice Configure or update rate-limit parameters for an inbound lane.
     * @dev Resets `available` to the new `capacity`, effectively refreshing immediate headroom.
     * @param srcChainId Source chain that the lane represents.
     * @param adapter Adapter contract authorised to settle messages for the lane.
     * @param capacity Maximum burst amount unlockable without queueing.
     * @param refillRate Units per second replenished into `available`.
     * @param mode Operational mode controlling queue behaviour.
     */
    function configureLane(uint256 srcChainId, address adapter, uint128 capacity, uint128 refillRate, LaneMode mode)
        public
        onlyRole(QUEUE_MANAGER_ROLE)
    {
        if (srcChainId == 0 || adapter == address(0)) revert ZeroNotValidInput();

        bytes32 laneId = _laneId(srcChainId, adapter);
        LaneLimiter storage limiter = laneLimiters[laneId];

        limiter.capacity = capacity;
        limiter.refillRate = refillRate;
        limiter.available = capacity;
        limiter.lastRefill = uint64(block.timestamp);

        limiter.mode = mode;

        emit LaneConfigured(laneId, srcChainId, adapter, capacity, refillRate, mode);
    }

    function _laneId(uint256 chainId, address adapter) internal pure returns (bytes32 laneId) {
        assembly {
            mstore(0x00, chainId)
            mstore(0x20, shl(96, adapter))
            laneId := keccak256(0x00, 0x40)
        }
    }

    /**
     * @notice Get the adapter for a specific chain
     * @param chainId Chain ID
     * @return adapter Address of the adapter to use
     */
    function getAdapter(uint256 chainId) public view returns (IBridgeAdapter adapter) {
        ChainConfig storage config = chainConfigs[chainId];

        if (config.supported == false) {
            revert ChainNotSupported(chainId);
        }

        adapter = config.preferredAdapter;

        if (adapter != IBridgeAdapter(address(0))) return adapter;
        adapter = defaultAdapter;
    }

    /**
     * @inheritdoc AccessControl
     */
    function supportsInterface(bytes4 interfaceId) public view override(AccessControl) returns (bool) {
        return super.supportsInterface(interfaceId);
    }
}
