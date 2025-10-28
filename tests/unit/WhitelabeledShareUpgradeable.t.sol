// SPDX-License-Identifier: UNLICENSED
pragma solidity 0.8.29;

import { Test } from "forge-std/Test.sol";

import { IERC20Metadata, IERC20 } from "@openzeppelin/contracts/token/ERC20/extensions/IERC20Metadata.sol";

import { IWhitelabeledShare } from "../../src/interfaces/IWhitelabeledShare.sol";

import { WhitelabeledShareUpgradeableHarness } from "../harness/WhitelabeledShareUpgradeableHarness.sol";

abstract contract WhitelabeledShareUpgradeableTest is Test {
    WhitelabeledShareUpgradeableHarness whitelabel;

    address shareToken = makeAddr("shareToken");

    function _resetInitializableStorageSlot() internal {
        // reset the Initializable storage slot to allow usage of deployed instance in tests
        vm.store(address(whitelabel), whitelabel.exposed_initializableStorageSlot(), bytes32(0));
    }

    function setUp() public virtual {
        whitelabel = new WhitelabeledShareUpgradeableHarness();
        _resetInitializableStorageSlot();
        whitelabel.workaround_initialize("Generic USD", "GUSD", shareToken);

        vm.mockCall(shareToken, abi.encodeWithSelector(IERC20.transferFrom.selector), abi.encode(true));
        vm.mockCall(shareToken, abi.encodeWithSelector(IERC20.transfer.selector), abi.encode(true));
    }
}

contract WhitelabeledShareUpgradeable_Initialize_Test is WhitelabeledShareUpgradeableTest {
    function testFuzz_shouldInitialize(string memory name, string memory symbol, address shareToken) public {
        // We allow zero address for shareToken
        whitelabel = new WhitelabeledShareUpgradeableHarness();
        _resetInitializableStorageSlot();
        whitelabel.workaround_initialize(name, symbol, shareToken);

        assertEq(whitelabel.name(), name);
        assertEq(whitelabel.symbol(), symbol);
        assertEq(whitelabel.shareToken(), shareToken);
    }
}

contract WhitelabeledShareUpgradeable_Wrap_Test is WhitelabeledShareUpgradeableTest {
    function testFuzz_shouldWrapShareTokens(address owner, uint256 amount) public {
        vm.assume(owner != address(0));

        address caller = makeAddr("caller");

        vm.expectCall(
            shareToken, abi.encodeWithSelector(IERC20.transferFrom.selector, caller, address(whitelabel), amount)
        );

        vm.expectEmit();
        emit IWhitelabeledShare.Wrapped(caller, owner, amount);

        vm.prank(caller);
        whitelabel.wrap(owner, amount);

        assertEq(whitelabel.balanceOf(owner), amount);
    }
}

contract WhitelabeledShareUpgradeable_Unwrap_Test is WhitelabeledShareUpgradeableTest {
    address owner = makeAddr("owner");
    uint256 initialBalance = 1000e18;

    function setUp() public override {
        super.setUp();

        // Pre-mint some whitelabeled tokens to test unwrapping
        vm.startPrank(owner);
        whitelabel.wrap(owner, initialBalance);
        whitelabel.approve(address(whitelabel), type(uint256).max);
        vm.stopPrank();
    }

    function testFuzz_shouldUnwrapShareTokens(uint256 amount) public {
        amount = bound(amount, 0, initialBalance);

        vm.expectCall(shareToken, abi.encodeWithSelector(IERC20.transfer.selector, owner, amount));

        vm.expectEmit();
        emit IWhitelabeledShare.Unwrapped(owner, amount);

        vm.prank(owner);
        whitelabel.unwrap(amount);

        assertEq(whitelabel.balanceOf(owner), initialBalance - amount);
    }
}

contract WhitelabeledShareUpgradeable_Decimals_Test is WhitelabeledShareUpgradeableTest {
    function testFuzz_shouldReturnShareTokenDecimals(uint8 decimals) public {
        vm.mockCall(shareToken, abi.encodeWithSelector(IERC20Metadata.decimals.selector), abi.encode(decimals));

        assertEq(whitelabel.decimals(), decimals);
    }
}
