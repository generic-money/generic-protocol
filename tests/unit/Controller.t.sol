// SPDX-License-Identifier: UNLICENSED
pragma solidity 0.8.29;

import { Test } from "forge-std/Test.sol";

import {
    Controller,
    FeeManager,
    PeripheryManager,
    IMetaShare,
    IYieldDistributor,
    ISwapper
} from "../../src/controller/Controller.sol";
import { IControlledVault } from "../../src/interfaces/IControlledVault.sol";
import { IChainlinkAggregatorLike } from "../../src/interfaces/IChainlinkAggregatorLike.sol";

import { ControllerHarness } from "../harness/ControllerHarness.sol";

abstract contract ControllerTest is Test {
    ControllerHarness controller;

    address admin = makeAddr("admin");
    IMetaShare share = IMetaShare(makeAddr("share"));
    address feeCollector = makeAddr("feeCollector");
    ISwapper swapper = ISwapper(makeAddr("swapper"));
    IYieldDistributor yieldDistributor = IYieldDistributor(makeAddr("yieldDistributor"));

    function _mockVault(
        address vault,
        address asset,
        uint256 normalizedAssets,
        address priceFeed,
        uint256 price,
        uint256 decimals
    )
        internal
    {
        _mockVault(vault, asset, normalizedAssets, priceFeed, price, decimals, 0, 0, 10_000);
    }

    function _mockVault(
        address vault,
        address asset,
        uint256 normalizedAssets,
        address priceFeed,
        uint256 price,
        uint256 decimals,
        uint224 maxCapacity,
        uint16 minProportionality,
        uint16 maxProportionality
    )
        internal
    {
        vm.mockCall(vault, abi.encodeWithSelector(IControlledVault.asset.selector), abi.encode(asset));
        vm.mockCall(
            vault, abi.encodeWithSelector(IControlledVault.totalNormalizedAssets.selector), abi.encode(normalizedAssets)
        );
        vm.mockCall(
            priceFeed,
            abi.encodeWithSelector(IChainlinkAggregatorLike.latestRoundData.selector),
            abi.encode(0, price, 0, block.timestamp, 0)
        );
        vm.mockCall(priceFeed, abi.encodeWithSelector(IChainlinkAggregatorLike.decimals.selector), abi.encode(decimals));

        controller.workaround_addVault(vault);
        controller.workaround_setPriceFeed(asset, priceFeed, 1 minutes);
        controller.workaround_setVaultSettings(vault, maxCapacity, minProportionality, maxProportionality);
    }

    function _resetInitializableStorageSlot() internal {
        // reset the Initializable storage slot to allow usage of deployed instance in tests
        vm.store(address(controller), controller.exposed_initializableStorageSlot(), bytes32(0));
    }

    function setUp() public virtual {
        controller = new ControllerHarness();
        _resetInitializableStorageSlot();
        controller.initialize(admin, share, feeCollector, swapper, yieldDistributor);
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
        controller.initialize(admin, share, feeCollector, swapper, yieldDistributor);

        assertEq(controller.share(), address(share));
        assertEq(controller.feeCollector(), feeCollector);
        assertEq(controller.swapper(), address(swapper));
        assertEq(controller.yieldDistributor(), address(yieldDistributor));
        assertEq(controller.hasRole(controller.DEFAULT_ADMIN_ROLE(), admin), true);
        assertEq(controller.exposed_getInitializedVersion(), 1);
    }

    function test_shouldRevert_whenAlreadyInitialized() public {
        controller.initialize(admin, share, feeCollector, swapper, yieldDistributor);

        vm.expectRevert();
        controller.initialize(admin, share, feeCollector, swapper, yieldDistributor);
    }

    function test_shouldRevert_whenZeroAdmin() public {
        vm.expectRevert(Controller.Controller_ZeroAdmin.selector);
        controller.initialize(address(0), share, feeCollector, swapper, yieldDistributor);
    }

    function test_shouldRevert_whenZeroShare() public {
        vm.expectRevert(Controller.Controller_ZeroShare.selector);
        controller.initialize(admin, IMetaShare(address(0)), feeCollector, swapper, yieldDistributor);
    }

    function test_shouldInitVaultsLinkedList() public {
        controller.initialize(admin, share, feeCollector, swapper, yieldDistributor);

        address sentinelVaults = controller.SENTINEL_VAULTS();
        assertEq(controller.exposed_vaultsLinkedList(sentinelVaults), sentinelVaults);
    }

    function test_shouldRevert_whenZeroFeeCollector() public {
        vm.expectRevert(FeeManager.Fee_FeeCollectorZeroAddress.selector);
        controller.initialize(admin, share, address(0), swapper, yieldDistributor);
    }

    function test_shouldRevert_whenZeroSwapper() public {
        vm.expectRevert(PeripheryManager.Periphery_ZeroSwapper.selector);
        controller.initialize(admin, share, feeCollector, ISwapper(address(0)), yieldDistributor);
    }

    function test_shouldRevert_whenZeroYieldDistributor() public {
        vm.expectRevert(PeripheryManager.Periphery_ZeroYieldDistributor.selector);
        controller.initialize(admin, share, feeCollector, swapper, IYieldDistributor(address(0)));
    }
}
