// SPDX-License-Identifier: UNLICENSED
pragma solidity 0.8.29;

import { Controller } from "../../src/controller/Controller.sol";
import { IChainlinkAggregatorLike } from "../../src/interfaces/IChainlinkAggregatorLike.sol";

contract ControllerHarness is Controller {
    function exposed_initializableStorageSlot() external pure returns (bytes32) {
        return _initializableStorageSlot();
    }

    function exposed_getInitializedVersion() external view returns (uint64) {
        return _getInitializedVersion();
    }

    function exposed_vaultsLinkedList(address vault) external view returns (address) {
        return _vaults[vault];
    }

    function workaround_setPriceFeedExists(address asset, bool exists) external {
        if (exists) {
            priceFeeds[asset] = PriceFeed(IChainlinkAggregatorLike(address(1)), 1);
        } else {
            delete priceFeeds[asset];
        }
    }

    function workaround_addVault(address vault) external {
        require(vault != SENTINEL_VAULTS && vault != address(0) && !isVault(vault), "Invalid vault");
        _vaults[vault] = _vaults[SENTINEL_VAULTS];
        _vaults[SENTINEL_VAULTS] = vault;
        _vaultsCount++;
    }
}
