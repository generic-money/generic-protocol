# Interface Specification: IController

## 1. Overview

### Purpose
The IController interface defines the core functionality for asset-to-share conversion calculations and share token minting/burning operations. The Controller is called by vaults to perform conversion logic while the vaults themselves handle asset transfers.

### Key Features
- ERC4626-like operations with normalized asset handling
- Asset-to-share conversion calculations using dynamic pricing
- Share token minting and burning operations
- Vault capacity and limit management integration
- Price feed integration for conversion calculations

## 2. Interface Definition

```solidity
// SPDX-License-Identifier: BUSL-1.1
pragma solidity >=0.8.0;

/**
 * @title IController
 * @notice Interface for the Controller contract that handles conversion logic and share token operations
 * @dev This interface defines the core functionality for asset-to-share conversion calculations
 *      and share token minting/burning. The Controller is called by vaults to perform
 *      conversion logic while the vaults themselves handle asset transfers
 */
interface IController {
    /**
     * @notice Returns the address of the Vault for the given asset
     * @param asset The address of the asset
     * @return The address of the associated Vault
     */
    function vaultFor(address asset) external view returns (address);

    /**
     * @notice Returns the address of the share token contract
     * @return The address of the share token
     */
    function share() external view returns (address);

    /**
     * @notice Calculates shares to mint and mints share tokens based on deposited assets
     * @dev Called by vaults after they receive asset transfers. Handles conversion logic and share minting
     * @param normalizedAssets The amount of normalized assets that were deposited into the vault
     * @param receiver The address that will receive the minted shares
     * @return shares The amount of shares minted to the receiver
     */
    function deposit(uint256 normalizedAssets, address receiver) external returns (uint256 shares);

    /**
     * @notice Calculates required assets and mints specified shares to receiver
     * @dev Called by vaults to determine asset requirements and mint share tokens
     * @param shares The amount of shares to mint
     * @param receiver The address that will receive the minted shares
     * @return normalizedAssets The amount of normalized assets required from the vault for the minted shares
     */
    function mint(uint256 shares, address receiver) external returns (uint256 normalizedAssets);

    /**
     * @notice Calculates shares to burn and burns them for asset withdrawal
     * @dev Called by vaults before they transfer assets. Handles conversion logic and share burning
     * @param normalizedAssets The amount of normalized assets to be withdrawn by the vault
     * @param spender The address that is burning the shares
     * @param owner The address that owns the shares being burned
     * @return shares The amount of shares burned from the owner
     */
    function withdraw(uint256 normalizedAssets, address spender, address owner) external returns (uint256 shares);

    /**
     * @notice Burns specified shares and calculates equivalent asset amount
     * @dev Called by vaults to burn share tokens and determine asset transfer amounts
     * @param shares The amount of shares to burn
     * @param spender The address that is burning the shares
     * @param owner The address that owns the shares being burned
     * @return normalizedAssets The amount of normalized assets the vault should transfer to the receiver
     */
    function redeem(uint256 shares, address spender, address owner) external returns (uint256 normalizedAssets);

    /**
     * @notice Calculates the amount of shares that would be minted for a given asset amount
     * @param normalizedAssets The amount of normalized assets to calculate shares for
     * @return shares The amount of shares that would be minted
     */
    function previewDeposit(uint256 normalizedAssets) external view returns (uint256 shares);

    /**
     * @notice Calculates the amount of assets required to mint a specified amount of shares
     * @param shares The amount of shares to calculate asset requirements for
     * @return normalizedAssets The amount of normalized assets required to mint the specified shares
     */
    function previewMint(uint256 shares) external view returns (uint256 normalizedAssets);

    /**
     * @notice Calculates the amount of shares that would be burned for a given asset withdrawal
     * @param normalizedAssets The amount of normalized assets to calculate share burn for
     * @return shares The amount of shares that would be burned
     */
    function previewWithdraw(uint256 normalizedAssets) external view returns (uint256 shares);

    /**
     * @notice Calculates the amount of assets equivalent to burning specified shares
     * @param shares The amount of shares to calculate asset equivalent for
     * @return normalizedAssets The amount of normalized assets equivalent to the specified shares
     */
    function previewRedeem(uint256 shares) external view returns (uint256 normalizedAssets);

    /**
     * @notice Returns the maximum amount of assets that can be processed for share minting
     * @param receiver The address that would receive the minted shares
     * @return The maximum amount of normalized assets that can be converted to shares
     */
    function maxDeposit(address receiver) external view returns (uint256);

    /**
     * @notice Returns the maximum amount of shares that can be minted to the receiver
     * @param receiver The address that would receive the minted shares
     * @return The maximum amount of shares that can be minted
     */
    function maxMint(address receiver) external view returns (uint256);

    /**
     * @notice Returns the maximum amount of assets that can be processed for share burning
     * @param owner The address that owns the shares
     * @param availableAssets The amount of assets currently available in the vault
     * @return The maximum amount of normalized assets that can be withdrawn through share burning
     */
    function maxWithdraw(address owner, uint256 availableAssets) external view returns (uint256);

    /**
     * @notice Returns the maximum amount of shares that can be burned by the owner
     * @param owner The address that owns the shares
     * @param availableAssets The amount of assets currently available in the vault
     * @return The maximum amount of shares that can be redeemed
     */
    function maxRedeem(address owner, uint256 availableAssets) external view returns (uint256);
}
```

