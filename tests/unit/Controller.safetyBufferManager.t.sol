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

contract Controller_SafetyBufferManager_UpdateSafetyBuffer_Test is Controller_SafetyBufferManager_Test {
    function testFuzz_shouldRevert_whenCallerNotManager(address caller) external {
        vm.assume(caller != manager);

        vm.prank(caller);
        vm.expectRevert(
            abi.encodeWithSelector(IAccessControl.AccessControlUnauthorizedAccount.selector, caller, managerRole)
        );
        controller.updateSafetyBuffer(0);
    }

    function testFuzz_shouldUpdateSafetyBuffer(uint256 buffer) external {
        vm.prank(manager);
        controller.updateSafetyBuffer(buffer);

        assertEq(controller.safetyBuffer(), buffer);
    }

    function test_shouldEmit_SafetyBufferUpdated() external {
        uint256 oldBuffer = 10e18;
        uint256 newBuffer = 9e18;
        controller.workaround_setSafetyBuffer(oldBuffer);

        vm.expectEmit();
        emit SafetyBufferManager.SafetyBufferUpdated(oldBuffer, newBuffer);

        vm.prank(manager);
        controller.updateSafetyBuffer(newBuffer);
    }
}
