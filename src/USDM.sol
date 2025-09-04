// SPDX-License-Identifier: AGPL-3.0-or-later
pragma solidity 0.8.29;

import { ERC20 } from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import { Ownable2Step, Ownable } from "@openzeppelin/contracts/access/Ownable2Step.sol";

import { IUSDM } from "./interfaces/IUSDM.sol";

/**
 * @title USDM Stablecoin
 * @notice A synthetic asset backed by multiple stablecoin vaults, serving as the Share contract
 * in the ERC7575 Multi-asset vault standard.
 * @dev This contract implements controlled minting and burning capabilities with owner-based
 * access control. It acts as a central token representing claims against a diversified
 * basket of stablecoin assets managed by various vault strategies.
 *
 * Key Features:
 * - ERC20 compliance for standard token operations
 * - Controlled minting and burning functionality with owner access control
 * - Two-step ownership transfer for secure administrative control
 */
contract USDM is Ownable2Step, ERC20, IUSDM {

    /**
     * @notice Error thrown when attempting to renounce ownership.
     * @dev USDM intentionally disables ownership renunciation to ensure the contract
     * always has an owner for mint/burn access control.
     */
    error RenounceOwnershipDisabled();

    /**
     * @notice Initializes the USDM token with metadata and sets the initial owner.
     * @dev The initial owner address becomes the owner with mint/burn privileges.
     * @param initialOwner Initial owner address
     */
    constructor(address initialOwner) Ownable(initialOwner) ERC20("USDM Stablecoin", "USDM") {}

    /**
     * @notice Mints new USDM tokens to the specified address, increasing total supply.
     * @dev Only callable by the owner. Increases both total supply and recipient balance.
     *
     * Requirements:
     * - Caller must be the owner
     * - `to` cannot be the zero address
     *
     * Emits:
     * - {Mint} event with recipient and amount
     * - {Transfer} event from zero address to recipient
     *
     * @param to Address to receive the newly minted tokens
     * @param amount Amount of tokens to mint
     * 
     * @custom:security Owner-only access prevents unauthorized inflation
     */
    function mint(address to, uint256 amount) external onlyOwner {
        _mint(to, amount);
        emit Mint(to, amount);
    }

    /**
     * @notice Burns tokens from the specified address, decreasing total supply.
     * @dev Only callable by the owner. Decreases both total supply and target balance.
     *
     * Requirements:
     * - Caller must be the owner
     * - `from` cannot be the zero address
     * - `from` must have sufficient balance
     *
     * Emits:
     * - {Burn} event with source address and amount
     * - {Transfer} event from source address to zero address
     *
     * @param from Address to burn tokens from
     * @param amount Amount of tokens to burn
     *
     * @custom:security Owner-only access prevents unauthorized deflation
     */
    function burn(address from, uint256 amount) external onlyOwner {
        _burn(from, amount);
        emit Burn(from, amount);
    }

    /**
     * @notice Renouncing ownership is intentionally disabled for USDM.
     * @dev This function always reverts to ensure the contract always has an owner
     * for mint/burn access control. This prevents accidental or malicious loss
     * of administrative control.
     *
     * @custom:security Always reverts to maintain ownership integrity
     */
    function renounceOwnership() public pure override {
        revert IUSDM.RenounceOwnershipDisabled();
    }

}
