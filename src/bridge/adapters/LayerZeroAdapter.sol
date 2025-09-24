// SPDX-License-Identifier: BUSL-1.1
pragma solidity 0.8.29;

import { IBridgeAdapter } from "../../interfaces/IBridgeAdapter.sol";

/**
 * @title LayerZeroAdapter
 * @notice Default bridge adapter using LayerZero's OApp for cross-chain messaging
 * @dev Handles message passing only - does NOT hold or manage tokens
 */
contract LayerZeroAdapter is IBridgeAdapter {
    // State variables
    address public immutable coordinator;

    /**
     * @notice Initializes the LayerZero adapter
     * @param _bridgeCoordinator Reference to ShareBridgeCoordinator for callbacks
     */
    constructor(address _bridgeCoordinator) {
        coordinator = _bridgeCoordinator;
    }

    /**
     * @notice Initiates a bridge transaction via LayerZero
     * @param destChainId The destination chain ID
     * @param recipient Address to receive tokens on destination chain
     * @param amount Amount of tokens to bridge
     * @param adapterParams LayerZero-specific parameters (gas limit, airdrop, etc.)
     * @return messageId Unique identifier for tracking the bridge transaction
     */
    function bridge(
        uint256 destChainId,
        address recipient,
        uint256 amount,
        bytes calldata adapterParams
    )
        external
        payable
        override
        returns (bytes32 messageId)
    {
        // Empty implementation
        return bytes32(0);
    }

    /**
     * @notice Returns the native token fee required for bridging via LayerZero
     * @param destChainId The destination chain ID
     * @param amount Amount of tokens to bridge
     * @param adapterParams LayerZero-specific parameters
     * @return nativeFee The fee amount in native tokens
     */
    function estimateBridgeFee(
        uint256 destChainId,
        uint256 amount,
        bytes calldata adapterParams
    )
        external
        view
        override
        returns (uint256 nativeFee)
    {
        // Empty implementation
        return 0;
    }

    /**
     * @notice Returns the adapter type identifier
     * @return The adapter type "LayerZero"
     */
    function adapterType() external pure override returns (string memory) {
        return "";
    }

    /**
     * @notice Returns the connected ShareBridgeCoordinator address
     */
    function bridgeCoordinator() external view override returns (address) {
        return coordinator;
    }
}
