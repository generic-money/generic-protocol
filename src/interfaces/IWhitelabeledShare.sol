// SPDX-License-Identifier: BUSL-1.1
pragma solidity >=0.8.0;

/**
 * @title IWhitelabeledShare
 * @notice Interface for whitelabeled share tokens that wrap underlying vault shares
 * @dev This interface defines the core functionality for wrapping and unwrapping share tokens
 * within the Generic Protocol ecosystem.
 */
interface IWhitelabeledShare {
    /**
     * @notice Emitted when underlying share tokens are wrapped into whitelabeled tokens
     * @param caller The address that initiated the wrap transaction and provided the underlying tokens
     * @param owner The address that received the newly minted whitelabeled tokens
     * @param amount The quantity of tokens wrapped (same amount of underlying tokens consumed and whitelabeled tokens
     * minted)
     */
    event Wrapped(address indexed caller, address indexed owner, uint256 amount);
    /**
     * @notice Emitted when whitelabeled tokens are unwrapped back to underlying share tokens
     * @param owner The address that owned the whitelabeled tokens during the unwrap and received the underlying tokens
     * @param amount The quantity of tokens unwrapped (same amount of whitelabeled tokens burned and underlying tokens
     * released)
     */
    event Unwrapped(address indexed owner, uint256 amount);

    /**
     * @notice Wraps underlying share tokens into whitelabeled tokens for a specified owner
     * @dev Transfers `amount` of underlying share tokens from the caller to this contract
     * and mints an equivalent amount of whitelabeled tokens to the `owner` address.
     * This maintains 1:1 parity between underlying shares and whitelabeled tokens.
     * @param owner The address that will receive the minted whitelabeled tokens
     * @param amount The amount of underlying share tokens to wrap and whitelabeled tokens to mint
     *
     * Requirements:
     * - Caller must have approved this contract to spend `amount` of underlying share tokens
     * - `amount` must be greater than 0
     * - `owner` must be a valid address (not zero address)
     */
    function wrap(address owner, uint256 amount) external;

    /**
     * @notice Unwraps whitelabeled tokens back to underlying share tokens
     * @dev Burns `amount` of whitelabeled tokens from the caller's balance
     * and transfers an equivalent amount of underlying share tokens to the caller.
     * This maintains the 1:1 parity in reverse direction.
     * @param amount The amount of whitelabeled tokens to burn and share tokens to receive
     *
     * Requirements:
     * - Caller must own at least `amount` of whitelabeled tokens
     * - `amount` must be greater than 0
     */
    function unwrap(uint256 amount) external;

    /**
     * @notice Returns the address of the underlying share token that this contract wraps
     * @dev This is the ERC20 token address of the vault shares that back the whitelabeled tokens.
     * The underlying token typically represents claims on protocol vault positions and
     * may accrue yield over time through vault strategy operations.
     * @return The contract address of the underlying share token
     */
    function shareToken() external view returns (address);
}
