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

/**
 * forge script script/Deploy.s.sol:Deploy --broadcast --verify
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

    struct ControllerOperators {
        address proxyAdmin;
        address swapperOwner;
        address vaultOwner;
    }

    struct ExternalAddresses {
        address usdc;
        address usdt;
        address usdcStrategy;
        address usdtStrategy;
        address usdcPriceFeed;
        address usdtPriceFeed;
        address oneInchRouter;
    }

    function run() public {
        ControllerRoles memory controllerRoles = _controllerRoles();
        ControllerEntities memory controllerEntities = _controllerEntities();
        ControllerOperators memory controllerOperators = _controllerOperators();
        ExternalAddresses memory externalAddresses = _externalAddresses();

        address deployer = broadcaster;
        address finalAdmin = controllerRoles.admin;
        require(finalAdmin != address(0), "Deploy: admin is zero");

        {
            string memory rpcUrl = vm.envOr({ name: "ETH_RPC_URL", defaultValue: string("") });
            if (bytes(rpcUrl).length == 0) {
                console2.log("RPC URL from env is unset");
            } else {
                console2.log("RPC URL from env:", rpcUrl);
            }
        }
        console2.log("Active chain id:", block.chainid);

        _startBroadcast();

        // Deploy
        Controller controllerImpl = new Controller();
        Controller controller = Controller(
            address(new TransparentUpgradeableProxy(address(controllerImpl), controllerOperators.proxyAdmin, ""))
        );
        GenericUSD gusd = new GenericUSD(address(controller));

        OneInchSwapper swapper = new OneInchSwapper(
            controllerOperators.swapperOwner, IOneInchAggregationRouterLike(externalAddresses.oneInchRouter)
        );

        controller.initialize(
            deployer,
            gusd,
            controllerEntities.feeCollector,
            controllerEntities.rewardsCollector,
            swapper,
            IYieldDistributor(controllerEntities.yieldDistributor)
        );

        // Allow the broadcaster to execute setup actions gated by role checks.
        controller.grantRole(controller.PRICE_FEED_MANAGER_ROLE(), deployer);
        controller.grantRole(controller.VAULT_MANAGER_ROLE(), deployer);

        controller.setPriceFeed(
            externalAddresses.usdc, IChainlinkAggregatorLike(externalAddresses.usdcPriceFeed), 86_400 seconds
        );
        controller.setPriceFeed(
            externalAddresses.usdt, IChainlinkAggregatorLike(externalAddresses.usdtPriceFeed), 86_400 seconds
        );

        MetaVault usdcVault = new MetaVault(
            IERC20(externalAddresses.usdc),
            controller,
            IERC4626(externalAddresses.usdcStrategy),
            controllerOperators.vaultOwner
        );
        MetaVault usdtVault = new MetaVault(
            IERC20(externalAddresses.usdt),
            controller,
            IERC4626(externalAddresses.usdtStrategy),
            controllerOperators.vaultOwner
        );

        controller.addVault(address(usdcVault), BaseController.VaultSettings(1_000_000e18, 0, 10_000), true);
        controller.addVault(address(usdtVault), BaseController.VaultSettings(1_000_000e18, 0, 10_000), true);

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

        if (controllerRoles.priceFeedManager != deployer) {
            controller.revokeRole(controller.PRICE_FEED_MANAGER_ROLE(), deployer);
        }

        if (controllerRoles.vaultManager != deployer) {
            controller.revokeRole(controller.VAULT_MANAGER_ROLE(), deployer);
        }

        if (finalAdmin != deployer) {
            controller.grantRole(controller.DEFAULT_ADMIN_ROLE(), finalAdmin);
            controller.revokeRole(controller.DEFAULT_ADMIN_ROLE(), deployer);
        }

        _stopBroadcast();

        console2.log("=== Deployment Summary ===");

        console2.log("-- Controller Components --");
        console2.log("Controller impl:", address(controllerImpl));
        console2.log("Controller proxy:", address(controller));
        console2.log("GUSD token:", address(gusd));
        console2.log("OneInch swapper:", address(swapper));

        console2.log("-- Vaults --");
        console2.log("USDC vault:", address(usdcVault));
        console2.log("USDT vault:", address(usdtVault));

        console2.log("-- External Addresses --");
        console2.log("USDC token:", externalAddresses.usdc);
        console2.log("USDT token:", externalAddresses.usdt);
        console2.log("USDC strategy:", externalAddresses.usdcStrategy);
        console2.log("USDT strategy:", externalAddresses.usdtStrategy);
        console2.log("USDC price feed:", externalAddresses.usdcPriceFeed);
        console2.log("USDT price feed:", externalAddresses.usdtPriceFeed);
        console2.log("1inch router:", externalAddresses.oneInchRouter);

        console2.log("-- Controller Operators --");
        console2.log("Proxy admin:", controllerOperators.proxyAdmin);
        console2.log("Swapper owner:", controllerOperators.swapperOwner);
        console2.log("Vault owner:", controllerOperators.vaultOwner);

        console2.log("-- Controller Entities --");
        console2.log("Fee collector:", controllerEntities.feeCollector);
        console2.log("Rewards collector:", controllerEntities.rewardsCollector);
        console2.log("Yield distributor:", controllerEntities.yieldDistributor);

        console2.log("-- Controller Roles --");
        console2.log("Admin:", controllerRoles.admin);
        console2.log("Config manager:", controllerRoles.configManager);
        console2.log("Emergency manager:", controllerRoles.emergencyManager);
        console2.log("Price feed manager:", controllerRoles.priceFeedManager);
        console2.log("Vault manager:", controllerRoles.vaultManager);
        console2.log("Periphery manager:", controllerRoles.peripheryManager);
        console2.log("Rebalancing manager:", controllerRoles.rebalancingManager);
        console2.log("Yield manager:", controllerRoles.yieldManager);
        console2.log("Rewards manager:", controllerRoles.rewardsManager);
    }

    function _controllerRoles() internal view returns (ControllerRoles memory roles) {
        roles = ControllerRoles({
            admin: vm.envAddress("CONTROLLER_ADMIN"),
            configManager: vm.envAddress("CONTROLLER_CONFIG_MANAGER"),
            emergencyManager: vm.envAddress("CONTROLLER_EMERGENCY_MANAGER"),
            priceFeedManager: vm.envAddress("CONTROLLER_PRICE_FEED_MANAGER"),
            vaultManager: vm.envAddress("CONTROLLER_VAULT_MANAGER"),
            peripheryManager: vm.envAddress("CONTROLLER_PERIPHERY_MANAGER"),
            rebalancingManager: vm.envAddress("CONTROLLER_REBALANCING_MANAGER"),
            yieldManager: vm.envAddress("CONTROLLER_YIELD_MANAGER"),
            rewardsManager: vm.envAddress("CONTROLLER_REWARDS_MANAGER")
        });
    }

    function _controllerEntities() internal view returns (ControllerEntities memory entities) {
        entities = ControllerEntities({
            yieldDistributor: vm.envAddress("CONTROLLER_YIELD_DISTRIBUTOR"),
            rewardsCollector: vm.envAddress("CONTROLLER_REWARDS_COLLECTOR"),
            feeCollector: vm.envAddress("CONTROLLER_FEE_COLLECTOR")
        });
    }

    function _controllerOperators() internal view returns (ControllerOperators memory operators) {
        operators = ControllerOperators({
            proxyAdmin: vm.envAddress("CONTROLLER_PROXY_ADMIN"),
            swapperOwner: vm.envAddress("CONTROLLER_SWAPPER_OWNER"),
            vaultOwner: vm.envAddress("CONTROLLER_VAULT_OWNER")
        });
    }

    function _externalAddresses() internal view returns (ExternalAddresses memory addresses) {
        addresses = ExternalAddresses({
            usdc: vm.envAddress("USDC_TOKEN"),
            usdt: vm.envAddress("USDT_TOKEN"),
            usdcStrategy: vm.envAddress("USDC_STRATEGY"),
            usdtStrategy: vm.envAddress("USDT_STRATEGY"),
            usdcPriceFeed: vm.envAddress("USDC_PRICE_FEED"),
            usdtPriceFeed: vm.envAddress("USDT_PRICE_FEED"),
            oneInchRouter: vm.envAddress("ONE_INCH_ROUTER")
        });
    }
}
