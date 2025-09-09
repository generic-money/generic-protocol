// SPDX-License-Identifier: BUSL-1.1
pragma solidity 0.8.29;

import { ControlledERC7575Vault, SafeERC20, IERC20, IController } from "./ControlledERC7575Vault.sol";
import { IYearnTokenizedStrategy } from "./interfaces/IYearnTokenizedStrategy.sol";

contract SingleStrategyVault is ControlledERC7575Vault {
    IYearnTokenizedStrategy private immutable _strategy;
    address private immutable _manager;

    uint256 public autoAllocationThreshold;

    event Allocate(address strategy, uint256 assets);
    event Deallocate(address strategy, uint256 assets);

    error ZeroStrategy();
    error CallerNotManager();

    constructor(
        IERC20 asset_,
        IController controller_,
        IYearnTokenizedStrategy strategy_,
        address manager_
    )
        ControlledERC7575Vault(asset_, controller_)
    {
        require(address(strategy_) != address(0), ZeroStrategy());

        _strategy = strategy_;
        _manager = manager_;

        SafeERC20.forceApprove(_asset, address(_strategy), type(uint256).max);
    }

    // View Functions
    function strategy() external view returns (address) {
        return address(_strategy);
    }

    function manager() external view returns (address) {
        return _manager;
    }

    // Asset Management
    function allocate(uint256 assets) external returns (uint256 shares) {
        require(msg.sender == _manager, CallerNotManager());
        return _allocate(assets);
    }

    function deallocate(uint256 assets) external returns (uint256 shares) {
        require(msg.sender == _manager, CallerNotManager());
        return _deallocate(assets);
    }

    function setAutoAllocationThreshold(uint256 threshold) external {
        require(msg.sender == _manager, CallerNotManager());
        autoAllocationThreshold = threshold;
    }

    // Private Functions
    function _allocate(uint256 assets) private returns (uint256 shares) {
        shares = _strategy.deposit(assets, address(this));
        emit Allocate(address(_strategy), assets);
    }

    function _deallocate(uint256 assets) private returns (uint256 shares) {
        shares = _strategy.withdraw(assets, address(this), address(this));
        emit Deallocate(address(_strategy), assets);
    }

    // Virtual Functions
    function _additionalOwnedAssets() internal view override returns (uint256) {
        return _strategy.convertToAssets(_strategy.balanceOf(address(this)));
    }

    function _additionalAvailableAssets() internal view override returns (uint256) {
        return _strategy.maxWithdraw(address(this));
    }

    function _beforeWithdraw(uint256 assets) internal override {
        uint256 unallocated = _asset.balanceOf(address(this));
        if (assets > unallocated) {
            _deallocate(assets - unallocated);
        }
    }

    function _afterDeposit(uint256 assets) internal override {
        if (assets >= autoAllocationThreshold) {
            _allocate(assets);
        }
    }
}
