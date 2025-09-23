// SPDX-License-Identifier: BUSL-1.1
pragma solidity 0.8.29;

import { VaultManager } from "./VaultManager.sol";
import { FeeManager } from "./FeeManager.sol";
import { PriceFeedManager } from "./PriceFeedManager.sol";

contract Controller is PriceFeedManager, VaultManager, FeeManager {
    error Controller_ZeroAdmin();

    constructor() {
        _disableInitializers();
    }

    function initialize(address admin, address feeCollector_) external initializer {
        require(admin != address(0), Controller_ZeroAdmin());

        _grantRole(DEFAULT_ADMIN_ROLE, admin);

        __PriceFeedManager_init();
        __VaultManager_init();
        __FeeManager_init(feeCollector_);
    }
}
