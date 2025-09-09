// SPDX-License-Identifier: BUSL-1.1
pragma solidity >=0.8.0;

import { IERC4626 } from "@openzeppelin/contracts/interfaces/IERC4626.sol";

/**
 * @title IYearnTokenizedStrategy
 * @notice Interface for Yearn Tokenized Strategy vaults that extends ERC4626 functionality
 * @dev This interface is used by vaults to communicate with managed strategies that implement
 *      Yearn's tokenized strategy pattern. It provides additional withdrawal and redemption
 *      functions that support maximum acceptable loss parameters for handling slippage and
 *      potential losses during strategy operations.
 */
interface IYearnTokenizedStrategy is IERC4626 {
    /**
     * @notice Withdraws a specific amount of underlying assets from the vault
     * @dev This function extends the standard ERC4626 withdraw function by adding a maxLoss parameter
     * to handle potential losses during withdrawal operations. The function will revert if the
     * actual loss exceeds the specified maximum acceptable loss.
     * @param assets The amount of underlying assets to withdraw
     * @param receiver The address that will receive the withdrawn assets
     * @param owner The address of the share owner authorizing the withdrawal
     * @param maxLoss The maximum acceptable loss in basis points (e.g., 100 = 1%)
     * @return shares The amount of shares burned for the withdrawal
     */
    function withdraw(
        uint256 assets,
        address receiver,
        address owner,
        uint256 maxLoss
    )
        external
        returns (uint256 shares);

    /**
     * @notice Redeems a specific amount of shares for underlying assets
     * @dev This function extends the standard ERC4626 redeem function by adding a maxLoss parameter
     * to handle potential losses during redemption operations. The function will revert if the
     * actual loss exceeds the specified maximum acceptable loss.
     * @param shares The amount of shares to redeem
     * @param receiver The address that will receive the redeemed assets
     * @param owner The address of the share owner authorizing the redemption
     * @param maxLoss The maximum acceptable loss in basis points (e.g., 100 = 1%)
     * @return The amount of underlying assets received for the redemption
     */
    function redeem(uint256 shares, address receiver, address owner, uint256 maxLoss) external returns (uint256);
}
