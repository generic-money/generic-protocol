// SPDX-License-Identifier: BUSL-1.1
pragma solidity 0.8.29;

import { MetaShareL2 } from "../../../share/MetaShareL2.sol";

/**
 * @title Status USD
 * @notice A Layer 2 mirror of the Generic Money token with minting capabilities
 * @dev This contract extends MetaShareL2 to provide a mintable ERC20 token that serves as a mirror
 * of the Generic Money USD token deployed on Ethereum. The coordinator address receives mint/burn privileges upon
 * deployment.
 */
contract StatusUSD is MetaShareL2 {
    constructor(address coordinator) MetaShareL2(coordinator, "Status USD", "statusUSD") { }
}
