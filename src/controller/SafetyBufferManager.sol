// SPDX-License-Identifier: BUSL-1.1
pragma solidity 0.8.29;

import { BaseController } from "./BaseController.sol";

/**
 * @title SafetyBufferManager
 * @dev Abstract contract for managing safety buffer operations in the protocol
 * @notice This contract provides functionality to update safety buffer with proper access control
 */
abstract contract SafetyBufferManager is BaseController {
    /**
     * @notice Role identifier for addresses authorized to manage safety buffer operations
     */
    bytes32 public constant SAFETY_BUFFER_MANAGER_ROLE = keccak256("SAFETY_BUFFER_MANAGER_ROLE");

    /**
     * @notice Emitted when the safety buffer is updated
     */
    event SafetyBufferUpdated(uint256 oldBuffer, uint256 newBuffer);

    /**
     * @dev Internal initializer function for SafetyBufferManager
     * @notice This function is called during contract initialization
     */
    // forge-lint: disable-next-line(mixed-case-function)
    function __SafetyBufferManager_init() internal onlyInitializing { }

    /**
     * @notice Updates the safety buffer to a new value
     * @dev Only addresses with SAFETY_BUFFER_MANAGER_ROLE can call this function
     * @param newSafetyBuffer The new safety buffer amount to set
     */
    function updateSafetyBuffer(uint256 newSafetyBuffer) external onlyRole(SAFETY_BUFFER_MANAGER_ROLE) {
        emit SafetyBufferUpdated(safetyBuffer, newSafetyBuffer);
        safetyBuffer = newSafetyBuffer;
    }
}
