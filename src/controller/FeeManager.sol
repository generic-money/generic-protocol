// SPDX-License-Identifier: BUSL-1.1
pragma solidity 0.8.29;

import { BaseController } from "./BaseController.sol";

/**
 * @title FeeManager
 * @notice Abstract contract for managing protocol fees and fee collection
 * @dev Inherits from BaseController and provides role-based fee management functionality
 * Implements fee validation, collector management, and emits events for fee updates
 */
abstract contract FeeManager is BaseController {
    /**
     *  @notice Role identifier for addresses authorized to manage fees
     */
    bytes32 public constant FEE_MANAGER_ROLE = keccak256("FEE_MANAGER_ROLE");
    /**
     * @notice Maximum allowed protocol fee in basis points (30%)
     */
    uint256 public constant MAX_PROTOCOL_FEE = 3000; // 30%

    /**
     * @notice Emitted when the protocol fee is updated
     */
    event ProtocolFeeUpdated(uint256 oldFee, uint256 newFee);
    /**
     * @notice Emitted when the fee collector address is updated
     */
    event FeeCollectorUpdated(address indexed oldFeeCollector, address indexed newFeeCollector);

    /**
     * @notice Thrown when attempting to set a fee that exceeds the maximum allowed
     */
    error Fee_ExceedsMax(uint256 limit, uint256 newFee);
    /**
     * @notice Thrown when attempting to set the fee collector to the zero address
     */
    error Fee_FeeCollectorZeroAddress();

    /**
     * @notice Initializes the FeeManager with a fee collector address
     * @dev Internal function called during contract initialization
     * @param feeCollector_ The address that will receive collected protocol fees
     */
    // forge-lint: disable-next-line(mixed-case-function)
    function __FeeManager_init(address feeCollector_) internal onlyInitializing {
        require(feeCollector_ != address(0), Fee_FeeCollectorZeroAddress());
        feeCollector = feeCollector_;
    }

    /**
     * @notice Sets a new protocol fee rate
     * @dev Only callable by addresses with FEE_MANAGER_ROLE
     * @param newFee The new protocol fee in basis points (e.g., 1000 = 10%)
     */
    function setProtocolFee(uint256 newFee) external onlyRole(FEE_MANAGER_ROLE) {
        require(newFee <= MAX_PROTOCOL_FEE, Fee_ExceedsMax(MAX_PROTOCOL_FEE, newFee));
        emit ProtocolFeeUpdated(protocolFee, newFee);
        protocolFee = uint16(newFee);
    }

    /**
     * @notice Updates the address that receives protocol fees
     * @dev Only callable by addresses with FEE_MANAGER_ROLE
     * @param newFeeCollector The new address to receive protocol fees
     */
    function setFeeCollector(address newFeeCollector) external onlyRole(FEE_MANAGER_ROLE) {
        require(newFeeCollector != address(0), Fee_FeeCollectorZeroAddress());
        emit FeeCollectorUpdated(feeCollector, newFeeCollector);
        feeCollector = newFeeCollector;
    }
}
