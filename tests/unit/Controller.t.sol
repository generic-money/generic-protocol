// SPDX-License-Identifier: UNLICENSED
pragma solidity 0.8.29;

import { Test } from "forge-std/Test.sol";

import { Controller, FeeManager } from "../../src/controller/Controller.sol";

import { ControllerHarness } from "../harness/ControllerHarness.sol";

abstract contract ControllerTest is Test {
    ControllerHarness controller;

    address admin = makeAddr("admin");
    address feeCollector = makeAddr("feeCollector");

    function _resetInitializableStorageSlot() internal {
        // reset the Initializable storage slot to allow usage of deployed instance in tests
        vm.store(address(controller), controller.exposed_initializableStorageSlot(), bytes32(0));
    }

    function setUp() public virtual {
        controller = new ControllerHarness();
        _resetInitializableStorageSlot();
        controller.initialize(admin, feeCollector);
    }
}

contract Controller_Constructor_Test is ControllerTest {
    function test_shouldDisableInitializers() public {
        controller = new ControllerHarness();
        bytes32 initializableSlotValue = vm.load(address(controller), controller.exposed_initializableStorageSlot());
        assertEq(uint64(uint256(initializableSlotValue)), type(uint64).max);
    }
}

contract Controller_Initialize_Test is ControllerTest {
    function setUp() public override {
        controller = new ControllerHarness();
        _resetInitializableStorageSlot();
    }

    function test_shouldSetInitialValues() public {
        controller.initialize(admin, feeCollector);

        assertEq(controller.feeCollector(), feeCollector);
        assertEq(controller.hasRole(controller.DEFAULT_ADMIN_ROLE(), admin), true);
        assertEq(controller.exposed_getInitializedVersion(), 1);
    }

    function test_shouldRevert_whenAlreadyInitialized() public {
        controller.initialize(admin, feeCollector);

        vm.expectRevert();
        controller.initialize(admin, feeCollector);
    }

    function test_shouldRevert_whenZeroAdmin() public {
        vm.expectRevert(Controller.Controller_ZeroAdmin.selector);
        controller.initialize(address(0), feeCollector);
    }

    function test_shouldInitVaultsLinkedList() public {
        controller.initialize(admin, feeCollector);

        address sentinelVaults = controller.SENTINEL_VAULTS();
        assertEq(controller.exposed_vaultsLinkedList(sentinelVaults), sentinelVaults);
    }

    function test_shouldRevert_whenZeroFeeCollector() public {
        vm.expectRevert(FeeManager.Fee_FeeCollectorZeroAddress.selector);
        controller.initialize(admin, address(0));
    }
}
