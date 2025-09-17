// SPDX-License-Identifier: UNLICENSED
pragma solidity 0.8.29;

import { IAccessControl } from "@openzeppelin/contracts/access/IAccessControl.sol";

import { PriceFeedManager } from "../../src/controller/PriceFeedManager.sol";
import { IChainlinkAggregatorLike } from "../../src/interfaces/IChainlinkAggregatorLike.sol";

import { ControllerTest } from "./Controller.t.sol";

abstract contract Controller_PriceFeedManager_Test is ControllerTest {
    address manager = makeAddr("manager");
    bytes32 managerRole;
    address asset = makeAddr("asset");
    IChainlinkAggregatorLike feed = IChainlinkAggregatorLike(makeAddr("feed"));

    function setUp() public virtual override {
        super.setUp();

        managerRole = controller.PRICE_FEED_MANAGER_ROLE();
        vm.prank(admin);
        controller.grantRole(managerRole, manager);
    }
}

contract Controller_PriceFeedManager_SetPriceFeed_Test is Controller_PriceFeedManager_Test {
    function testFuzz_shouldRevert_whenCallerNotManager(address caller) external {
        vm.assume(caller != manager);

        vm.prank(caller);
        vm.expectRevert(
            abi.encodeWithSelector(IAccessControl.AccessControlUnauthorizedAccount.selector, caller, managerRole)
        );
        controller.setPriceFeed(asset, feed);
    }

    function test_shouldRevert_whenAssetIsZero() external {
        vm.prank(manager);
        vm.expectRevert(PriceFeedManager.PriceFeed_ZeroAsset.selector);
        controller.setPriceFeed(address(0), feed);
    }

    function test_shouldRevert_whenFeedIsZero() external {
        vm.prank(manager);
        vm.expectRevert(PriceFeedManager.PriceFeed_ZeroFeed.selector);
        controller.setPriceFeed(asset, IChainlinkAggregatorLike(address(0)));
    }

    function testFuzz_shouldSetPriceFeed(address _feed) external {
        vm.assume(_feed != address(0));

        vm.prank(manager);
        controller.setPriceFeed(asset, IChainlinkAggregatorLike(_feed));

        IChainlinkAggregatorLike returnedFeed = controller.priceFeeds(asset);
        assertEq(address(returnedFeed), _feed);
    }

    function test_shouldEmit_PriceFeedUpdated() external {
        address feed1 = makeAddr("feed1");
        vm.expectEmit();
        emit PriceFeedManager.PriceFeedUpdated(asset, address(0), feed1);

        vm.prank(manager);
        controller.setPriceFeed(asset, IChainlinkAggregatorLike(feed1));

        address feed2 = makeAddr("feed2");
        vm.expectEmit();
        emit PriceFeedManager.PriceFeedUpdated(asset, address(feed1), address(feed2));

        vm.prank(manager);
        controller.setPriceFeed(asset, IChainlinkAggregatorLike(feed2));
    }
}

contract Controller_PriceFeedManager_GetAssetPrice_Test is Controller_PriceFeedManager_Test {
    function _mockFeed(uint8 _decimals, int256 _price) internal {
        vm.mockCall(
            address(feed), abi.encodeWithSelector(IChainlinkAggregatorLike.decimals.selector), abi.encode(_decimals)
        );
        vm.mockCall(
            address(feed), abi.encodeWithSelector(IChainlinkAggregatorLike.latestAnswer.selector), abi.encode(_price)
        );
    }

    function setUp() public override {
        super.setUp();

        vm.prank(manager);
        controller.setPriceFeed(asset, feed);

        _mockFeed(8, 1e8);
    }

    function testFuzz_shouldRevert_whenFeedNotExists(address _asset) external {
        vm.assume(_asset != asset);

        vm.expectRevert(PriceFeedManager.PriceFeed_FeedNotExists.selector);
        controller.getAssetPrice(_asset);
    }

    function testFuzz_shouldRevert_whenPriceInvalid(int256 price) external {
        price = bound(price, type(int256).min, 0);

        vm.mockCall(
            address(feed), abi.encodeWithSelector(IChainlinkAggregatorLike.latestAnswer.selector), abi.encode(price)
        );

        vm.expectRevert(PriceFeedManager.PriceFeed_InvalidPrice.selector);
        controller.getAssetPrice(asset);
    }

    function testFuzz_shouldRevert_whenDecimalsTooHigh(uint8 decimals) external {
        decimals = uint8(bound(decimals, controller.NORMALIZED_PRICE_DECIMALS() + 1, type(uint8).max));

        vm.mockCall(
            address(feed), abi.encodeWithSelector(IChainlinkAggregatorLike.decimals.selector), abi.encode(decimals)
        );

        vm.expectRevert(PriceFeedManager.PriceFeed_DecimalsTooHigh.selector);
        controller.getAssetPrice(asset);
    }

    function testFuzz_shouldReturnNormalizedPrice(int256 price, uint8 decimals) external {
        uint8 normalizedDecimals = controller.NORMALIZED_PRICE_DECIMALS();
        decimals = uint8(bound(decimals, 0, normalizedDecimals));
        price = bound(price, 1, type(int256).max / int256(10) ** normalizedDecimals);
        _mockFeed(decimals, price);

        assertEq(controller.getAssetPrice(asset), uint256(price) * 10 ** (normalizedDecimals - decimals));
    }
}

contract Controller_PriceFeedManager_PriceFeedExists_Test is Controller_PriceFeedManager_Test {
    function test_shouldReturnFalse_whenFeedNotExists() external {
        assertFalse(controller.priceFeedExists(makeAddr("unknown asset")));
    }

    function test_shouldReturnTrue_whenFeedExists() external {
        vm.prank(manager);
        controller.setPriceFeed(asset, feed);

        assertTrue(controller.priceFeedExists(asset));
    }
}
