// SPDX-License-Identifier: BUSL-1.1
pragma solidity 0.8.29;

import { IBridgeCoordinator } from "../../interfaces/IBridgeCoordinator.sol";
import { BaseBridgeCoordinator } from "../../bridge/coordinator/BaseBridgeCoordinator.sol";
import { IMessageService } from "../../interfaces/bridges/linea/IMessageService.sol";
import { Bytes32AddressLib } from "../../utils/Bytes32AddressLib.sol";
import { LineaBridgeAdapter } from "./LineaBridgeAdapter.sol";
import { ILineaBridgeAdapter } from "../../interfaces/bridges/linea/ILineaBridgeAdapter.sol";

/**
 * @title LineaPredepositBridgeAdapter
 * @notice Extends the Linea bridge adapter with a staged onboarding flow for new chains.
 * @dev During the predeposit phase, operations queue outbound intents under a placeholder chain id and
 * remote adapter. Once the target chain is live, the owner promotes the placeholder route by invoking
 * `enableDispatch`, which sets the canonical chain override and transitions the lifecycle into `Dispatch`.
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
    error InvalidChainAdapterKey(bytes32 chainAdapterKey);
    /**
     * @notice Thrown when an invalid state transition is attempted.
     */
    error InvalidStateTransition(bytes32 chainAdapterKey, ChainState currentState, ChainState expectedState);
    /**
     * @notice Thrown when the claiming isn't done by the original sender
     */
    error InvalidSender(bytes32 omnichainSender, address currentSender);
    /**
     * @notice Thrown when the message type is not BRIDGE
     */
    error InvalidMessageType();
    /**
     * @notice Thrown when user sends unnecessary funds
     */
    error UnexpectedNativeValue();

    /**
     * @notice Emitted whenever configuration changes for a placeholder route.
     * @param chainId Placeholder chain identifier associated with the stored intent key.
     * @param state Current lifecycle status for the placeholder route.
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
     * @notice Tracks configuration per placeholder route (both flags default to false).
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
     * @param placeholderChainId Placeholder chain identifier recorded with the intent.
     * @param placeholderRemoteAdapter Placeholder remote adapter paired with the placeholder chain.
     * @param messageId Identifier of the stored intent to withdraw.
     * @param receiver Address that receives the settled assets on this chain.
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

        // Checking the hash(placeholderChainId, placeholderRemoteAdapter) match with messageId for security reasons
        // forge-lint: disable-next-line(asm-keccak256)
        bytes32 chainAdapterKey = keccak256(abi.encodePacked(placeholderChainId, placeholderRemoteAdapter));
        require(chainAdapterKey == intent.chainAdapterKey, InvalidChainAdapterKey(chainAdapterKey));

        ChainState state = chainState[chainAdapterKey];
        require(state == ChainState.LocalWithdrawals, LocalWithdrawalsDisabled(placeholderChainId));

        BaseBridgeCoordinator.Message memory queuedMessage = abi.decode(intent.message, (BaseBridgeCoordinator.Message));
        require(queuedMessage.messageType == BaseBridgeCoordinator.MessageType.BRIDGE, InvalidMessageType());
        BaseBridgeCoordinator.BridgeMessage memory bridgeMessage =
            abi.decode(queuedMessage.data, (BaseBridgeCoordinator.BridgeMessage));
        require(
            bridgeMessage.omnichainSender == Bytes32AddressLib.toBytes32WithLowAddress(msg.sender),
            InvalidSender(bridgeMessage.omnichainSender, msg.sender)
        );

        BaseBridgeCoordinator.Message memory rollbackMessage = BaseBridgeCoordinator.Message({
            messageType: BaseBridgeCoordinator.MessageType.ROLLBACK,
            data: abi.encode(
                BaseBridgeCoordinator.RollbackMessage({
                    rollbackedMessageId: messageId,
                    omnichainRecipient: Bytes32AddressLib.toBytes32WithLowAddress(receiver),
                    amount: bridgeMessage.amount
                })
            )
        });

        delete bridgingIntents[messageId];

        coordinator.settleInboundMessage(
            bridgeType(), placeholderChainId, placeholderRemoteAdapter, abi.encode(rollbackMessage), messageId
        );
    }

    /**
     * @notice Executes a previously queued bridging intent, forwarding it through the bridge.
     * @param messageId Identifier of the stored intent to dispatch.
     */
    function dispatchBridgingIntent(bytes32 messageId) external payable {
        BridgingIntent memory intent = bridgingIntents[messageId];
        require(intent.chainAdapterKey != 0, BridgingIntentNotFound(messageId));

        DestinationChainConfig memory cfg = chainOverrides[intent.chainAdapterKey];
        require(cfg.chainId != 0 && cfg.remoteAdapter != 0, InvalidChainAdapterKey(intent.chainAdapterKey));

        ChainState state = chainState[intent.chainAdapterKey];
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
    function _dispatchBridgeInternal(
        uint256 chainId,
        bytes32 remoteAdapter,
        bytes memory message,
        bytes32 messageId
    )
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
     * @notice Enables deposits for a placeholder route.
     * @param placeholderChainId Placeholder destination chain identifier used during predeposit.
     * @param placeholderRemoteAdapter Placeholder remote adapter identifier paired with the chain id.
     */
    function enableDeposits(uint256 placeholderChainId, bytes32 placeholderRemoteAdapter) external onlyOwner {
        require(placeholderChainId != 0, InvalidChainConfig(placeholderChainId));
        require(placeholderRemoteAdapter != bytes32(0), InvalidChainAdapterKey(bytes32(0)));

        // forge-lint: disable-next-line(asm-keccak256)
        bytes32 chainAdapterKey = keccak256(abi.encodePacked(placeholderChainId, placeholderRemoteAdapter));
        ChainState currentState = chainState[chainAdapterKey];
        require(
            currentState == ChainState.Disabled,
            InvalidStateTransition(chainAdapterKey, currentState, ChainState.Disabled)
        );

        chainState[chainAdapterKey] = ChainState.Deposits;

        emit ChainConfigUpdated(placeholderChainId, ChainState.Deposits);
    }

    /**
     * @notice Enables dispatch for a placeholder route and sets the canonical override.
     * @param placeholderChainId Placeholder destination chain identifier used during predeposit.
     * @param placeholderRemoteAdapter Placeholder remote adapter identifier paired with the chain id.
     * @param chainId Canonical chain identifier used for dispatch.
     * @param remoteAdapter Canonical remote adapter identifier used for dispatch.
     */
    function enableDispatch(
        uint256 placeholderChainId,
        bytes32 placeholderRemoteAdapter,
        uint256 chainId,
        bytes32 remoteAdapter
    )
        external
        onlyOwner
    {
        require(placeholderChainId != 0, InvalidChainConfig(placeholderChainId));
        require(chainId != 0, InvalidChainConfig(chainId));
        require(placeholderRemoteAdapter != bytes32(0), InvalidChainAdapterKey(bytes32(0)));
        require(remoteAdapter != bytes32(0), InvalidChainAdapterKey(bytes32(0)));

        // forge-lint: disable-next-line(asm-keccak256)
        bytes32 chainAdapterKey = keccak256(abi.encodePacked(placeholderChainId, placeholderRemoteAdapter));
        ChainState currentState = chainState[chainAdapterKey];

        if (currentState == ChainState.Deposits) {
            chainState[chainAdapterKey] = ChainState.Dispatch;
            emit ChainConfigUpdated(placeholderChainId, ChainState.Dispatch);
        } else if (currentState != ChainState.Dispatch) {
            revert InvalidStateTransition(chainAdapterKey, currentState, ChainState.Deposits);
        }

        DestinationChainConfig storage overrideConfig = chainOverrides[chainAdapterKey];
        overrideConfig.chainId = chainId;
        overrideConfig.remoteAdapter = remoteAdapter;

        emit ChainOverrideConfigured(chainAdapterKey, chainId, remoteAdapter);
    }

    /**
     * @notice Enables same-chain withdrawals for a placeholder route.
     * @param placeholderChainId Placeholder destination chain identifier used during predeposit.
     * @param placeholderRemoteAdapter Placeholder remote adapter identifier paired with the chain id.
     */
    function enableLocalWithdrawals(
        uint256 placeholderChainId,
        bytes32 placeholderRemoteAdapter
    )
        external
        onlyOwner
    {
        require(placeholderChainId != 0, InvalidChainConfig(placeholderChainId));
        require(placeholderRemoteAdapter != bytes32(0), InvalidChainAdapterKey(bytes32(0)));

        // forge-lint: disable-next-line(asm-keccak256)
        bytes32 chainAdapterKey = keccak256(abi.encodePacked(placeholderChainId, placeholderRemoteAdapter));
        ChainState currentState = chainState[chainAdapterKey];
        require(
            currentState == ChainState.Deposits,
            InvalidStateTransition(chainAdapterKey, currentState, ChainState.Deposits)
        );

        chainState[chainAdapterKey] = ChainState.LocalWithdrawals;

        emit ChainConfigUpdated(placeholderChainId, ChainState.LocalWithdrawals);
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
