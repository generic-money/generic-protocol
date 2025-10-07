// SPDX-License-Identifier: UNLICENSED
pragma solidity 0.8.29;

import { IAccessControl } from "@openzeppelin/contracts/access/IAccessControl.sol";
import { ReentrancyGuardTransientUpgradeable } from
    "@openzeppelin/contracts-upgradeable/utils/ReentrancyGuardTransientUpgradeable.sol";
import { IERC20 } from "@openzeppelin/contracts/token/ERC20/IERC20.sol";

import { YieldManager } from "../../src/controller/YieldManager.sol";
import { ConfigManager } from "../../src/controller/ConfigManager.sol";
import { IERC20Mintable } from "../../src/interfaces/IERC20Mintable.sol";

import { ControllerTest } from "./Controller.t.sol";
import { ReentrancySpy } from "../helper/ReentrancySpy.sol";

abstract contract Controller_YieldManager_Test is ControllerTest {
    address manager = makeAddr("manager");
    bytes32 managerRole;

    function setUp() public virtual override {
        super.setUp();

        managerRole = controller.YIELD_MANAGER_ROLE();
        vm.prank(admin);
        controller.grantRole(managerRole, manager);
    }
}

contract Controller_YieldManager_DistributeYield_Test is Controller_YieldManager_Test {
    function setUp() public virtual override {
        super.setUp();

        // Yield is 10e18
        _mockVault(makeAddr("vault1"), makeAddr("asset1"), 100e18, makeAddr("feed1"), 1.1e8, 8);
        vm.mockCall(address(share), abi.encodeWithSelector(IERC20.totalSupply.selector), abi.encode(100e18));
    }

    function testFuzz_shouldRevert_whenCallerNotManager(address caller) public {
        vm.assume(caller != manager);

        vm.expectRevert(
            abi.encodeWithSelector(IAccessControl.AccessControlUnauthorizedAccount.selector, caller, managerRole)
        );
        vm.prank(caller);
        controller.distributeYield(0);
    }

    function testFuzz_shouldRevert_whenRedemptionPriceNotOne(uint256 totalShares) public {
        totalShares = bound(totalShares, 110e18 + 1, type(uint256).max);
        vm.mockCall(address(share), abi.encodeWithSelector(IERC20.totalSupply.selector), abi.encode(totalShares));

        vm.expectRevert(abi.encodeWithSelector(YieldManager.Yield_DistributionPaused.selector));
        vm.prank(manager);
        controller.distributeYield(0);
    }

    function testFuzz_shouldRevert_whenSafetyBufferExceedsYield(uint256 safetyBufferIncrease) public {
        safetyBufferIncrease = bound(safetyBufferIncrease, 9e18, type(uint256).max - 1e18);

        controller.workaround_setSafetyBuffer(1e18);

        vm.expectRevert(abi.encodeWithSelector(YieldManager.Yield_ExcessiveSafetyBuffer.selector));
        vm.prank(manager);
        controller.distributeYield(safetyBufferIncrease);
    }

    function testFuzz_shouldKeepSafetyBufferUndistributed(uint256 safetyBufferIncrease) public {
        safetyBufferIncrease = bound(safetyBufferIncrease, 0, 1e18 - 1);

        controller.workaround_setSafetyBuffer(1e18);

        vm.prank(manager);
        uint256 yield = controller.distributeYield(safetyBufferIncrease);

        assertEq(yield, 10e18 - 1e18 - safetyBufferIncrease);
    }

    function test_shouldIncreaseSafetyBuffer(uint256 safetyBufferIncrease) public {
        safetyBufferIncrease = bound(safetyBufferIncrease, 1, 9e18 - 1);

        controller.workaround_setSafetyBuffer(1e18);

        vm.prank(manager);
        controller.distributeYield(safetyBufferIncrease);

        assertEq(controller.safetyBuffer(), 1e18 + safetyBufferIncrease);
    }

    function test_shouldEmit_SafetyBufferUpdated() public {
        controller.workaround_setSafetyBuffer(1e18);

        vm.expectEmit();
        emit ConfigManager.SafetyBufferUpdated(1e18, 6e18);

        vm.prank(manager);
        controller.distributeYield(5e18);
    }

    function test_shouldCollectFees() public {
        controller.workaround_setProtocolFee(500); // 5%
        uint256 fee = 0.5e18; // 5% of 10e18 yield

        vm.expectCall(
            address(share),
            abi.encodeWithSelector(IERC20Mintable.mint.selector, feeCollector, fee) // 5% of 10e18 yield
        );

        vm.prank(manager);
        uint256 yield = controller.distributeYield(0);

        assertEq(yield, 10e18 - fee);
    }

    function test_shouldEmit_FeeCollected() public {
        controller.workaround_setProtocolFee(500); // 5%

        vm.expectEmit();
        emit YieldManager.FeeCollected(feeCollector, 0.5e18); // 5% of 10e18 yield

        vm.prank(manager);
        controller.distributeYield(0);
    }

    function test_shouldDistributeYield() public {
        vm.expectCall(
            address(share),
            abi.encodeWithSelector(IERC20Mintable.mint.selector, address(yieldDistributor), 10e18) // full yield
        );

        vm.prank(manager);
        uint256 yield = controller.distributeYield(0);

        assertEq(yield, 10e18);
    }

    function test_shouldEmit_YieldDistributed() public {
        vm.expectEmit();
        emit YieldManager.YieldDistributed(address(yieldDistributor), 10e18);

        vm.prank(manager);
        controller.distributeYield(0);
    }

    function testFuzz_shouldDistributeYield(uint256 safetyBuffer, uint256 safetyBufferIncrease, uint256 fee) public {
        safetyBuffer = bound(safetyBuffer, 0, 3e18);
        safetyBufferIncrease = bound(safetyBufferIncrease, 0, 3e18);
        fee = bound(fee, 0, 1000); // max 10% fee

        controller.workaround_setSafetyBuffer(safetyBuffer);
        controller.workaround_setProtocolFee(fee);
        uint256 yield = 10e18 - safetyBuffer - safetyBufferIncrease;
        uint256 expectedFee = yield * fee / 10_000;
        uint256 expectedYield = yield - expectedFee;

        vm.prank(manager);
        uint256 _yield = controller.distributeYield(safetyBufferIncrease);

        assertEq(_yield, expectedYield);
    }

    function test_shouldRevert_whenReentrant() public {
        ReentrancySpy spy = new ReentrancySpy();

        vm.mockFunction(address(share), address(spy), abi.encodeWithSelector(ReentrancySpy.reenter.selector));
        vm.mockFunction(address(share), address(spy), abi.encodeWithSelector(IERC20Mintable.mint.selector));
        ReentrancySpy(address(share)).reenter(
            address(controller), abi.encodeWithSelector(YieldManager.distributeYield.selector, 0)
        );

        vm.expectRevert(ReentrancyGuardTransientUpgradeable.ReentrancyGuardReentrantCall.selector);
        vm.prank(manager);
        controller.distributeYield(0);
    }
}
