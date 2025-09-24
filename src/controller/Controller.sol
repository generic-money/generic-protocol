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
import { IController } from "../interfaces/IController.sol";
import { IMetaShare } from "../interfaces/IMetaShare.sol";

contract Controller is
    IController,
    PriceFeedManager,
    VaultManager,
    FeeManager,
    PeripheryManager,
    RebalancingManager,
    AccountingLogic,
    VaultLimitsLogic,
    YieldManager
{
    using Math for uint256;

    error Controller_ZeroAdmin();
    error Controller_ZeroShare();
    error Controller_DepositExceedsMax();
    error Controller_MintExceedsMax();
    error Controller_WithdrawExceedsMax();
    error Controller_RedeemExceedsMax();
    error Controller_CallerNotVault();
    error Controller_CallerNotMainVault();

    modifier onlyVault() {
        require(isVault(msg.sender), Controller_CallerNotVault());
        _;
    }

    modifier onlyMainVault() {
        require(isVault(msg.sender), Controller_CallerNotVault());
        require(_vaultFor[_vaultAsset(msg.sender)] == msg.sender, Controller_CallerNotMainVault());
        _;
    }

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

    // ========================================
    // ERC4626 MAX FUNCTIONS
    // ========================================

    function maxDeposit(address /* receiver */ ) public view onlyMainVault returns (uint256) {
        address vault = msg.sender;
        return _maxDepositLimit(_vaultsOverview(false), vault);
    }

    function maxMint(address /* receiver */ ) public view onlyMainVault returns (uint256) {
        address vault = msg.sender;
        uint256 maxAssets = _maxDepositLimit(_vaultsOverview(false), vault);
        if (maxAssets == type(uint256).max) return maxAssets;

        return _convertToShares({
            normalizedAssets: maxAssets,
            assetPrice: assetDepositPrice(_vaultAsset(vault)),
            sharePrice: shareDepositPrice(),
            rounding: Math.Rounding.Floor
        });
    }

    function maxWithdraw(address owner, uint256 availableAssets) public view onlyVault returns (uint256) {
        address vault = msg.sender;
        uint256 maxAssets = _maxWithdrawLimit(_vaultsOverview(false), vault).min(availableAssets);
        uint256 ownedAssets = _convertToAssets({
            shares: _share.balanceOf(owner),
            assetPrice: assetRedemptionPrice(_vaultAsset(vault)),
            sharePrice: shareRedemptionPrice(),
            rounding: Math.Rounding.Floor
        });
        return ownedAssets.min(maxAssets);
    }

    function maxRedeem(address owner, uint256 availableAssets) public view onlyVault returns (uint256) {
        address vault = msg.sender;
        uint256 maxAssets = _maxWithdrawLimit(_vaultsOverview(false), vault).min(availableAssets);
        uint256 maxShares = _convertToShares({
            normalizedAssets: maxAssets,
            assetPrice: assetRedemptionPrice(_vaultAsset(vault)),
            sharePrice: shareRedemptionPrice(),
            rounding: Math.Rounding.Floor
        });
        return _share.balanceOf(owner).min(maxShares);
    }

    // ========================================
    // ERC4626 PREVIEW FUNCTIONS
    // ========================================

    function previewDeposit(uint256 normalizedAssets) public view onlyMainVault returns (uint256 shares) {
        return _convertToShares({
            normalizedAssets: normalizedAssets,
            assetPrice: assetDepositPrice(_vaultAsset(msg.sender)),
            sharePrice: shareDepositPrice(),
            rounding: Math.Rounding.Floor
        });
    }

    function previewMint(uint256 shares) public view onlyMainVault returns (uint256 normalizedAssets) {
        return _convertToAssets({
            shares: shares,
            assetPrice: assetDepositPrice(_vaultAsset(msg.sender)),
            sharePrice: shareDepositPrice(),
            rounding: Math.Rounding.Ceil
        });
    }

    function previewWithdraw(uint256 normalizedAssets) public view onlyVault returns (uint256 shares) {
        return _convertToShares({
            normalizedAssets: normalizedAssets,
            assetPrice: assetRedemptionPrice(_vaultAsset(msg.sender)),
            sharePrice: shareRedemptionPrice(),
            rounding: Math.Rounding.Ceil
        });
    }

    function previewRedeem(uint256 shares) public view onlyVault returns (uint256 normalizedAssets) {
        return _convertToAssets({
            shares: shares,
            assetPrice: assetRedemptionPrice(_vaultAsset(msg.sender)),
            sharePrice: shareRedemptionPrice(),
            rounding: Math.Rounding.Floor
        });
    }

    // ========================================
    // ERC4626 FUNCTIONS
    // ========================================

    function deposit(uint256 normalizedAssets, address receiver) public onlyMainVault returns (uint256 shares) {
        address vault = msg.sender;
        VaultsOverview memory overview = _vaultsOverview({ calculateTotalValue: false });

        require(normalizedAssets <= _maxDepositLimit(overview, vault), Controller_DepositExceedsMax());
        shares = _convertToShares({
            normalizedAssets: normalizedAssets,
            assetPrice: assetDepositPrice(_vaultAsset(vault)),
            sharePrice: shareDepositPrice(),
            rounding: Math.Rounding.Floor
        });

        _share.mint(receiver, shares);
    }

    function mint(uint256 shares, address receiver) public onlyMainVault returns (uint256 normalizedAssets) {
        address vault = msg.sender;
        VaultsOverview memory overview = _vaultsOverview({ calculateTotalValue: false });

        normalizedAssets = _convertToAssets({
            shares: shares,
            assetPrice: assetDepositPrice(_vaultAsset(vault)),
            sharePrice: shareDepositPrice(),
            rounding: Math.Rounding.Ceil
        });
        require(normalizedAssets <= _maxDepositLimit(overview, vault), Controller_MintExceedsMax());

        _share.mint(receiver, shares);
    }

    function withdraw(
        uint256 normalizedAssets,
        address spender,
        address owner
    )
        public
        onlyVault
        returns (uint256 shares)
    {
        address vault = msg.sender;
        VaultsOverview memory overview = _vaultsOverview({ calculateTotalValue: true });

        require(normalizedAssets <= _maxWithdrawLimit(overview, vault), Controller_WithdrawExceedsMax());
        shares = _convertToShares({
            normalizedAssets: normalizedAssets,
            assetPrice: assetRedemptionPrice(_vaultAsset(vault)),
            sharePrice: _shareRedemptionPrice(overview.totalValue),
            rounding: Math.Rounding.Ceil
        });
        require(shares <= _share.balanceOf(owner), Controller_WithdrawExceedsMax());

        _share.burn(owner, spender, shares);
    }

    function redeem(
        uint256 shares,
        address spender,
        address owner
    )
        public
        onlyVault
        returns (uint256 normalizedAssets)
    {
        address vault = msg.sender;
        VaultsOverview memory overview = _vaultsOverview({ calculateTotalValue: true });

        require(shares <= _share.balanceOf(owner), Controller_RedeemExceedsMax());
        normalizedAssets = _convertToAssets({
            shares: shares,
            assetPrice: assetRedemptionPrice(_vaultAsset(vault)),
            sharePrice: _shareRedemptionPrice(overview.totalValue),
            rounding: Math.Rounding.Floor
        });
        require(normalizedAssets <= _maxWithdrawLimit(overview, vault), Controller_RedeemExceedsMax());

        _share.burn(owner, spender, shares);
    }
}
