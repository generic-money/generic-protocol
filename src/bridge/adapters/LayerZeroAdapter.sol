// SPDX-License-Identifier: BUSL-1.1
pragma solidity 0.8.29;

import { OApp, Origin, MessagingFee } from "@layerzerolabs/oapp-evm/contracts/oapp/OApp.sol";
import { OAppOptionsType3 } from "@layerzerolabs/oapp-evm/contracts/oapp/libs/OAppOptionsType3.sol";
import { BaseAdapter, IBridgeCoordinator } from "../BaseAdapter.sol";
import { IBridgeAdapter } from "../../interfaces/IBridgeAdapter.sol";
import { Ownable } from "@openzeppelin/contracts/access/Ownable.sol";
import { Ownable2Step } from "@openzeppelin/contracts/access/Ownable2Step.sol";

/**
 * @title LayerZeroAdapter
 * @notice Bridge adapter using LayerZero's OApp for cross-chain messaging
 * @dev Handles message passing only - does NOT hold or manage tokens
 */
abstract contract LayerZeroAdapter is BaseAdapter, OApp, OAppOptionsType3 {
    /**
     * @notice Emitted whenever a LayerZero endpoint identifier is configured for a given chain id.
     * @param chainId The canonical chain id managed by the bridge coordinator.
     * @param endpointId The LayerZero endpoint id representing that chain within the messaging network.
     */
    event EndpointIdConfigured(uint256 indexed chainId, uint32 indexed endpointId);

    /**
     * @notice The unique identifier for the bridge protocol this adapter implements
     */
    uint16 public constant BRIDGE_TYPE = 1;

    /// @notice Msg type for sending a string, for use in OAppOptionsType3 as an enforced option
    uint16 public constant SEND = 1;

    /**
     * @notice Maps canonical EVM chain identifiers to the corresponding LayerZero endpoint ids.
     * @dev Used during outbound dispatch to resolve the destination endpoint for a given chain.
     */
    mapping(uint256 chainId => uint32 eid) internal chainIdToEndpointId;
    /**
     * @notice Reverse lookup from LayerZero endpoint id back to the configured EVM chain identifier.
     * @dev Consumed within `_lzReceive` to recover the coordinator chain id from the inbound origin metadata.
     */
    mapping(uint32 eid => uint256 chainId) internal endpointIdToChainId;

    constructor(IBridgeCoordinator _coordinator, address owner, address endpoint, address delegate)
        BaseAdapter(_coordinator, owner)
        OApp(endpoint, delegate)
    { }

    /// @inheritdoc BaseAdapter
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
        uint32 dstEid = chainIdToEndpointId[chainId];

        // TODO: Ensure bridgeParams fits the third paramter of the combineOptions in lzSend
        // TODO: Ensure message fits what lzSend expects

        //  Call OAppSender._lzSend to package and dispatch the cross-chain message
        //    - _dstEid:   remote chain's Endpoint ID
        //    - _message:  ABI-encoded string
        //    - _options:  combined execution options (enforced + caller-provided)
        //    - MessagingFee(msg.value, 0): pay all gas as native token; no ZRO
        //    - payable(msg.sender): refund excess gas to caller
        //
        //    combineOptions (from OAppOptionsType3) merges enforced options set by the contract owner
        //    with any additional execution options provided by the caller
        _lzSend(
            dstEid, message, combineOptions(dstEid, SEND, bridgeParams), MessagingFee(msg.value, 0), payable(msg.sender)
        );
    }

    // ──────────────────────────────────────────────────────────────────────────────
    // 2. Receive business logic
    //
    // Override _lzReceive to decode the incoming bytes and apply your logic.
    // The base OAppReceiver.lzReceive ensures:
    //   • Only the LayerZero Endpoint can call this method
    //   • The sender is a registered peer (peers[srcEid] == origin.sender)
    // ──────────────────────────────────────────────────────────────────────────────

    /// @notice Invoked by OAppReceiver when EndpointV2.lzReceive is called
    /// @dev   _origin    Metadata (source chain, sender address, nonce)
    /// @dev   _guid      Global unique ID for tracking this message
    /// @param _message   ABI-encoded bytes (the string we sent earlier)
    /// @dev   _executor  Executor address that delivered the message
    /// @dev   _extraData Additional data from the Executor (unused here)
    function _lzReceive(
        Origin calldata,
        /*_origin*/
        bytes32,
        /*_guid*/
        bytes calldata _message,
        address,
        /*_executor*/
        bytes calldata /*_extraData*/
    )
        internal
        override
    {
        // 1. Decode the incoming bytes into a string
        //    You can use abi.decode, abi.decodePacked, or directly splice bytes
        //    if you know the format of your data structures
        string memory _string = abi.decode(_message, (string));
    }

    /// @inheritdoc IBridgeAdapter
    function estimateBridgeFee(uint256 chainId, bytes calldata message, bytes calldata bridgeParams)
        external
        view
        returns (uint256 nativeFee)
    {
        uint32 dstEid = chainIdToEndpointId[chainId];

        // If bridgeParams is 0x, combineOptions will set whatever is defined in OAppOptionsType3 for this specific dstEid
        // This allows us to define custom gas for each chain we want to call
        return _quote(dstEid, message, combineOptions(dstEid, SEND, bridgeParams), false).nativeFee;
    }

    /// @inheritdoc BaseAdapter
    function bridgeType() public pure override returns (uint16) {
        return BRIDGE_TYPE;
    }

    /**
     * @notice Registers the LayerZero endpoint identifier for a specific chain.
     * @dev Minimal helper to unblock adapter wiring; additional validation can be layered later.
     * @param chainId The canonical chain identifier recognised by the coordinator.
     * @param endpointId The LayerZero endpoint id that should be used when bridging to that chain.
     */
    function setEndpointId(uint256 chainId, uint32 endpointId) external onlyOwner {
        require(chainId != 0, InvalidZeroAddress());
        require(endpointId != 0, InvalidZeroAddress());

        chainIdToEndpointId[chainId] = endpointId;
        endpointIdToChainId[endpointId] = chainId;

        emit EndpointIdConfigured(chainId, endpointId);
    }

    /// @notice Resolves the ownership diamond created by inheriting both Ownable2Step (via BaseAdapter)
    ///         and Ownable (via OAppOptionsType3). The overrides forward control to Ownable2Step so the
    ///         coordinator keeps its two-step ownership semantics while remaining compatible with OApp.
    function transferOwnership(address newOwner) public override(Ownable2Step, Ownable) {
        Ownable2Step.transferOwnership(newOwner);
    }

    function _transferOwnership(address newOwner) internal override(Ownable2Step, Ownable) {
        Ownable2Step._transferOwnership(newOwner);
    }
}
