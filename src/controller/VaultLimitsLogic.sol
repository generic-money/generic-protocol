// SPDX-License-Identifier: BUSL-1.1
pragma solidity 0.8.29;

import { Math } from "@openzeppelin/contracts/utils/math/Math.sol";

import { BaseController } from "./BaseController.sol";
import { VaultManager } from "./VaultManager.sol";
import { IControlledVault } from "../interfaces/IControlledVault.sol";

abstract contract VaultLimitsLogic is BaseController, VaultManager {
    using Math for uint256;

    struct Context {
        address[] vaults;
        uint256[] assets;
        VaultSettings[] settings;
        uint256 totalAssets;
    }

    function _vaultLimitsContext() internal view returns (Context memory context) {
        context.vaults = vaults();
        context.assets = new uint256[](context.vaults.length);
        context.settings = new VaultSettings[](context.vaults.length);
        for (uint256 i; i < context.vaults.length; ++i) {
            context.assets[i] = IControlledVault(context.vaults[i]).totalNormalizedAssets();
            context.settings[i] = vaultSettings[context.vaults[i]];
            context.totalAssets += context.assets[i];
        }
    }

    function _maxDepositLimit(Context memory context, address vault) internal pure returns (uint256 max) {
        max = type(uint256).max;
        bool found;
        for (uint256 i; i < context.vaults.length; ++i) {
            if (context.vaults[i] == vault) {
                found = true;
                // this vault: max capacity check
                max = max.min(_maxDepositByThisVaultMaxCapacity(context, i));
                // this vault: max proportionality checks
                max = max.min(_maxDepositByThisVaultMaxProportionality(context, i));
            } else {
                // other vault: min proportionality check
                max = max.min(_maxDepositByOtherVaultMinProportionality(context, i));
            }
        }
        assert(found);
    }

    function _maxWithdrawLimit(Context memory context, address vault) internal pure returns (uint256 max) {
        max = type(uint256).max;
        bool found;
        for (uint256 i; i < context.vaults.length; ++i) {
            if (context.vaults[i] == vault) {
                found = true;
                // this vault: min proportionality check
                max = max.min(_maxWithdrawByThisVaultMinProportionality(context, i));
            } else {
                // other vault: max proportionality check
                max = max.min(_maxWithdrawByOtherVaultMaxProportionality(context, i));
            }
        }
        assert(found);
    }

    // ========================================
    // HELPERS
    // ========================================

    function _maxDepositByThisVaultMaxCapacity(
        Context memory context,
        uint256 vaultIndex
    )
        internal
        pure
        returns (uint256)
    {
        uint224 maxCapacity = context.settings[vaultIndex].maxCapacity;
        uint256 vaultAssets = context.assets[vaultIndex];

        if (maxCapacity == 0) return type(uint256).max;
        return maxCapacity <= vaultAssets ? 0 : maxCapacity - vaultAssets;
    }

    function _maxDepositByThisVaultMaxProportionality(
        Context memory context,
        uint256 vaultIndex
    )
        internal
        pure
        returns (uint256)
    {
        uint16 maxProportionality = context.settings[vaultIndex].maxProportionality;
        uint256 vaultAssets = context.assets[vaultIndex];
        uint256 totalAssets = context.totalAssets;

        // Note: order of these checks is important
        if (maxProportionality == MAX_BPS) return type(uint256).max;
        if (maxProportionality == 0) return 0;
        if (totalAssets == 0) return 0;
        if (vaultAssets == totalAssets) return 0;
        int256 change = _thisVaultChangeTo(maxProportionality, vaultAssets, totalAssets);
        return change > 0 ? uint256(change) : 0;
    }

    function _maxDepositByOtherVaultMinProportionality(
        Context memory context,
        uint256 vaultIndex
    )
        internal
        pure
        returns (uint256)
    {
        uint16 minProportionality = context.settings[vaultIndex].minProportionality;
        uint256 vaultAssets = context.assets[vaultIndex];
        uint256 totalAssets = context.totalAssets;

        // Note: order of these checks is important
        if (minProportionality == 0) return type(uint256).max;
        if (minProportionality == MAX_BPS) return 0;
        if (vaultAssets == 0) return 0;
        int256 change = _otherVaultChangeTo(minProportionality, vaultAssets, totalAssets);
        return change > 0 ? uint256(change) : 0;
    }

    function _maxWithdrawByThisVaultMinProportionality(
        Context memory context,
        uint256 vaultIndex
    )
        internal
        pure
        returns (uint256)
    {
        uint16 minProportionality = context.settings[vaultIndex].minProportionality;
        uint256 vaultAssets = context.assets[vaultIndex];
        uint256 totalAssets = context.totalAssets;

        // Note: order of these checks is important
        if (vaultAssets == 0) return 0;
        if (minProportionality == 0) return vaultAssets;
        if (minProportionality == MAX_BPS) return vaultAssets == totalAssets ? vaultAssets : 0;
        if (vaultAssets == totalAssets) return vaultAssets;
        int256 change = _thisVaultChangeTo(minProportionality, vaultAssets, totalAssets);
        return change < 0 ? uint256(-change) : 0;
    }

    function _maxWithdrawByOtherVaultMaxProportionality(
        Context memory context,
        uint256 vaultIndex
    )
        internal
        pure
        returns (uint256)
    {
        uint16 maxProportionality = context.settings[vaultIndex].maxProportionality;
        uint256 vaultAssets = context.assets[vaultIndex];
        uint256 totalAssets = context.totalAssets;

        // Note: order of these checks is important
        if (vaultAssets == 0) return totalAssets;
        if (maxProportionality == MAX_BPS) return totalAssets - vaultAssets;
        if (maxProportionality == 0) return 0;
        int256 change = _otherVaultChangeTo(maxProportionality, vaultAssets, totalAssets);
        return change < 0 ? uint256(-change) : 0;
    }

    function _thisVaultChangeTo(
        uint16 proportionalityLimit,
        uint256 vaultAssets,
        uint256 totalAssets
    )
        internal
        pure
        returns (int256)
    {
        assert(0 < proportionalityLimit && proportionalityLimit < MAX_BPS);
        assert(totalAssets > 0 && vaultAssets < totalAssets);
        return int256(totalAssets.mulDiv(proportionalityLimit, MAX_BPS - proportionalityLimit))
            - int256(vaultAssets.mulDiv(MAX_BPS, MAX_BPS - proportionalityLimit));
    }

    function _otherVaultChangeTo(
        uint16 proportionalityLimit,
        uint256 vaultAssets,
        uint256 totalAssets
    )
        internal
        pure
        returns (int256)
    {
        assert(0 < proportionalityLimit && proportionalityLimit < MAX_BPS);
        assert(vaultAssets > 0 && vaultAssets <= totalAssets);
        return int256(vaultAssets.mulDiv(MAX_BPS, proportionalityLimit)) - int256(totalAssets);
    }
}
