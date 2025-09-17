// SPDX-License-Identifier: BUSL-1.1
pragma solidity 0.8.29;

import { FeeManager } from "./FeeManager.sol";
import { PeripheryManager, ISwapper, IYieldDistributor } from "./PeripheryManager.sol";
import { PriceFeedManager } from "./PriceFeedManager.sol";
import { RebalancingManager } from "./RebalancingManager.sol";
import { VaultManager, VaultSettings, IControlledVault } from "./VaultManager.sol";

contract Controller is PriceFeedManager, VaultManager, FeeManager, PeripheryManager, RebalancingManager {
    error Controller_ZeroAdmin();

    constructor() {
        _disableInitializers();
    }

    function initialize(
        address admin,
        address feeCollector_,
        ISwapper swapper_,
        IYieldDistributor yieldDistributor_
    )
        external
        initializer
    {
        require(admin != address(0), Controller_ZeroAdmin());

        _grantRole(DEFAULT_ADMIN_ROLE, admin);

        __PriceFeedManager_init();
        __VaultManager_init();
        __FeeManager_init(feeCollector_);
        __PeripheryManager_init(swapper_, yieldDistributor_);
        __RebalancingManager_init();
    }
}
