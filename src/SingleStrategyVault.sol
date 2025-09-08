// SPDX-License-Identifier: BUSL-1.1
pragma solidity 0.8.29;

import { ControlledERC7575Vault, SafeERC20, IERC20, IController } from "./ControlledERC7575Vault.sol";
import { IYearnTokenizedStrategy } from "./interfaces/IYearnTokenizedStrategy.sol";

contract SingleStrategyVault is ControlledERC7575Vault {
    IYearnTokenizedStrategy private immutable _strategy;
    address private immutable _manager;

    event Allocate(address strategy, uint256 assets);
    event Unallocate(address strategy, uint256 assets);

    error CallerNotManager();

    constructor(
        IERC20 asset_,
        IController controller_,
        IYearnTokenizedStrategy strategy_,
        address manager_
    ) ControlledERC7575Vault(asset_, controller_) {
        _strategy = strategy_;
        _manager = manager_;

        SafeERC20.forceApprove(_asset, address(_strategy), type(uint256).max);
    }

    // Asset Management
    function allocate(uint256 assets) external {
        require(msg.sender == _manager, CallerNotManager());
        _deposit(assets);
    }

    function unallocate(uint256 assets) external {
        require(msg.sender == _manager, CallerNotManager());
        _withdraw(assets);
    }

    // Private Functions
    function _deposit(uint256 assets) private {
        _strategy.deposit(assets, address(this));
        emit Allocate(address(_strategy), assets);
    }

    function _withdraw(uint256 assets) private {
        _strategy.withdraw(assets, address(this), address(this));
        emit Unallocate(address(_strategy), assets);
    }

    // Virtual Functions
    function _totalAssets() override internal virtual view returns (uint256) {
        return super._totalAssets() + _strategy.convertToAssets(_strategy.balanceOf(address(this)));
    }

    function _availableAssets() override internal virtual view returns (uint256) {
        return super._availableAssets() + _strategy.maxWithdraw(address(this));
    }

    function _beforeWithdraw(uint256 assets) override internal virtual {
        uint256 unallocated = _asset.balanceOf(address(this));
        if (assets > unallocated) {
            _withdraw(assets - unallocated);
        }
    }

    function _afterDeposit(uint256 assets) override internal virtual {
        // todo: allocated only if above threshold
        _deposit(assets);
    }
}
