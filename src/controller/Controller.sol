// SPDX-License-Identifier: BUSL-1.1
pragma solidity 0.8.29;

import { VaultManager } from "./VaultManager.sol";
import { PriceFeedManager } from "./PriceFeedManager.sol";

contract Controller is PriceFeedManager, VaultManager {
    error Controller_ZeroAdmin();

    constructor() {
        _disableInitializers();
    }

    function initialize(address admin) external initializer {
        require(admin != address(0), Controller_ZeroAdmin());

        _grantRole(DEFAULT_ADMIN_ROLE, admin);

        __PriceFeedManager_init();
        __VaultManager_init();
    }
}
