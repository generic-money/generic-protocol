// SPDX-License-Identifier: UNLICENSED
pragma solidity 0.8.29;

import { Test } from "forge-std/Test.sol";

import { ControlledERC7575VaultHandler as VaultHandler } from "./handler/ControlledERC7575VaultHandler.sol";

contract ControlledERC7575VaultInvariantTest is Test {
    VaultHandler vault;

    function setUp() public virtual {
        vault = new VaultHandler();

        excludeContract(address(vault.vault()));
        excludeContract(address(vault.asset()));
        excludeContract(address(vault.controller()));
    }

    function invariant_zeroOutputForNonZeroInput() public view {
        assertFalse(vault.zeroOutputForNonZeroInput());
    }
}
