// SPDX-License-Identifier: BUSL-1.1
pragma solidity 0.8.29;

import { Math } from "@openzeppelin/contracts/utils/math/Math.sol";

import { BaseController } from "./BaseController.sol";
import { VaultManager } from "./VaultManager.sol";
import { IControlledVault } from "../interfaces/IControlledVault.sol";

abstract contract AccountingLogic is BaseController, VaultManager {
    using Math for uint256;

    uint256 public constant SHARE_MINT_PRICE = 1 * 10 ** NORMALIZED_PRICE_DECIMALS;
    uint256 public constant ASSET_DEPOSIT_MAX_PRICE = 1 * 10 ** NORMALIZED_PRICE_DECIMALS;
    uint256 public constant ASSET_REDEMPTION_MIN_PRICE = 1 * 10 ** NORMALIZED_PRICE_DECIMALS;

    function backingAssetsValue() public view returns (uint256 totalValue) {
        address[] memory _vaults = vaults();
        for (uint256 i; i < _vaults.length; ++i) {
            uint256 assetPrice = getAssetPrice(IControlledVault(_vaults[i]).asset());
            uint256 vaultAssets = IControlledVault(_vaults[i]).totalNormalizedAssets();
            totalValue += vaultAssets.mulDiv(assetPrice, 10 ** NORMALIZED_PRICE_DECIMALS);
        }
    }

    function assetDepositPrice(address asset) public view returns (uint256) {
        return getAssetPrice(asset).min(ASSET_DEPOSIT_MAX_PRICE);
    }

    function assetRedemptionPrice(address asset) public view returns (uint256) {
        return getAssetPrice(asset).max(ASSET_REDEMPTION_MIN_PRICE);
    }

    function shareDepositPrice() public pure returns (uint256) {
        return SHARE_MINT_PRICE;
    }

    function shareRedemptionPrice() public view returns (uint256) {
        return _shareRedemptionPrice(backingAssetsValue(), _share.totalSupply());
    }

    function _convertToShares(
        uint256 normalizedAssets,
        uint256 assetPrice,
        uint256 sharePrice,
        Math.Rounding rounding
    )
        internal
        pure
        returns (uint256)
    {
        return normalizedAssets.mulDiv(assetPrice, sharePrice, rounding);
    }

    function _convertToAssets(
        uint256 shares,
        uint256 assetPrice,
        uint256 sharePrice,
        Math.Rounding rounding
    )
        internal
        pure
        returns (uint256)
    {
        return shares.mulDiv(sharePrice, assetPrice, rounding);
    }

    function _shareRedemptionPrice(uint256 backingValue, uint256 shareTotalSupply) internal pure returns (uint256) {
        if (backingValue >= shareTotalSupply) return SHARE_MINT_PRICE;
        return backingValue.mulDiv(10 ** NORMALIZED_PRICE_DECIMALS, shareTotalSupply);
    }
}
