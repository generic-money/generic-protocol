// SPDX-License-Identifier: UNLICENSED
pragma solidity 0.8.29;

import { Controller, Math } from "../../src/controller/Controller.sol";
import { IChainlinkAggregatorLike } from "../../src/interfaces/IChainlinkAggregatorLike.sol";

contract ControllerHarness is Controller {
    // ========================================
    // EXPOSED FUNCTIONS
    // ========================================

    function exposed_initializableStorageSlot() external pure returns (bytes32) {
        return _initializableStorageSlot();
    }

    function exposed_getInitializedVersion() external view returns (uint64) {
        return _getInitializedVersion();
    }

    function exposed_vaultsLinkedList(address vault) external view returns (address) {
        return _vaults[vault];
    }

    function exposed_convertToShares(
        uint256 normalizedAssets,
        uint256 assetPrice,
        uint256 sharePrice,
        Math.Rounding rounding
    )
        external
        pure
        returns (uint256)
    {
        return _convertToShares(normalizedAssets, assetPrice, sharePrice, rounding);
    }

    function exposed_convertToAssets(
        uint256 shares,
        uint256 assetPrice,
        uint256 sharePrice,
        Math.Rounding rounding
    )
        external
        pure
        returns (uint256)
    {
        return _convertToAssets(shares, assetPrice, sharePrice, rounding);
    }

    // ========================================
    // WORKAROUND FUNCTIONS
    // ========================================

    function workaround_setPriceFeedExists(address asset, bool exists) external {
        if (exists) {
            priceFeeds[asset] = PriceFeed(IChainlinkAggregatorLike(address(1)), 1);
        } else {
            delete priceFeeds[asset];
        }
    }

    function workaround_setPriceFeed(address asset, address feed, uint24 heartbeat) external {
        priceFeeds[asset] = PriceFeed(IChainlinkAggregatorLike(feed), heartbeat);
    }

    function workaround_addVault(address vault) external {
        require(vault != SENTINEL_VAULTS && vault != address(0) && !isVault(vault), "Invalid vault");
        _vaults[vault] = _vaults[SENTINEL_VAULTS];
        _vaults[SENTINEL_VAULTS] = vault;
        _vaultsCount++;
    }

    function workaround_setVaultSettings(
        address vault,
        uint224 maxCapacity,
        uint16 minProportionality,
        uint16 maxProportionality
    )
        external
    {
        assert(minProportionality <= maxProportionality && maxProportionality <= MAX_BPS);
        vaultSettings[vault] = VaultSettings({
            maxCapacity: maxCapacity,
            minProportionality: minProportionality,
            maxProportionality: maxProportionality
        });
    }
}