## 3. Function Groups

### Core ERC4626-like Operations
- `deposit()` - Mint shares for normalized asset deposits
- `mint()` - Mint specific share amounts, calculate required assets
- `withdraw()` - Burn shares for normalized asset withdrawals
- `redeem()` - Burn specific share amounts, calculate asset outputs

### Preview Functions
- `previewDeposit()` - Simulate deposit conversion
- `previewMint()` - Simulate mint conversion
- `previewWithdraw()` - Simulate withdrawal conversion
- `previewRedeem()` - Simulate redemption conversion

### Limit Functions
- `maxDeposit()` - Maximum assets that can be deposited
- `maxMint()` - Maximum shares that can be minted
- `maxWithdraw()` - Maximum assets that can be withdrawn
- `maxRedeem()` - Maximum shares that can be redeemed

### Informational Functions
- `vaultFor()` - Get main vault for an asset
- `share()` - Get share token contract address

## 4. Access Control Requirements

### Vault-Only Functions
These functions can only be called by registered vaults:
- `deposit()` (main vault only)
- `mint()` (main vault only)
- `withdraw()` (any vault)
- `redeem()` (any vault)
- `maxDeposit()` (main vault only)
- `maxMint()` (main vault only)
- `maxWithdraw()` (any vault)
- `maxRedeem()` (any vault)
- `previewDeposit()` (main vault only)
- `previewMint()` (main vault only)
- `previewWithdraw()` (any vault)
- `previewRedeem()` (any vault)

### Public View Functions
These functions are publicly accessible:
- `vaultFor()`
- `share()`

## 5. Integration Notes

### Expected Callers
- **Main Vaults**: For deposit and mint operations
- **Any Vault**: For withdraw and redeem operations
- **External Systems**: For view functions and vault lookup

### Conversion Logic
- Uses dynamic pricing from asset price feeds
- Applies appropriate rounding
- Handles normalized asset amounts for consistent precision
- Integrates with vault capacity and proportionality limits

### Error Handling
- Reverts on unauthorized access (non-vault callers)
- Reverts when limits are exceeded
- Reverts during emergency pause state
- Reverts on insufficient balances or invalid conversions

## 6. Implementation Requirements

### Price Integration
- Must integrate with asset price feeds for conversion calculations
- Must handle price staleness and validity checks
- Must use appropriate deposit vs redemption pricing

### Share Token Operations
- Must integrate with GenericShare contract for minting/burning
- Must handle spender authorization for burn operations
- Must maintain accurate share supply tracking

### Vault Management
- Must validate caller is registered vault
- Must distinguish between main vault and regular vault permissions
- Must respect vault capacity and proportionality limits
- Must handle emergency pause state correctly