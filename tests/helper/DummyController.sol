// SPDX-License-Identifier: UNLICENSED
pragma solidity 0.8.29;

import { IController } from "../../src/interfaces/IController.sol";

/**
 * @title Fixed Rate Controller
 * @dev A simple controller implementation that maintains a constant 1:1 exchange ratio
 * @notice This controller always returns a fixed ratio of 1:1 regardless of market conditions
 * or input parameters, providing predictable and stable rate calculations for testing purposes
 */
contract DummyController is IController {
    function vault(address asset) external view returns (address) {
        return address(0);
    }

    function usdm() external view returns (address) {
        return address(0);
    }

    function deposit(address vault, uint256 assets, address receiver) external returns (uint256 shares) {
        return assets;
    }

    function mint(address vault, uint256 shares, address receiver) external returns (uint256 assets) {
        return shares;
    }

    function withdraw(
        address vault,
        uint256 assets,
        address receiver,
        address owner
    )
        external
        returns (uint256 shares)
    {
        return assets;
    }

    function redeem(address vault, uint256 shares, address receiver, address owner) external returns (uint256 assets) {
        return shares;
    }

    function previewDeposit(address vault, uint256 assets) external view returns (uint256 shares) {
        return assets;
    }

    function previewMint(address vault, uint256 shares) external view returns (uint256 assets) {
        return shares;
    }

    function previewWithdraw(address vault, uint256 assets) external view returns (uint256 shares) {
        return assets;
    }

    function previewRedeem(address vault, uint256 shares) external view returns (uint256 assets) {
        return shares;
    }

    function maxDeposit(address vault, address receiver) external view returns (uint256) {
        return type(uint256).max;
    }

    function maxMint(address vault, address receiver) external view returns (uint256) {
        return type(uint256).max;
    }

    function maxWithdraw(address vault, address owner, uint256 availableAssets) external view returns (uint256) {
        return availableAssets;
    }

    function maxRedeem(address vault, address owner, uint256 availableAssets) external view returns (uint256) {
        return availableAssets;
    }
}
