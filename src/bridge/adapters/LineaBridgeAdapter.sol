// SPDX-License-Identifier: BUSL-1.1
pragma solidity 0.8.29;

import { AccessControl } from "@openzeppelin/contracts/access/AccessControl.sol";

import { BaseAdapter } from "../BaseAdapter.sol";
import { IBridgeCoordinator } from "../../interfaces/IBridgeCoordinator.sol";
import { IBridgeAdapter } from "../../interfaces/IBridgeAdapter.sol";

import { IMessageService } from "../../interfaces/bridges/linea/IMessageService.sol";

contract LineaBridgeAdapter is BaseAdapter, AccessControl {
    /**
     * @notice Role identifier allowed to administer Linea adapter configuration.
     */
    bytes32 public constant LINEA_BRIDGE_ADMIN_ROLE = keccak256("LINEA_BRIDGE_ADMIN_ROLE");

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
     * @notice Emitted whenever the message service endpoint configured for a chain changes.
     * @param chainId The L2 chain identifier associated with the message service.
     * @param previousService The previously configured message service address.
     * @param newService The newly configured message service address.
     */
    event MessageServiceConfigured(
        uint256 indexed chainId, address indexed previousService, address indexed newService
    );

    /**
     * @notice Reverse lookup for authorised Linea message services back to their origin chain id.
     */
    mapping(IMessageService messageService => uint256 chainId) public messageServiceToChainId;
    /**
     * @notice Mapping from chain id to the trusted Linea message service contract.
     */
    mapping(uint256 chainId => IMessageService messageService) public chainIdToMessageService;

    constructor(
        uint16 _bridgeType,
        IBridgeCoordinator _coordinator,
        address admin
    )
        BaseAdapter(_bridgeType, _coordinator)
    {
        if (admin == address(0)) revert InvalidZeroAddress();

        _grantRole(DEFAULT_ADMIN_ROLE, admin);
        _grantRole(LINEA_BRIDGE_ADMIN_ROLE, admin);
    }

    /**
     * @notice Updates the Linea message service endpoint used for cross-chain messaging.
     * @dev Callable only by addresses with LINEA_BRIDGE_ADMIN_ROLE.
     * @param _messageService The new message service contract.
     */
    function setMessageService(
        IMessageService _messageService,
        uint256 _chainId
    )
        external
        onlyRole(LINEA_BRIDGE_ADMIN_ROLE)
    {
        if (address(_messageService) == address(0)) {
            revert InvalidZeroAddress();
        }

        emit MessageServiceConfigured(_chainId, address(chainIdToMessageService[_chainId]), address(_messageService));

        // We need to clean up the previous messageService if it exists
        IMessageService previousService = chainIdToMessageService[_chainId];
        if (address(previousService) != address(0)) {
            messageServiceToChainId[previousService] = 0;
        }
        messageServiceToChainId[_messageService] = _chainId;
        chainIdToMessageService[_chainId] = _messageService;
    }

    /// @inheritdoc IBridgeAdapter
    function bridge(
        uint256 chainId,
        bytes32 remoteAdapter,
        bytes calldata message,
        bytes calldata bridgeParams
    )
        external
        payable
        returns (bytes32 messageId)
    {
        if (msg.sender != address(coordinator)) {
            revert UnauthorizedCaller();
        }

        bytes memory calldata_ = abi.encodeCall(IBridgeAdapter.settleInboundBridge, (message));
        uint256 fee = estimateBridgeFee(chainId, message, bridgeParams);

        IMessageService messageService = chainIdToMessageService[chainId];
        if (address(messageService) == address(0)) revert InvalidZeroAddress();

        messageId = bytes32(messageService.nextMessageNumber());

        messageService.sendMessage{ value: fee }(address(uint160(uint256(remoteAdapter))), fee, calldata_);
    }

    /// @inheritdoc IBridgeAdapter
    function settleInboundBridge(bytes calldata messageData) external {
        IMessageService messageService = IMessageService(msg.sender);
        uint256 chainId = messageServiceToChainId[messageService];

        // If the chain detected is 0, it means the message service isn't whitelisted
        if (chainId == 0) revert UnauthorizedCaller();

        // forge-lint: disable-next-line(asm-keccak256)
        bytes32 messageId = keccak256(abi.encodePacked(chainId, msg.sender, messageData));

        bytes32 remoteSender = bytes32(uint256(uint160(messageService.sender())));
        coordinator.settleInboundBridge(bridgeType, chainId, remoteSender, messageData, messageId);
    }

    /// @inheritdoc IBridgeAdapter
    function estimateBridgeFee(uint256, bytes calldata, bytes calldata) public pure returns (uint256 nativeFee) {
        // IMPORTANT: This is hardcoded to 0 because both Linea and Status sponsor transaction on their end.
        // The transactions sponsored on Linea can spend up to 250k gas, more than a million on Status end, which is
        // higher than the expected execution from our L2 proxy.
        return 0;
    }
}
