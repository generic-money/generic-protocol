// SPDX-License-Identifier: UNLICENSED
pragma solidity 0.8.29;

import { Test } from "forge-std/Test.sol";

import {
    ITransparentUpgradeableProxy
} from "@openzeppelin/contracts/proxy/transparent/TransparentUpgradeableProxy.sol";
import { ProxyAdmin } from "@openzeppelin/contracts/proxy/transparent/ProxyAdmin.sol";

import { Controller } from "../../src/controller/Controller.sol";
import { GenericVault, IERC20 } from "../../src/vault/GenericVault.sol";
import { IChainlinkAggregatorLike } from "../../src/interfaces/IChainlinkAggregatorLike.sol";

contract ControllerUpgradeForkTest is Test {
    address constant USDC = 0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48;
    address constant USDT = 0xdAC17F958D2ee523a2206206994597C13D831ec7;
    address constant USDS = 0xdC035D45d973E3EC169d2276DDab16f1e407384F;

    address proxyAdminOwner = 0x3794d7f91b3Dd3b338FEe671aC6AA42BEA5e3D17;
    ProxyAdmin proxyAdmin = ProxyAdmin(0x55835D50EbD78977a4686264E411f93E8ce75bFb);
    Controller controller = Controller(0x3a64D23313E1bEAABa25Ec13149bD8D514C973Ae);

    address user = makeAddr("user");

    function setUp() public virtual {
        vm.createSelectFork("mainnet");

        deal(user, 1e18);
        deal(USDC, user, 1_000_000e6);
    }

    function _upgradeController() internal {
        Controller newImpl = new Controller();

        vm.startPrank(proxyAdminOwner);
        proxyAdmin.upgradeAndCall(ITransparentUpgradeableProxy(address(controller)), address(newImpl), "");
        vm.stopPrank();
    }

    function test_shouldReturnSameStoredValues() public {
        bool origPaused = controller.paused();
        address origShare = controller.share();

        address origUsdcMainVault = controller.vaultFor(USDC);
        address origUsdtMainVault = controller.vaultFor(USDT);
        address origUsdsMainVault = controller.vaultFor(USDS);

        (IChainlinkAggregatorLike origUsdcPriceFeed,) = controller.priceFeeds(USDC);
        (IChainlinkAggregatorLike origUsdtPriceFeed,) = controller.priceFeeds(USDT);
        (IChainlinkAggregatorLike origUsdsPriceFeed,) = controller.priceFeeds(USDS);

        _upgradeController();

        (IChainlinkAggregatorLike newUsdcPriceFeed,) = controller.priceFeeds(USDC);
        (IChainlinkAggregatorLike newUsdtPriceFeed,) = controller.priceFeeds(USDT);
        (IChainlinkAggregatorLike newUsdsPriceFeed,) = controller.priceFeeds(USDS);

        assertEq(controller.paused(), origPaused);
        assertEq(controller.share(), origShare);
        assertEq(controller.vaultFor(USDC), origUsdcMainVault);
        assertEq(controller.vaultFor(USDT), origUsdtMainVault);
        assertEq(controller.vaultFor(USDS), origUsdsMainVault);
        assertEq(address(newUsdcPriceFeed), address(origUsdcPriceFeed));
        assertEq(address(newUsdtPriceFeed), address(origUsdtPriceFeed));
        assertEq(address(newUsdsPriceFeed), address(origUsdsPriceFeed));
    }

    function test_shouldWithdrawSameAfterUpgrade() public {
        GenericVault vault = GenericVault(controller.vaultFor(USDC));

        vm.startPrank(user);
        IERC20(USDC).approve(controller.vaultFor(USDC), type(uint256).max);
        uint256 shares = vault.deposit(1000e6, user);
        vm.stopPrank();

        uint256 origWithdrawnAmount = vault.previewRedeem(shares);

        _upgradeController();

        vm.prank(user);
        uint256 newWithdrawnAmount = vault.redeem(shares, user, user);

        assertEq(origWithdrawnAmount, newWithdrawnAmount);
    }
}
