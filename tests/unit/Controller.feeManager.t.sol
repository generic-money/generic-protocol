// SPDX-License-Identifier: UNLICENSED
pragma solidity 0.8.29;

import { IAccessControl } from "@openzeppelin/contracts/access/IAccessControl.sol";

import { FeeManager } from "../../src/controller/FeeManager.sol";

import { ControllerTest } from "./Controller.t.sol";

abstract contract Controller_FeeManager_Test is ControllerTest {
    address manager = makeAddr("manager");
    bytes32 managerRole;

    function setUp() public virtual override {
        super.setUp();

        managerRole = controller.FEE_MANAGER_ROLE();
        vm.prank(admin);
        controller.grantRole(managerRole, manager);
    }
}

contract Controller_FeeManager_SetProtocolFee_Test is Controller_FeeManager_Test {
    uint256 fee = 1000; // 10%

    function testFuzz_shouldRevert_whenCallerNotFeeManager(address caller) public {
        vm.assume(caller != manager);

        vm.prank(caller);
        vm.expectRevert(
            abi.encodeWithSelector(IAccessControl.AccessControlUnauthorizedAccount.selector, caller, managerRole)
        );
        controller.setProtocolFee(fee);
    }

    function testFuzz_shouldRevert_whenFeeExceedsMax(uint256 newFee) public {
        uint256 maxFee = controller.MAX_PROTOCOL_FEE();
        newFee = bound(newFee, maxFee + 1, type(uint256).max);

        vm.prank(manager);
        vm.expectRevert(abi.encodeWithSelector(FeeManager.Fee_ExceedsMax.selector, maxFee, newFee));
        controller.setProtocolFee(newFee);
    }

    function testFuzz_shouldSetProtocolFee(uint256 newFee) public {
        newFee = bound(newFee, 0, controller.MAX_PROTOCOL_FEE());

        vm.prank(manager);
        controller.setProtocolFee(newFee);

        assertEq(controller.protocolFee(), newFee);
    }

    function test_shouldEmit_ProtocolFeeUpdated() public {
        uint256 fee1 = 1500; // 15%

        vm.expectEmit();
        emit FeeManager.ProtocolFeeUpdated(0, fee1);

        vm.prank(manager);
        controller.setProtocolFee(fee1);

        uint256 fee2 = 800; // 8

        vm.expectEmit();
        emit FeeManager.ProtocolFeeUpdated(fee1, fee2);

        vm.prank(manager);
        controller.setProtocolFee(fee2);
    }
}

contract Controller_FeeManager_SetFeeCollector_Test is Controller_FeeManager_Test {
    function testFuzz_shouldRevert_whenCallerNotFeeManager(address caller) public {
        vm.assume(caller != manager);

        vm.prank(caller);
        vm.expectRevert(
            abi.encodeWithSelector(IAccessControl.AccessControlUnauthorizedAccount.selector, caller, managerRole)
        );
        controller.setFeeCollector(feeCollector);
    }

    function test_shouldRevert_whenFeeCollectorZeroAddress() public {
        vm.prank(manager);
        vm.expectRevert(FeeManager.Fee_FeeCollectorZeroAddress.selector);
        controller.setFeeCollector(address(0));
    }

    function testFuzz_shouldSetFeeCollector(address newFeeCollector) public {
        vm.assume(newFeeCollector != address(0));

        vm.prank(manager);
        controller.setFeeCollector(newFeeCollector);

        assertEq(controller.feeCollector(), newFeeCollector);
    }

    function test_shouldEmit_FeeCollectorUpdated() public {
        address feeCollector1 = makeAddr("feeCollector1");

        vm.expectEmit();
        emit FeeManager.FeeCollectorUpdated(feeCollector, feeCollector1);

        vm.prank(manager);
        controller.setFeeCollector(feeCollector1);

        address feeCollector2 = makeAddr("feeCollector2");

        vm.expectEmit();
        emit FeeManager.FeeCollectorUpdated(feeCollector1, feeCollector2);

        vm.prank(manager);
        controller.setFeeCollector(feeCollector2);
    }
}
