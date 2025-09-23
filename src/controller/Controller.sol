// SPDX-License-Identifier: BUSL-1.1
pragma solidity 0.8.29;

import { Math } from "@openzeppelin/contracts/utils/math/Math.sol";

import { AccountingLogic } from "./AccountingLogic.sol";
import { FeeManager } from "./FeeManager.sol";
import { PeripheryManager, ISwapper, IYieldDistributor } from "./PeripheryManager.sol";
import { PriceFeedManager } from "./PriceFeedManager.sol";
import { RebalancingManager } from "./RebalancingManager.sol";
import { VaultLimitsLogic } from "./VaultLimitsLogic.sol";
import { VaultManager } from "./VaultManager.sol";
import { YieldManager } from "./YieldManager.sol";
import { IMetaShare } from "../interfaces/IMetaShare.sol";

contract Controller is
    PriceFeedManager,
    VaultManager,
    FeeManager,
    PeripheryManager,
    RebalancingManager,
    AccountingLogic,
    VaultLimitsLogic,
    YieldManager
{
    error Controller_ZeroAdmin();
    error Controller_ZeroShare();

    constructor() {
        _disableInitializers();
    }

    function initialize(
        address admin,
        IMetaShare share_,
        address feeCollector_,
        ISwapper swapper_,
        IYieldDistributor yieldDistributor_
    )
        external
        initializer
    {
        require(admin != address(0), Controller_ZeroAdmin());
        require(address(share_) != address(0), Controller_ZeroShare());

        _grantRole(DEFAULT_ADMIN_ROLE, admin);
        _share = share_;

        __PriceFeedManager_init();
        __VaultManager_init();
        __FeeManager_init(feeCollector_);
        __PeripheryManager_init(swapper_, yieldDistributor_);
        __RebalancingManager_init();
        __YieldManager_init();
    }

    function share() external view returns (address) {
        return address(_share);
    }

    function vaultFor(address asset) external view returns (address) {
        return _vaultFor[asset];
    }
}
