// SPDX-License-Identifier: BUSL-1.1
pragma solidity 0.8.29;

import { IERC20 } from "@openzeppelin/contracts/interfaces/IERC20.sol";
import { SafeERC20 } from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";

import { IControlledVault } from "./interfaces/IControlledVault.sol";
import { IController } from "./interfaces/IController.sol";
import { IERC7575Vault } from "./interfaces/IERC7575Vault.sol";
import { tryGetAssetDecimals } from "./utils/tryGetAssetDecimals.sol";

contract ControlledERC7575Vault is IERC7575Vault, IControlledVault {
    using SafeERC20 for IERC20;

    uint8 public constant NORMALIZED_ASSET_DECIMALS = 18;

    IERC20 internal immutable _asset;
    IController internal immutable _controller;
    uint8 internal immutable _decimalsOffset;

    error ZeroAsset();
    error ZeroController();
    error AssetDecimalsTooHigh();

    constructor(IERC20 asset_, IController controller_) {
        require(address(asset_) != address(0), ZeroAsset());
        require(address(controller_) != address(0), ZeroController());

        _asset = asset_;
        _controller = controller_;

        (bool success, uint8 assetDecimals) = tryGetAssetDecimals(asset_);
        if (success) {
            require(assetDecimals <= NORMALIZED_ASSET_DECIMALS, AssetDecimalsTooHigh());
            _decimalsOffset = NORMALIZED_ASSET_DECIMALS - assetDecimals;
        }
    }

    // View Functions
    function share() external view returns (address) {
        return _controller.usdm();
    }

    function asset() external view returns (address) {
        return address(_asset);
    }

    function totalAssets() public view returns (uint256) {
        return _asset.balanceOf(address(this)) + _additionalOwnedAssets();
    }

    function controller() external view returns (address) {
        return address(_controller);
    }

    function totalNormalizedAssets() external view returns (uint256) {
        return _upscaleDecimals(totalAssets());
    }

    // Conversion Functions
    function convertToShares(uint256 assets) external view returns (uint256) {
        return _upscaleDecimals(assets);
    }

    function convertToAssets(uint256 shares) external view returns (uint256) {
        return _downscaleDecimals(shares);
    }

    // ERC7575Vault Operations
    function deposit(uint256 assets, address receiver) external returns (uint256 shares) {
        shares = _controller.deposit(address(this), _upscaleDecimals(assets), receiver);
        _deposit(receiver, assets, shares);
    }

    function mint(uint256 shares, address receiver) external returns (uint256 assets) {
        assets = _downscaleDecimals(_controller.mint(address(this), shares, receiver));
        _deposit(receiver, assets, shares);
    }

    function withdraw(uint256 assets, address receiver, address owner) external returns (uint256 shares) {
        shares = _controller.withdraw(address(this), _upscaleDecimals(assets), receiver, owner);
        _withdraw(receiver, owner, assets, shares);
    }

    function redeem(uint256 shares, address receiver, address owner) external returns (uint256 assets) {
        assets = _downscaleDecimals(_controller.redeem(address(this), shares, receiver, owner));
        _withdraw(receiver, owner, assets, shares);
    }

    // Preview Functions
    function previewDeposit(uint256 assets) external view returns (uint256 shares) {
        return _controller.previewDeposit(address(this), _upscaleDecimals(assets));
    }

    function previewMint(uint256 shares) external view returns (uint256 assets) {
        return _downscaleDecimals(_controller.previewMint(address(this), shares));
    }

    function previewWithdraw(uint256 assets) external view returns (uint256 shares) {
        return _controller.previewWithdraw(address(this), _upscaleDecimals(assets));
    }

    function previewRedeem(uint256 shares) external view returns (uint256 assets) {
        return _downscaleDecimals(_controller.previewRedeem(address(this), shares));
    }

    // Limit Functions
    function maxDeposit(address receiver) external view returns (uint256 assets) {
        return _downscaleDecimals(_controller.maxDeposit(address(this), receiver));
    }

    function maxMint(address receiver) external view returns (uint256 shares) {
        return _controller.maxMint(address(this), receiver);
    }

    function maxWithdraw(address owner) external view returns (uint256 assets) {
        return _downscaleDecimals(_controller.maxWithdraw(address(this), owner, _upscaleDecimals(_availableAssets())));
    }

    function maxRedeem(address owner) external view returns (uint256 shares) {
        return _controller.maxRedeem(address(this), owner, _upscaleDecimals(_availableAssets()));
    }

    // Controller Functions
    function rebalanceWithdraw(uint256 normalizedAssets) external {
        require(msg.sender == address(_controller), CallerNotController());
        uint256 assets = _downscaleDecimals(normalizedAssets);
        _beforeWithdraw(assets);
        _asset.safeTransfer(address(_controller), assets);
        emit RebalanceWithdraw(assets);
    }

    // Private Functions
    function _deposit(address receiver, uint256 assets, uint256 shares) private {
        _asset.safeTransferFrom(msg.sender, address(this), assets);
        _afterDeposit(assets);
        emit Deposit(msg.sender, receiver, assets, shares);
    }

    function _withdraw(address receiver, address owner, uint256 assets, uint256 shares) private {
        _beforeWithdraw(assets);
        _asset.safeTransfer(receiver, assets);
        emit Withdraw(msg.sender, receiver, owner, assets, shares);
    }

    function _availableAssets() private view returns (uint256) {
        return _asset.balanceOf(address(this)) + _additionalAvailableAssets();
    }

    function _upscaleDecimals(uint256 value) private view returns (uint256) {
        return value * 10 ** _decimalsOffset;
    }

    function _downscaleDecimals(uint256 value) private view returns (uint256) {
        return value / 10 ** _decimalsOffset;
    }

    // Virtual Functions (to be overridden by child contracts)
    function _additionalOwnedAssets() internal view virtual returns (uint256) {
        return 0;
    }

    function _additionalAvailableAssets() internal view virtual returns (uint256) {
        return 0;
    }

    function _beforeWithdraw(uint256 assets) internal virtual { }

    function _afterDeposit(uint256 assets) internal virtual { }
}
