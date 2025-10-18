// SPDX-License-Identifier: BUSL-1.1
pragma solidity 0.8.29;

import { BaseAdapter, IBridgeCoordinator } from "../BaseAdapter.sol";

/**
 * @title LayerZeroAdapter
 * @notice Bridge adapter using LayerZero's OApp for cross-chain messaging
 * @dev Handles message passing only - does NOT hold or manage tokens
 */
abstract contract LayerZeroAdapter is BaseAdapter {
    /**
     * @notice The unique identifier for the bridge protocol this adapter implements
     */
    uint16 public constant BRIDGE_TYPE = 1;

    constructor(IBridgeCoordinator _coordinator, address owner) BaseAdapter(_coordinator, owner) { }

    function _dispatchBridge(
        uint256 chainId,
        bytes32 receiver,
        bytes calldata message,
        bytes calldata bridgeParams,
        bytes32 messageId
    )
        internal
        override
    { }

    function estimateBridgeFee(
        uint256 chainId,
        bytes calldata message,
        bytes calldata bridgeParams
    )
        external
        view
        returns (uint256 nativeFee)
    {
        return 0;
    }

    /// @inheritdoc BaseAdapter
    function bridgeType() public pure override returns (uint16) {
        return BRIDGE_TYPE;
    }
}
