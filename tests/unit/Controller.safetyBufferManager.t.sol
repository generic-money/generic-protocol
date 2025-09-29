// SPDX-License-Identifier: UNLICENSED
pragma solidity 0.8.29;

import { IAccessControl } from "@openzeppelin/contracts/access/IAccessControl.sol";

import { SafetyBufferManager } from "../../src/controller/SafetyBufferManager.sol";

import { ControllerTest } from "./Controller.t.sol";

abstract contract Controller_SafetyBufferManager_Test is ControllerTest {
    address manager = makeAddr("manager");
    bytes32 managerRole;

    function setUp() public virtual override {
        super.setUp();

        managerRole = controller.SAFETY_BUFFER_MANAGER_ROLE();
        vm.prank(admin);
        controller.grantRole(managerRole, manager);
    }
}

contract Controller_SafetyBufferManager_DecreaseSafetyBuffer_Test is Controller_SafetyBufferManager_Test {
    function testFuzz_shouldRevert_whenCallerNotManager(address caller) external {
        vm.assume(caller != manager);

        vm.prank(caller);
        vm.expectRevert(
            abi.encodeWithSelector(IAccessControl.AccessControlUnauthorizedAccount.selector, caller, managerRole)
        );
        controller.decreaseSafetyBuffer(1);
    }

    function test_shouldRevert_whenZeroDecrease() external {
        vm.expectRevert(SafetyBufferManager.SafetyBuffer_ZeroSafetyBufferDecrease.selector);
        vm.prank(manager);
        controller.decreaseSafetyBuffer(0);
    }

    function testFuzz_shouldRevert_whenDecreaseExceedsCurrentSafetyBuffer(uint256 decrease) external {
        decrease = bound(decrease, 10e18 + 1, type(uint256).max);

        controller.workaround_setSafetyBuffer(10e18);

        vm.expectRevert(SafetyBufferManager.SafetyBuffer_SafetyBufferDecreaseExceedsCurrent.selector);
        vm.prank(manager);
        controller.decreaseSafetyBuffer(decrease);
    }

    function testFuzz_shouldDecreaseSafetyBuffer(uint256 decrease) external {
        uint256 oldBuffer = 10e18;
        decrease = bound(decrease, 1, oldBuffer);
        controller.workaround_setSafetyBuffer(oldBuffer);

        vm.prank(manager);
        uint256 newBuffer = controller.decreaseSafetyBuffer(decrease);

        assertEq(newBuffer, oldBuffer - decrease);
        assertEq(controller.safetyBuffer(), newBuffer);
    }

    function test_shouldEmit_SafetyBufferUpdated() external {
        uint256 oldBuffer = 10e18;
        uint256 decrease = 1e18;
        controller.workaround_setSafetyBuffer(oldBuffer);

        vm.expectEmit();
        emit SafetyBufferManager.SafetyBufferUpdated(oldBuffer, oldBuffer - decrease);

        vm.prank(manager);
        controller.decreaseSafetyBuffer(decrease);
    }
}
