// SPDX-License-Identifier: BUSL-1.1
pragma solidity 0.8.29;

import { WhitelabeledShareUpgradeable, IERC20 } from "./whitelabels/WhitelabeledShareUpgradeable.sol";

/**
 * @title GenericUSD
 * @notice A fully collateralized, omnichain stablecoin implementation
 * @dev GenericUSD (GUSD) is the primary stablecoin token in the Generic Protocol ecosystem.
 * It serves as a whitelabeled share token that wraps underlying vault shares, enabling
 * seamless integration with the protocol's ERC-4626 vault infrastructure.
 *
 * This contract inherits wrapping/unwrapping functionality from WhitelabeledShareUpgradeable
 * and maintains 1:1 parity with the underlying share token through the wrap/unwrap mechanism.
 */
contract GenericUSD is WhitelabeledShareUpgradeable {
    /**
     * @notice Initializes the GenericUSD contract with the specified underlying share token
     * @param shareToken The address of the underlying share token to wrap
     */
    function initialize(IERC20 shareToken) external initializer {
        __WhitelabeledShare_init("Generic USD", "GUSD", shareToken);
    }
}
