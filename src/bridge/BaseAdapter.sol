// SPDX-License-Identifier: BUSL-1.1
pragma solidity 0.8.29;

import { IBridgeAdapter } from "../interfaces/IBridgeAdapter.sol";
import { IBridgeCoordinator } from "../interfaces/IBridgeCoordinator.sol";

/**
 * @title BaseAdapter
 * @notice Abstract base contract for bridge adapters that provides common functionality
 * @dev Implements standard adapter properties and coordinator reference. Inheriting contracts
 * must implement the bridge and estimateBridgeFee functions for specific bridge protocols.
 */
abstract contract BaseAdapter is IBridgeAdapter {
    /**
     * @notice The unique identifier for the bridge protocol this adapter implements
     */
    uint16 public immutable bridgeType;
    /**
     * @notice The bridge coordinator contract that this adapter is connected to
     */
    IBridgeCoordinator public immutable coordinator;

    /**
     * @notice Initializes the base adapter with bridge type and coordinator
     * @param _bridgeType The unique identifier for the bridge protocol
     * @param _coordinator The bridge coordinator contract address
     */
    constructor(uint16 _bridgeType, IBridgeCoordinator _coordinator) {
        bridgeType = _bridgeType;
        coordinator = _coordinator;
    }

    /**
     * @notice Returns the address of the bridge coordinator this adapter is connected to
     * @return The address of the bridge coordinator contract
     */
    function bridgeCoordinator() external view override returns (address) {
        return address(coordinator);
    }
}
