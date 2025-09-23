// SPDX-License-Identifier: AGPL-3.0-or-later
pragma solidity 0.8.29;

import { ERC20, IERC20 } from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import { Ownable2Step, Ownable } from "@openzeppelin/contracts/access/Ownable2Step.sol";
import { IERC165 } from "@openzeppelin/contracts/utils/introspection/IERC165.sol";

import { IMetaShare, IERC7575Share } from "../interfaces/IMetaShare.sol";
import { IController } from "../interfaces/IController.sol";

/**
 * @title MetaShare Token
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
contract MetaShare is Ownable2Step, ERC20, IMetaShare {
    /**
     * @notice Error thrown when attempting to renounce ownership.
     * @dev MetaShare intentionally disables ownership renunciation to ensure the contract
     * always has an owner for mint/burn access control.
     */
    error RenounceOwnershipDisabled();

    /**
     * @notice Initializes the MetaShare token with metadata and sets the owner.
     * @dev The owner address gets mint/burn privileges.
     * @param controller Address to be set as the owner
     */
    constructor(address controller, string memory name, string memory symbol) Ownable(controller) ERC20(name, symbol) { }

    /**
     * @notice Mints new MetaShare tokens to the specified address, increasing total supply.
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
     * - If `from` is different from `spender`, `spender` must have allowance for `from`'s tokens
     *
     * Emits:
     * - {Burn} event with source address and amount
     * - {Transfer} event from source address to zero address
     *
     * @param from Address to burn tokens from
     * @param spender Address initiating the burn (for allowance checks if different from `from`)
     * @param amount Amount of tokens to burn
     *
     * @custom:security Owner-only access prevents unauthorized deflation
     */
    function burn(address from, address spender, uint256 amount) external onlyOwner {
        _burn(from, amount);
        if (from != spender) _spendAllowance(from, spender, amount);
        emit Burn(from, amount);
    }

    /**
     * @notice Renouncing ownership is intentionally disabled for MetaShare.
     * @dev This function always reverts to ensure the contract always has an owner
     * for mint/burn access control. This prevents accidental or malicious loss
     * of administrative control.
     *
     * @custom:security Always reverts to maintain ownership integrity
     */
    function renounceOwnership() public pure override {
        revert RenounceOwnershipDisabled();
    }

    /**
     * @notice Returns the address of the Vault for the given asset.
     * @dev Vault changes do not emit VaultChange event as this is handled by the Controller.
     * @param asset The address of the asset.
     * @return The address of the associated Vault.
     */
    function vault(address asset) external view returns (address) {
        return IController(owner()).vaultFor(asset);
    }

    /**
     * @notice Checks if the contract supports a specific interface.
     * @dev Returns true for IERC165, IERC20, and IERC7575Share interfaces.
     * @param interfaceId The interface identifier to check
     * @return True if the interface is supported, false otherwise
     */
    function supportsInterface(bytes4 interfaceId) external pure returns (bool) {
        return interfaceId == type(IERC165).interfaceId || interfaceId == type(IERC20).interfaceId
            || interfaceId == type(IERC7575Share).interfaceId;
    }
}
