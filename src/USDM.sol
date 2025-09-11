// SPDX-License-Identifier: AGPL-3.0-or-later
pragma solidity 0.8.29;

import { MetaShare } from "./share/MetaShare.sol";

/**
 * @title USDM Stablecoin
 * @notice A synthetic asset backed by multiple stablecoin vaults, serving as the Share contract
 * in the ERC7575 Multi-asset vault standard.
 * @dev This contract implements controlled minting and burning capabilities with owner-based
 * access control. It acts as a central token representing claims against a diversified
 * basket of stablecoin assets managed by various vault strategies.
 *
 * Key Features:
 * - ERC20 compliance for standard token operations
 * - Controlled minting and burning functionality with owner access control
 * - Two-step ownership transfer for secure administrative control
 */
contract USDM is MetaShare {
    constructor(address controller) MetaShare(controller, "USDM Stablecoin", "USDM") { }
}
