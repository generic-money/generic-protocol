// SPDX-License-Identifier: BUSL-1.1
pragma solidity 0.8.29;

import { IBridgeCoordinator } from "../../interfaces/IBridgeCoordinator.sol";
import { IMessageService } from "../../interfaces/bridges/linea/IMessageService.sol";
import { Bytes32AddressLib } from "../../utils/Bytes32AddressLib.sol";
import { LineaBridgeAdapter } from "./LineaBridgeAdapter.sol";
import { ILineaBridgeAdapter } from "../../interfaces/bridges/linea/ILineaBridgeAdapter.sol";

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
     * @notice Emitted when a bridging intent is stored instead of dispatched.
     * @param messageId Deterministic identifier associated with the intent.
     * @param chainId Destination chain identifier.
     * @param remoteAdapter Encoded remote adapter endpoint.
     */
    event BridgingIntentQueued(bytes32 indexed messageId, uint256 indexed chainId, bytes32 indexed remoteAdapter);
    /**
     * @notice Emitted when a previously queued intent is dispatched.
     * @param messageId Deterministic identifier associated with the intent.
     * @param chainId Destination chain identifier.
     * @param remoteAdapter Encoded remote adapter endpoint.
     */
    event BridgingIntentDispatched(bytes32 indexed messageId, uint256 indexed chainId, bytes32 indexed remoteAdapter);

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
     * @param chainId Destination chain identifier.
     * @param remoteAdapter Encoded remote adapter endpoint.
     * @param message Serialized payload destined for the remote coordinator.
     * @param bridgeParams Adapter-specific parameters provided at queue time.
     */
    struct BridgingIntent {
        uint256 chainId;
        bytes32 remoteAdapter;
        bytes message;
        bytes bridgeParams;
    }

    /**
     * @notice Tracks configuration per destination chain (both flags default to false).
     */
    mapping(uint256 chainId => ChainState) public chainState;

    /**
     * @notice Stores queued bridging intents keyed by their message id.
     */
    mapping(bytes32 messageId => BridgingIntent intent) public bridgingIntents;

    constructor(IBridgeCoordinator _coordinator, address owner) LineaBridgeAdapter(_coordinator, owner) { }

    /// @inheritdoc LineaBridgeAdapter
    function _dispatchBridge(
        uint256 chainId,
        bytes32 remoteAdapter,
        bytes calldata message,
        bytes calldata bridgeParams,
        bytes32 messageId
    )
        internal
        override
    {
        ChainState state = chainState[chainId];

        bool depositsAllowed = state == ChainState.Deposits || state == ChainState.Dispatch;
        require(depositsAllowed, DepositsDisabled(chainId));

        if (state == ChainState.Dispatch) {
            // Calling from super instead of internal just so it's more efficient. Logic should be the same in both
            // functions
            super._dispatchBridge(chainId, remoteAdapter, message, bridgeParams, messageId);
        } else {
            require(msg.value == 0, UnexpectedNativeValue());

            bridgingIntents[messageId] = BridgingIntent({
                chainId: chainId, remoteAdapter: remoteAdapter, message: message, bridgeParams: bridgeParams
            });
            emit BridgingIntentQueued(messageId, chainId, remoteAdapter);
        }
    }

    /**
     * @notice Cancels a queued intent and settles the shares back on this chain.
     * @dev Requires the chain configuration to allow same-chain withdrawals.
     * @param messageId Identifier of the stored intent to withdraw.
     */
    function requestSameChainIntentWithdrawal(bytes32 messageId, address receiver) external {
        BridgingIntent memory intent = bridgingIntents[messageId];
        require(intent.chainId != 0, BridgingIntentNotFound(messageId));

        ChainState state = chainState[intent.chainId];
        require(state == ChainState.LocalWithdrawals, LocalWithdrawalsDisabled(intent.chainId));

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
            bridgeType(), intent.chainId, intent.remoteAdapter, updatedMessageData, messageId
        );
    }

    /**
     * @notice Executes a previously queued bridging intent, forwarding it through the bridge.
     * @param messageId Identifier of the stored intent to dispatch.
     */
    function dispatchBridgingIntent(bytes32 messageId) external payable {
        BridgingIntent memory intent = bridgingIntents[messageId];
        require(intent.chainId != 0, BridgingIntentNotFound(messageId));

        ChainState state = chainState[intent.chainId];

        require(state == ChainState.Dispatch, DispatchDisabled(intent.chainId));

        delete bridgingIntents[messageId];

        _dispatchBridgeInternal(intent.chainId, intent.remoteAdapter, intent.message, intent.bridgeParams, messageId);

        emit BridgingIntentDispatched(messageId, intent.chainId, intent.remoteAdapter);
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
        bytes memory bridgeParams,
        bytes32 messageId
    )
        internal
        virtual
    {
        IMessageService messageService = IMessageService(chainIdToMessageService[chainId]);
        require(address(messageService) != address(0), InvalidZeroAddress());

        bytes memory calldata_ = abi.encodeCall(ILineaBridgeAdapter.settleInboundBridge, (message, messageId));
        uint256 fee = estimateBridgeFeeInternal(chainId, message, bridgeParams);
        require(msg.value >= fee, InsufficientFee());

        messageService.sendMessage{ value: fee }(Bytes32AddressLib.toAddressFromLowBytes(remoteAdapter), fee, calldata_);
    }

    /**
     * @notice Sets configuration for a destination chain.
     * @param chainId Destination chain identifier.
     * @param _state Desired lifecycle state for the destination chain.
     */
    function setChainConfig(uint256 chainId, ChainState _state)
        external
        onlyOwner
    {
        require(uint8(_state) <= uint8(type(ChainState).max), InvalidChainConfig(chainId));

        ChainState state = chainState[chainId];
        require(state != _state, ChainConfigUnchanged(chainId));

        chainState[chainId] = _state;

        emit ChainConfigUpdated(chainId, _state);
    }

    /**
     * @notice Quotes the bridge fee for memory-based payloads (queued intents).
     * @dev Mirrors `estimateBridgeFee` but accepts `bytes memory` to avoid calldata copying when replaying intents.
     */
    function estimateBridgeFeeInternal(uint256, bytes memory, bytes memory) public pure returns (uint256 nativeFee) {
        // IMPORTANT: This is hardcoded to 0 because both Linea and Status sponsor transaction on their end.
        // The transactions sponsored on Linea can spend up to 250k gas, more than a million on Status end, which is
        // higher than the expected execution from our L2 proxy.
        return 0;
    }
}
