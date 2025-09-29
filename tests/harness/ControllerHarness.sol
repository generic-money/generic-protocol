// SPDX-License-Identifier: UNLICENSED
pragma solidity 0.8.29;

import { Math } from "@openzeppelin/contracts/utils/math/Math.sol";

import { Controller } from "../../src/controller/Controller.sol";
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

    function exposed_vaultLimitsContext() external view returns (Context memory context) {
        return _vaultLimitsContext();
    }

    function exposed_maxDepositLimit(address vault) external view returns (uint256 max) {
        return _maxDepositLimit(_vaultLimitsContext(), vault);
    }

    function exposed_maxWithdrawLimit(address vault) external view returns (uint256 max) {
        return _maxWithdrawLimit(_vaultLimitsContext(), vault);
    }

    function exposed_maxDepositByThisVaultMaxCapacity(
        uint256 maxCapacity,
        uint256 vaultAssets
    )
        external
        pure
        returns (uint256)
    {
        Context memory context = Context(new address[](1), new uint256[](1), new VaultSettings[](1), 0);
        context.settings[0].maxCapacity = uint224(maxCapacity);
        context.assets[0] = vaultAssets;
        return _maxDepositByThisVaultMaxCapacity(context, 0);
    }

    function exposed_maxDepositByThisVaultMaxProportionality(
        uint16 maxProportionality,
        uint256 vaultAssets,
        uint256 totalAssets
    )
        external
        pure
        returns (uint256)
    {
        Context memory context = Context(new address[](1), new uint256[](1), new VaultSettings[](1), 0);
        context.settings[0].maxProportionality = maxProportionality;
        context.assets[0] = vaultAssets;
        context.totalAssets = totalAssets;
        return _maxDepositByThisVaultMaxProportionality(context, 0);
    }

    function exposed_maxDepositByOtherVaultMinProportionality(
        uint16 minProportionality,
        uint256 vaultAssets,
        uint256 totalAssets
    )
        external
        pure
        returns (uint256)
    {
        Context memory context = Context(new address[](1), new uint256[](1), new VaultSettings[](1), 0);
        context.settings[0].minProportionality = minProportionality;
        context.assets[0] = vaultAssets;
        context.totalAssets = totalAssets;
        return _maxDepositByOtherVaultMinProportionality(context, 0);
    }

    function exposed_maxWithdrawByThisVaultMinProportionality(
        uint16 minProportionality,
        uint256 vaultAssets,
        uint256 totalAssets
    )
        external
        pure
        returns (uint256)
    {
        Context memory context = Context(new address[](1), new uint256[](1), new VaultSettings[](1), 0);
        context.settings[0].minProportionality = minProportionality;
        context.assets[0] = vaultAssets;
        context.totalAssets = totalAssets;
        return _maxWithdrawByThisVaultMinProportionality(context, 0);
    }

    function exposed_maxWithdrawByOtherVaultMaxProportionality(
        uint16 maxProportionality,
        uint256 vaultAssets,
        uint256 totalAssets
    )
        external
        pure
        returns (uint256)
    {
        Context memory context = Context(new address[](1), new uint256[](1), new VaultSettings[](1), 0);
        context.settings[0].maxProportionality = maxProportionality;
        context.assets[0] = vaultAssets;
        context.totalAssets = totalAssets;
        return _maxWithdrawByOtherVaultMaxProportionality(context, 0);
    }

    function exposed_vaultAssetsDeltaToHitProportionality(
        uint16 proportionalityLimit,
        uint256 vaultAssets,
        uint256 totalAssets
    )
        external
        pure
        returns (int256)
    {
        return _vaultAssetsDeltaToHitProportionality(proportionalityLimit, vaultAssets, totalAssets);
    }

    function exposed_totalAssetsDeltaToHitProportionality(
        uint16 proportionalityLimit,
        uint256 vaultAssets,
        uint256 totalAssets
    )
        external
        pure
        returns (int256)
    {
        return _totalAssetsDeltaToHitProportionality(proportionalityLimit, vaultAssets, totalAssets);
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

    function workaround_setProtocolFee(uint256 fee) external {
        protocolFee = fee;
    }
}
