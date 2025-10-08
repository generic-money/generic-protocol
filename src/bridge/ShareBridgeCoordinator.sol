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

    /// @notice Role identifier for managing bridge configuration
    bytes32 public constant BRIDGE_CONFIG_ROLE = keccak256("BRIDGE_CONFIG_ROLE");

    /// @notice Canonical share token held in escrow and locked during outbound bridge requests
    IERC20 public immutable shareToken;
    /// @notice Default bridge adapter (LayerZero in production deploys) used whenever no chain preferred adapter exists
    IBridgeAdapter public immutable defaultAdapter;

    /// @notice Configuration stored per destination chain to govern bridging behaviour
    struct ChainConfig {
        bool supported;
        IBridgeAdapter preferredAdapter;
    }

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
     * @param sender Address that initiated the bridge on the source chain
     * @param recipient Address receiving unlocked share tokens on L1
     * @param amount Amount of share tokens to release
     * @param nonce Message nonce supplied by the adapter for replay protection
     * @param messageId Adapter-supplied identifier for the bridged message
     */
    function settleInboundBridge(
        uint256 srcChainId,
        address sender,
        address recipient,
        uint256 amount,
        uint256 nonce,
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

        sender;
        nonce;
        shareToken.safeTransfer(recipient, amount);

        emit BridgeReceived(srcChainId, recipient, amount, messageId);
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
