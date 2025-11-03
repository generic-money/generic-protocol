// SPDX-License-Identifier: UNLICENSED
pragma solidity 0.8.29;

import { WhitelabeledShareUpgradeable, IERC20 } from "../../src/whitelabels/WhitelabeledShareUpgradeable.sol";

contract WhitelabeledShareUpgradeableHarness is WhitelabeledShareUpgradeable {
    function exposed_initializableStorageSlot() external pure returns (bytes32) {
        return _initializableStorageSlot();
    }

    function exposed_getInitializedVersion() external view returns (uint64) {
        return _getInitializedVersion();
    }

    function workaround_initialize(
        string memory name_,
        string memory symbol_,
        IERC20 shareToken_
    )
        external
        initializer
    {
        __WhitelabeledShare_init(name_, symbol_, shareToken_);
    }
}
