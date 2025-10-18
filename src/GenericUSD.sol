// SPDX-License-Identifier: BUSL-1.1
pragma solidity 0.8.29;

import { MetaShare } from "./share/MetaShare.sol";

/**
 * @title Generic USD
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
contract GenericUSD is MetaShare {
    constructor(address controller, string memory name, string memory symbol) MetaShare(controller, name, symbol) { }
}
