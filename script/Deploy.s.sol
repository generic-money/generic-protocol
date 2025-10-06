// SPDX-License-Identifier: UNLICENSED
pragma solidity 0.8.29;

import { TransparentUpgradeableProxy } from "@openzeppelin/contracts/proxy/transparent/TransparentUpgradeableProxy.sol";
import { IERC20 } from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import { IERC4626 } from "@openzeppelin/contracts/interfaces/IERC4626.sol";

import { Controller } from "../src/controller/Controller.sol";
import { BaseController, IChainlinkAggregatorLike } from "../src/controller/BaseController.sol";
import { gmUSD } from "../src/gmUSD.sol";
import { MetaVault } from "../src/vault/MetaVault.sol";
import { IYieldDistributor } from "../src/interfaces/IYieldDistributor.sol";
import { OneInchSwapper, IOneInchAggregationRouterLike } from "../src/periphery/OneInchSwapper.sol";

import { Script, console2 } from "forge-std/Script.sol";

contract Deploy is Script {

/**
forge script script/Deploy.s.sol:Deploy --sig "deployPolygon()" \
--rpc-url $RPC_URL --private-key $PRIVATE_KEY \
--broadcast --verify
*/
    function deployPolygon() public {
        // Constants
        address usdc = 0xaf88d065e77c8cC2239327C5EDb3A432268e5831;
        address usdt = 0xFd086bC7CD5C481DCC9C85ebE478A1C0b69FCbb9;

        address usdcStrategy = 0x250CF7c82bAc7cB6cf899b6052979d4B5BA1f9ca;
        address usdtStrategy = 0x2281961480216653529A03D6CE03Ee6B8cdF564E;

        address usdcPriceFeed = 0x50834F3163758fcC1Df9973b6e91f0F0F0434aD3;
        address usdtPriceFeed = 0x3f3f5dF88dC9F13eac63DF89EC16ef6e7E25DdE7;

        address oneInchRouter = 0x111111125421cA6dc452d289314280a0f8842A65;

        vm.startBroadcast();

        // Deploy
        Controller controllerImpl = new Controller();
        Controller controller = Controller(
            address(new TransparentUpgradeableProxy(address(controllerImpl), msg.sender, ""))
        );
        gmUSD gmusd = new gmUSD(address(controller));
        OneInchSwapper swapper = new OneInchSwapper(msg.sender, IOneInchAggregationRouterLike(oneInchRouter));

        controller.initialize(msg.sender, gmusd, msg.sender, swapper, IYieldDistributor(msg.sender));

        // Setup
        controller.grantRole(controller.PRICE_FEED_MANAGER_ROLE(), msg.sender);
        controller.grantRole(controller.VAULT_MANAGER_ROLE(), msg.sender);
        controller.grantRole(controller.YIELD_MANAGER_ROLE(), msg.sender);
        controller.grantRole(controller.CONFIG_MANAGER_ROLE(), msg.sender);
        controller.grantRole(controller.REBALANCING_MANAGER_ROLE(), msg.sender);
        controller.grantRole(controller.REWARDS_MANAGER_ROLE(), msg.sender);
        controller.grantRole(controller.EMERGENCY_PAUSER_ROLE(), msg.sender);
        controller.grantRole(controller.PERIPHERY_MANAGER_ROLE(), msg.sender);

        controller.setPriceFeed(usdc, IChainlinkAggregatorLike(usdcPriceFeed), 86400 seconds);
        controller.setPriceFeed(usdt, IChainlinkAggregatorLike(usdtPriceFeed), 86400 seconds);

        MetaVault usdcVault = new MetaVault(IERC20(usdc), controller, IERC4626(usdcStrategy), msg.sender);
        MetaVault usdtVault = new MetaVault(IERC20(usdt), controller, IERC4626(usdtStrategy), msg.sender);

        controller.addVault(address(usdcVault), BaseController.VaultSettings(1_000_000e18, 0, 10_000), true);
        controller.addVault(address(usdtVault), BaseController.VaultSettings(1_000_000e18, 0, 10_000), true);

        vm.stopBroadcast();

        console2.log("Controller impl:", address(controllerImpl));
        console2.log("Controller proxy:", address(controller));
        console2.log("gmUSD:", address(gmusd));
        console2.log("Swapper:", address(swapper));
        console2.log("USDC Vault:", address(usdcVault));
        console2.log("USDT Vault:", address(usdtVault));
        console2.log("Fee Collector:", msg.sender);
        console2.log("Yield Distributor:", msg.sender);
        console2.log("Admin:", msg.sender);
    }
}
