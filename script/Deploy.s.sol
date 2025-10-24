// SPDX-License-Identifier: UNLICENSED
pragma solidity 0.8.29;

import { TransparentUpgradeableProxy } from "@openzeppelin/contracts/proxy/transparent/TransparentUpgradeableProxy.sol";
import { IERC20 } from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import { IERC4626 } from "@openzeppelin/contracts/interfaces/IERC4626.sol";

import { Controller } from "../src/controller/Controller.sol";
import { BaseController, IChainlinkAggregatorLike } from "../src/controller/BaseController.sol";
import { GenericUSD } from "../src/GenericUSD.sol";
import { MetaVault } from "../src/vault/MetaVault.sol";
import { IYieldDistributor } from "../src/interfaces/IYieldDistributor.sol";
import { OneInchSwapper, IOneInchAggregationRouterLike } from "../src/periphery/OneInchSwapper.sol";

import { BaseScript } from "./Base.s.sol";
import { console2 } from "forge-std/console2.sol";

// TODO: Move this to the readme, not here
/**
 * forge script script/Deploy.s.sol:Deploy --sig "deployPolygon()" \
 * --rpc-url $RPC_URL --private-key $PRIVATE_KEY \
 * --broadcast --verify
 */

contract Deploy is BaseScript {
    struct ControllerRoles {
        address admin;
        address configManager;
        address emergencyManager;
        address priceFeedManager;
        address vaultManager;
        address peripheryManager;
        address rebalancingManager;
        address yieldManager;
        address rewardsManager;
    }

    struct ControllerEntities {
        address yieldDistributor;
        address rewardsCollector;
        address feeCollector;
    }

    // Constants
    address usdc = 0xaf88d065e77c8cC2239327C5EDb3A432268e5831;
    address usdt = 0xFd086bC7CD5C481DCC9C85ebE478A1C0b69FCbb9;

    address usdcStrategy = 0x250CF7c82bAc7cB6cf899b6052979d4B5BA1f9ca;
    address usdtStrategy = 0x2281961480216653529A03D6CE03Ee6B8cdF564E;

    address usdcPriceFeed = 0x50834F3163758fcC1Df9973b6e91f0F0F0434aD3;
    address usdtPriceFeed = 0x3f3f5dF88dC9F13eac63DF89EC16ef6e7E25DdE7;

    address oneInchRouter = 0x111111125421cA6dc452d289314280a0f8842A65;

    function deployL1() public {
        ControllerRoles memory controllerRoles = getControllerRoles();
        ControllerEntities memory controllerEntities = getControllerEntities();
        address oneInchRouterOwner = msg.sender;
        address vaultOwner = msg.sender;

        vm.startBroadcast();

        // Deploy
        Controller controllerImpl = new Controller();
        Controller controller =
            Controller(address(new TransparentUpgradeableProxy(address(controllerImpl), msg.sender, "")));
        GenericUSD gusd = new GenericUSD(address(controller));

        OneInchSwapper swapper = new OneInchSwapper(oneInchRouterOwner, IOneInchAggregationRouterLike(oneInchRouter));

        controller.initialize(
            controllerRoles.admin,
            gusd,
            controllerEntities.feeCollector,
            controllerEntities.rewardsCollector,
            swapper,
            IYieldDistributor(controllerEntities.yieldDistributor)
        );

        // Setup
        // // Controller
        controller.grantRole(controller.CONFIG_MANAGER_ROLE(), controllerRoles.configManager);
        controller.grantRole(controller.EMERGENCY_MANAGER_ROLE(), controllerRoles.emergencyManager);
        controller.grantRole(controller.PRICE_FEED_MANAGER_ROLE(), controllerRoles.priceFeedManager);
        controller.grantRole(controller.VAULT_MANAGER_ROLE(), controllerRoles.vaultManager);
        controller.grantRole(controller.PERIPHERY_MANAGER_ROLE(), controllerRoles.peripheryManager);
        controller.grantRole(controller.REBALANCING_MANAGER_ROLE(), controllerRoles.rebalancingManager);
        controller.grantRole(controller.YIELD_MANAGER_ROLE(), controllerRoles.yieldManager);
        controller.grantRole(controller.REWARDS_MANAGER_ROLE(), controllerRoles.rewardsManager);

        controller.setPriceFeed(usdc, IChainlinkAggregatorLike(usdcPriceFeed), 86_400 seconds);
        controller.setPriceFeed(usdt, IChainlinkAggregatorLike(usdtPriceFeed), 86_400 seconds);

        MetaVault usdcVault = new MetaVault(IERC20(usdc), controller, IERC4626(usdcStrategy), vaultOwner);
        MetaVault usdtVault = new MetaVault(IERC20(usdt), controller, IERC4626(usdtStrategy), vaultOwner);

        controller.addVault(address(usdcVault), BaseController.VaultSettings(1_000_000e18, 0, 10_000), true);
        controller.addVault(address(usdtVault), BaseController.VaultSettings(1_000_000e18, 0, 10_000), true);

        vm.stopBroadcast();

        console2.log("Controller impl:", address(controllerImpl));
        console2.log("Controller proxy:", address(controller));
        console2.log("GUSD:", address(gusd));
        console2.log("Swapper:", address(swapper));
        console2.log("USDC Vault:", address(usdcVault));
        console2.log("USDT Vault:", address(usdtVault));
        console2.log("Fee Collector:", msg.sender);
        console2.log("Yield Distributor:", msg.sender);
        console2.log("Admin:", msg.sender);
    }

    function getControllerRoles() internal view returns (ControllerRoles memory roles) {
        address sender = msg.sender;

        roles = ControllerRoles({
            admin: sender,
            configManager: sender,
            emergencyManager: sender,
            priceFeedManager: sender,
            vaultManager: sender,
            peripheryManager: sender,
            rebalancingManager: sender,
            yieldManager: sender,
            rewardsManager: sender
        });
    }

    function getControllerEntities() internal view returns (ControllerEntities memory entities) {
        address sender = msg.sender;

        entities = ControllerEntities({ yieldDistributor: sender, rewardsCollector: sender, feeCollector: sender });
    }
}
