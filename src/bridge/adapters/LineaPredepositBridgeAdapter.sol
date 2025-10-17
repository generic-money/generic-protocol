// SPDX-License-Identifier: BUSL-1.1
pragma solidity 0.8.29;

import { IBridgeCoordinator } from "../../interfaces/IBridgeCoordinator.sol";
import { IMessageService } from "../../interfaces/bridges/linea/IMessageService.sol";
import { Bytes32AddressLib } from "../../utils/Bytes32AddressLib.sol";
import { LineaBridgeAdapter } from "./LineaBridgeAdapter.sol";
import { ILineaBridgeAdapter } from "../../interfaces/bridges/linea/ILineaBridgeAdapter.sol";

/**
 * @title LineaPredepositBridgeAdapter
 * @notice Extends the Linea bridge adapter with a staged onboarding flow for new chains.
 * @dev During the predeposit phase, operations queue outbound intents under a placeholder chain id and
 * remote adapter. Once the target chain is live, the owner overrides the `chainAdapterKey` to the newly deployed chain
 * and remoteAdapter via `configureChainOverride`. Then promotes the route by updating `chainState` to `Dispatch`.
 * Additionally for the normal bridging the admin should deploy a normal LineaBridgeAdapter, instead of using the
 * predeposit.
 */
contract LineaPredepositBridgeAdapter is LineaBridgeAdapter {
    /**
     * @notice Thrown when bridging is paused for the requested chain.
     */
    error DispatchDisabled(uint256 chainId);
    /**
     * @notice Thrown when deposits are not permitted for the requested chain.
     */
    error DepositsDisabled(uint256 chainId);
    /**
     * @notice Thrown when withdrawals within the same chain are not permitted
     */
    error LocalWithdrawalsDisabled(uint256 chainId);
    /**
     * @notice Thrown when attempting to access an intent that does not exist.
     */
    error BridgingIntentNotFound(bytes32 messageId);
    /**
     * @notice Thrown when an invalid chain configuration is provided.
     */
    error InvalidChainConfig(uint256 chainId);
    /**
     * @notice Thrown when attempting to set identical configuration for a chain.
     */
    error ChainConfigUnchanged(uint256 chainId);
    /**
     * @notice Thrown when attempting to configure an override with invalid parameters.
     */
    error InvalidChainAdapterKey(bytes32 chainAdapterKey);
    /**
     * @notice Thrown when attempting to configure identical override parameters.
     */
    error ChainOverrideUnchanged(bytes32 chainAdapterKey);
    /**
     * @notice Thrown when provided chain adapter parameters do not match the stored intent key.
     */
    error ChainAdapterMismatch(bytes32 expectedChainAdapterKey, uint256 providedChainId, bytes32 providedRemoteAdapter);
    /**
     * @notice Thrown when the claiming isn't done by the original sender
     */
    error InvalidSender(bytes32 omnichainSender, address currentSender);
    /**
     * @notice Thrown when user sends unnecessary funds
     */
    error UnexpectedNativeValue();

    /**
     * @notice Emitted whenever configuration changes for a chain.
     * @param chainId Destination chain identifier.
     * @param state Current status of the chain
     */
    event ChainConfigUpdated(uint256 indexed chainId, ChainState state);
    /**
     * @notice Emitted whenever the destination override for a chain adapter key changes.
     * @param chainAdapterKey Hash of the temporal chainId and adapter used while predepositing.
     * @param chainId Destination chain identifier set for dispatching queued intents.
     * @param remoteAdapter Encoded remote adapter endpoint configured for dispatching.
     */
    event ChainOverrideConfigured(
        bytes32 indexed chainAdapterKey, uint256 indexed chainId, bytes32 indexed remoteAdapter
    );

    /**
     * @notice Emitted when a bridging intent is stored instead of dispatched.
     * @param messageId Deterministic identifier associated with the intent.
     * @param chainAdapterKey Hash of the temporal chainId and Adapter
     */
    event BridgingIntentQueued(bytes32 indexed messageId, bytes32 indexed chainAdapterKey);
    /**
     * @notice Emitted when a previously queued intent is dispatched.
     * @param messageId Deterministic identifier associated with the intent.
     * @param chainAdapterKey Hash of the temporal chainId and Adapter
     */
    event BridgingIntentDispatched(bytes32 indexed messageId, bytes32 indexed chainAdapterKey);

    /**
     * @notice Lifecycle states a chain configuration can assume.
     */
    enum ChainState {
        Disabled,
        Deposits,
        Dispatch,
        LocalWithdrawals
    }

    /**
     * @notice Snapshot of a queued bridging intent awaiting execution.
     * @param chainAdapterKey Hash of the temporal chainId and Adapter
     * @param message Serialized payload destined for the remote coordinator.
     */
    struct BridgingIntent {
        bytes32 chainAdapterKey;
        bytes message;
    }

    /**
     * @notice Endpoint and id for destiantion chains
     * @param chainId Destination chain identifier
     * @param remoteAdapter Encoded remote adapter endpoint.
     */
    struct DestinationChainConfig {
        uint256 chainId;
        bytes32 remoteAdapter;
    }

    /**
     * @notice Tracks configuration per destination chain (both flags default to false).
     */
    mapping(bytes32 chainAdapterKey => ChainState) public chainState;

    /**
     * @notice Stores queued bridging intents keyed by their message id.
     */
    mapping(bytes32 messageId => BridgingIntent intent) public bridgingIntents;

    /**
     * @notice Stores the chain config based on the keys stored in the intents
     */
    mapping(bytes32 chainAdapterKey => DestinationChainConfig chainConfig) public chainOverrides;

    constructor(IBridgeCoordinator _coordinator, address owner) LineaBridgeAdapter(_coordinator, owner) { }

    /// @inheritdoc LineaBridgeAdapter
    function _dispatchBridge(
        uint256 placeholderChainId,
        bytes32 placeholderRemoteAdapter,
        bytes calldata message,
        bytes calldata,
        bytes32 messageId
    )
        internal
        override
    {
        // forge-lint: disable-next-line(asm-keccak256)
        bytes32 chainAdapterKey = keccak256(abi.encodePacked(placeholderChainId, placeholderRemoteAdapter));
        ChainState state = chainState[chainAdapterKey];

        require(state == ChainState.Deposits, DepositsDisabled(placeholderChainId));
        require(msg.value == 0, UnexpectedNativeValue());

        bridgingIntents[messageId] = BridgingIntent({ chainAdapterKey: chainAdapterKey, message: message });
        emit BridgingIntentQueued(messageId, chainAdapterKey);
    }

    /**
     * @notice Cancels a queued intent and settles the shares back on this chain.
     * @dev Requires the chain configuration to allow same-chain withdrawals.
     * @param messageId Identifier of the stored intent to withdraw.
     */
    function requestSameChainIntentWithdrawal(
        uint256 placeholderChainId,
        bytes32 placeholderRemoteAdapter,
        bytes32 messageId,
        address receiver
    )
        external
    {
        BridgingIntent memory intent = bridgingIntents[messageId];
        require(intent.chainAdapterKey != 0, BridgingIntentNotFound(messageId));
        // forge-lint: disable-next-line(asm-keccak256)
        bytes32 chainAdapterKey = keccak256(abi.encodePacked(placeholderChainId, placeholderRemoteAdapter));
        require(
            chainAdapterKey == intent.chainAdapterKey,
            ChainAdapterMismatch(intent.chainAdapterKey, placeholderChainId, placeholderRemoteAdapter)
        );

        ChainState state = chainState[chainAdapterKey];
        require(state == ChainState.LocalWithdrawals, LocalWithdrawalsDisabled(placeholderChainId));

        IBridgeCoordinator.Message memory queuedMessage = abi.decode(intent.message, (IBridgeCoordinator.Message));
        require(
            queuedMessage.omnichainSender == Bytes32AddressLib.toBytes32WithLowAddress(msg.sender),
            InvalidSender(queuedMessage.omnichainSender, msg.sender)
        );

        bytes memory updatedMessageData = abi.encode(
            IBridgeCoordinator.Message({
                omnichainSender: queuedMessage.omnichainSender,
                omnichainRecipient: Bytes32AddressLib.toBytes32WithLowAddress(receiver),
                amount: queuedMessage.amount
            })
        );

        delete bridgingIntents[messageId];

        coordinator.settleInboundBridge(
            bridgeType(), placeholderChainId, placeholderRemoteAdapter, updatedMessageData, messageId
        );
    }

    /**
     * @notice Executes a previously queued bridging intent, forwarding it through the bridge.
     * @param messageId Identifier of the stored intent to dispatch.
     */
    function dispatchBridgingIntent(uint256 placeholderChainId, bytes32 placeholderRemoteAdapter, bytes32 messageId)
        external
        payable
    {
        BridgingIntent memory intent = bridgingIntents[messageId];
        require(intent.chainAdapterKey != 0, BridgingIntentNotFound(messageId));

        DestinationChainConfig memory cfg = chainOverrides[intent.chainAdapterKey];
        require(cfg.chainId != 0 && cfg.remoteAdapter != 0, InvalidChainAdapterKey(intent.chainAdapterKey));

        // forge-lint: disable-next-line(asm-keccak256)
        bytes32 chainAdapterKey = keccak256(abi.encodePacked(placeholderChainId, placeholderRemoteAdapter));
        require(
            chainAdapterKey == intent.chainAdapterKey,
            ChainAdapterMismatch(intent.chainAdapterKey, placeholderChainId, placeholderRemoteAdapter)
        );

        ChainState state = chainState[chainAdapterKey];
        require(state == ChainState.Dispatch, DispatchDisabled(cfg.chainId));

        delete bridgingIntents[messageId];
        _dispatchBridgeInternal(cfg.chainId, cfg.remoteAdapter, intent.message, messageId);

        emit BridgingIntentDispatched(messageId, intent.chainAdapterKey);
    }

    /**
     * @notice Dispatches a bridging payload held in memory, reusing Linea transport logic.
     * @dev Exists alongside the calldata version to handle intents stored in storage (bytes memory).
     *      Forwarding directly to `super._dispatchBridge` would fail due to calldata/memory mismatch.
     */
    function _dispatchBridgeInternal(uint256 chainId, bytes32 remoteAdapter, bytes memory message, bytes32 messageId)
        internal
    {
        IMessageService messageService = IMessageService(chainIdToMessageService[chainId]);
        require(address(messageService) != address(0), InvalidZeroAddress());

        bytes memory calldata_ = abi.encodeCall(ILineaBridgeAdapter.settleInboundBridge, (message, messageId));
        uint256 fee = estimateBridgeFeeInternal(chainId, message);
        require(msg.value >= fee, InsufficientFee());

        messageService.sendMessage{ value: fee }(Bytes32AddressLib.toAddressFromLowBytes(remoteAdapter), fee, calldata_);
    }

    /**
     * @notice Sets configuration for a placeholder destination route.
     * @param placeholderChainId Placeholder destination chain identifier used during predeposit.
     * @param placeholderRemoteAdapter Placeholder remote adapter identifier paired with the chain id.
     * @param _state Desired lifecycle state for the placeholder route.
     */
    function setChainConfig(uint256 placeholderChainId, bytes32 placeholderRemoteAdapter, ChainState _state) external onlyOwner {
        require(uint8(_state) <= uint8(type(ChainState).max), InvalidChainConfig(placeholderChainId));

        // forge-lint: disable-next-line(asm-keccak256)
        bytes32 chainAdapterKey = keccak256(abi.encodePacked(placeholderChainId, placeholderRemoteAdapter));
        ChainState state = chainState[chainAdapterKey];
        require(state != _state, ChainConfigUnchanged(placeholderChainId));

        chainState[chainAdapterKey] = _state;

        emit ChainConfigUpdated(placeholderChainId, _state);
    }

    /**
     * @notice Overrides the destination chain configuration for a queued intent key.
     * @param chainAdapterKey Hash of the placeholder chain id and adapter used while predepositing.
     * @param newChainId The canonical chain identifier for dispatch.
     * @param newRemoteAdapter Encoded remote adapter endpoint for dispatching intents.
     */
    function configureChainOverride(bytes32 chainAdapterKey, uint256 newChainId, bytes32 newRemoteAdapter)
        external
        onlyOwner
    {
        require(chainAdapterKey != 0, InvalidChainAdapterKey(chainAdapterKey));
        require(newChainId != 0, InvalidChainConfig(newChainId));
        require(newRemoteAdapter != bytes32(0), InvalidChainAdapterKey(chainAdapterKey));

        DestinationChainConfig storage overrideConfig = chainOverrides[chainAdapterKey];

        require(
            overrideConfig.chainId != newChainId || overrideConfig.remoteAdapter != newRemoteAdapter,
            ChainOverrideUnchanged(chainAdapterKey)
        );

        overrideConfig.chainId = newChainId;
        overrideConfig.remoteAdapter = newRemoteAdapter;

        emit ChainOverrideConfigured(chainAdapterKey, newChainId, newRemoteAdapter);
    }

    /**
     * @notice Quotes the bridge fee for memory-based payloads (queued intents).
     * @dev Mirrors `estimateBridgeFee` but accepts `bytes memory` to avoid calldata copying when replaying intents.
     */
    function estimateBridgeFeeInternal(uint256, bytes memory) public pure returns (uint256 nativeFee) {
        // IMPORTANT: This is hardcoded to 0 because both Linea and Status sponsor transaction on their end.
        // The transactions sponsored on Linea can spend up to 250k gas, more than a million on Status end, which is
        // higher than the expected execution from our L2 proxy.
        return 0;
    }
}
