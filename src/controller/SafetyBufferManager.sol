// SPDX-License-Identifier: BUSL-1.1
pragma solidity 0.8.29;

import { BaseController } from "./BaseController.sol";

/**
 * @title SafetyBufferManager
 * @dev Abstract contract for managing safety buffer operations in the protocol
 * @notice This contract provides functionality to decrease safety buffers with proper access control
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
     * @notice Thrown when attempting to decrease safety buffer by zero amount
     */
    error SafetyBuffer_ZeroSafetyBufferDecrease();
    /**
     * @notice Thrown when the decrease amount exceeds the current safety buffer
     */
    error SafetyBuffer_SafetyBufferDecreaseExceedsCurrent();

    /**
     * @dev Internal initializer function for SafetyBufferManager
     * @notice This function is called during contract initialization
     */
    // forge-lint: disable-next-line(mixed-case-function)
    function __SafetyBufferManager_init() internal onlyInitializing { }

    /**
     * @notice Decreases the safety buffer by the specified amount
     * @dev Only addresses with SAFETY_BUFFER_MANAGER_ROLE can call this function
     * @param decrease The amount to decrease the safety buffer by (must be > 0 and <= current buffer)
     * @return newBuffer The new safety buffer amount after the decrease
     */
    function decreaseSafetyBuffer(uint256 decrease)
        external
        onlyRole(SAFETY_BUFFER_MANAGER_ROLE)
        returns (uint256 newBuffer)
    {
        require(decrease > 0, SafetyBuffer_ZeroSafetyBufferDecrease());
        uint256 oldBuffer = safetyBuffer;
        require(decrease <= oldBuffer, SafetyBuffer_SafetyBufferDecreaseExceedsCurrent());
        newBuffer = oldBuffer - decrease;
        emit SafetyBufferUpdated(oldBuffer, newBuffer);
        safetyBuffer = newBuffer;
    }
}
