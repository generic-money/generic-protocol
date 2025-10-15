// SPDX-License-Identifier: BUSL-1.1
pragma solidity 0.8.29;

import { Ownable2Step, Ownable } from "@openzeppelin/contracts/access/Ownable2Step.sol";

import { BaseAdapter } from "../BaseAdapter.sol";
import { IBridgeCoordinator } from "../../interfaces/IBridgeCoordinator.sol";
import { IBridgeAdapter } from "../../interfaces/IBridgeAdapter.sol";
import { IMessageService } from "../../interfaces/bridges/linea/IMessageService.sol";
import { ILineaBridgeAdapter } from "../../interfaces/bridges/linea/ILineaBridgeAdapter.sol";
import { Bytes32AddressLib } from "../../utils/Bytes32AddressLib.sol";

contract LineaBridgeAdapter is BaseAdapter, Ownable2Step, ILineaBridgeAdapter {
    /**
     * @notice Thrown when an operation receives the zero address where a contract is required.
     */
    error InvalidZeroAddress();
    /**
     * @notice Thrown when arbitrary calldata does not match the expected encoding format.
     */
    error InvalidParams();
    /**
     * @notice Thrown when a non-authorised caller attempts to invoke restricted functionality.
     */
    error UnauthorizedCaller();
    /**
     * @notice Thrown when the provided fee is insufficient for the bridge operation
     */
    error InsufficientFee();

    /**
     * @notice Emitted whenever the message service endpoint configured for a chain changes.
     * @param chainId The L2 chain identifier associated with the message service.
     * @param previousService The previously configured message service address.
     * @param newService The newly configured message service address.
     */
    event MessageServiceConfigured(
        uint256 indexed chainId, address indexed previousService, address indexed newService
    );

    /**
     * @notice The unique identifier for the bridge protocol this adapter implements
     */
    uint16 private constant BRIDGE_TYPE = 2;

    /**
     * @notice Reverse lookup for authorised Linea message services back to their origin chain id.
     */
    mapping(IMessageService messageService => uint256 chainId) public messageServiceToChainId;
    /**
     * @notice Mapping from chain id to the trusted Linea message service contract.
     */
    mapping(uint256 chainId => IMessageService messageService) public chainIdToMessageService;

    constructor(IBridgeCoordinator _coordinator, address owner) Ownable(owner) BaseAdapter(_coordinator) { }

    /**
     * @notice Updates the Linea message service endpoint used for cross-chain messaging.
     * @dev Callable only by owner.
     * @param _messageService The new message service contract.
     */
    function setMessageService(IMessageService _messageService, uint256 _chainId) external onlyOwner {
        require(address(_messageService) != address(0), InvalidZeroAddress());

        // We need to clean up the previous messageService if it exists
        IMessageService previousService = chainIdToMessageService[_chainId];

        emit MessageServiceConfigured(_chainId, address(previousService), address(_messageService));

        if (address(previousService) != address(0)) {
            messageServiceToChainId[previousService] = 0;
        }
        messageServiceToChainId[_messageService] = _chainId;
        chainIdToMessageService[_chainId] = _messageService;
    }

    /// @inheritdoc IBridgeAdapter
    function bridge(uint256 chainId, bytes32 remoteAdapter, bytes calldata message, bytes calldata bridgeParams)
        external
        payable
        returns (bytes32 messageId)
    {
        require(msg.sender == address(coordinator), UnauthorizedCaller());

        IMessageService messageService = chainIdToMessageService[chainId];
        uint256 messageNumber = messageService.nextMessageNumber();

        messageId = keccak256(abi.encodePacked(chainId, remoteAdapter, messageNumber));

        bytes memory calldata_ = abi.encodeCall(ILineaBridgeAdapter.settleInboundBridge, (message, messageId));
        uint256 fee = estimateBridgeFee(chainId, message, bridgeParams);
        require(msg.value >= fee, InsufficientFee());

        require(address(messageService) != address(0), InvalidZeroAddress());

        messageService.sendMessage{ value: fee }(Bytes32AddressLib.toAddressFromLowBytes(remoteAdapter), fee, calldata_);
    }

    /// @inheritdoc ILineaBridgeAdapter
    function settleInboundBridge(bytes calldata messageData, bytes32 messageId) external {
        IMessageService messageService = IMessageService(msg.sender);
        uint256 chainId = messageServiceToChainId[messageService];

        // If the chain detected is 0, it means the message service isn't whitelisted
        require(chainId != 0, UnauthorizedCaller());

        bytes32 remoteSender = Bytes32AddressLib.toBytes32WithLowAddress(messageService.sender());
        coordinator.settleInboundBridge(BRIDGE_TYPE, chainId, remoteSender, messageData, messageId);
    }

    /// @inheritdoc IBridgeAdapter
    function estimateBridgeFee(uint256, bytes calldata, bytes calldata) public pure returns (uint256 nativeFee) {
        // IMPORTANT: This is hardcoded to 0 because both Linea and Status sponsor transaction on their end.
        // The transactions sponsored on Linea can spend up to 250k gas, more than a million on Status end, which is
        // higher than the expected execution from our L2 proxy.
        return 0;
    }

    /// @inheritdoc IBridgeAdapter
    function bridgeType() external pure returns (uint16) {
        return BRIDGE_TYPE;
    }
}
