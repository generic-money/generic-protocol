# Contract Specification: ControlledERC7575Vault

## 1. Overview

### Purpose
ControlledERC7575Vault is a base vault implementation that manages individual collateral assets (USDC, USDT, USDS) in the USDM protocol. Each vault is part of an ERC7575 multi-asset setup and handles asset storage while delegating core operations to the Controller for dynamic pricing and share management. The vault automatically normalizes all asset amounts to 18 decimals for consistent cross-vault calculations, regardless of the underlying asset's actual decimal places.

### Key Features
- [x] ERC7575 compliant vault operations (deposit, mint, withdraw, redeem)
- [x] Automatic decimal normalization to 18 decimals for cross-vault consistency
- [x] Controller-based delegation for all user operations with dynamic pricing
- [x] Controller integration for USDM minting/burning with dynamic pricing ratios
- [x] Extensible hooks for custom vault implementations (strategy integration, etc.)
- [x] Controller operations support for cross-vault rebalancing and reward token management
- [x] Safe asset transfers using OpenZeppelin's SafeERC20
- [x] Immutable implementation for security

## 2. Architecture

### Contract Hierarchy
```
ReentrancyGuardTransient (OpenZeppelin)
    ↑
IERC7575Vault (interface)
    ↑
IControlledVault (interface)
    ↑
ControlledERC7575Vault (implementation)
```

### External Dependencies
- **IController**: Central controller for all vault operations and dynamic pricing
- **IERC20**: Underlying asset contract (USDC/USDT/USDS)
- **SafeERC20**: OpenZeppelin's safe ERC20 transfer utilities

### Inheritance Tree
- `IERC7575Vault` - ERC7575 standard vault interface
- `IControlledVault` - Controller integration interface for rebalancing and reward token management

## 3. Interface Definition

This contract implements two key interfaces:

- **IERC7575Vault**: Standard ERC7575 vault operations
- **IControlledVault**: Controller integration for rebalancing and reward token management

## 4. State Variables

### Constants
```solidity
uint8 public constant NORMALIZED_ASSET_DECIMALS = 18;  // Standardized decimal precision
```

### Immutables
```solidity
IERC20 internal immutable _asset;       // Underlying ERC20 asset managed by vault
IController internal immutable _controller;  // Controller contract that manages this vault
uint8 internal immutable _decimalsOffset;   // Decimal offset for normalization to 18 decimals
```

### Errors
```solidity
error ZeroAsset();              // Thrown when asset address is zero
error ZeroController();         // Thrown when controller address is zero
error NoDecimals();             // Thrown when the asset's decimals cannot be fetched
error AssetDecimalsTooHigh();   // Thrown when asset has more than 18 decimals
error ZeroAssetsOrShares();     // Thrown when attempting to deposit or withdraw zero assets or shares
error CallerNotController();    // Thrown when non-controller tries to call controller-only functions (from IControlledVault)
```

## 5. Functions Specification

### Constructor

```solidity
constructor(IERC20 asset_, IController controller_)
```

**Description**: Initializes the vault with asset and controller, automatically determining decimal offset for normalization

**Parameters**:
- `asset_`: The ERC20 token that this vault will manage
- `controller_`: The controller contract that will manage this vault

**Validation**:
- `asset_` must not be the zero address
- `controller_` must not be the zero address
- Asset decimals must be successfully fetchable
- Asset decimals must not exceed 18

**State Changes**:
- Sets immutable asset and controller addresses
- Calculates and sets decimal offset for 18-decimal normalization
- Reverts with `NoDecimals` if asset decimals cannot be determined

---

### share() → address

**Description**: Returns the address of the share token (USDM)

**Access Control**: External view

**Returns**: The address of the USDM token contract managed by the controller

---

### asset() → address

**Description**: Returns the address of the underlying asset token

**Access Control**: External view

**Returns**: The address of the underlying asset ERC20 contract

---

### controller() → address

**Description**: Returns the address of the controller contract that manages this vault

**Access Control**: External view

**Returns**: The address of the controller contract

---

### totalAssets() → uint256

**Description**: Returns total amount of underlying assets managed by vault (direct balance + additional owned assets)

**Access Control**: External view

**Implementation**: Combines direct asset balance with additional assets from strategies via `_additionalOwnedAssets()` hook

**Returns**: Total assets in vault's native decimals

---

### totalNormalizedAssets() → uint256

**Description**: Returns total assets normalized to 18 decimals for controller operations

**Access Control**: External view (IControlledVault)

**Implementation**: Calls `totalAssets()` and upscales to 18 decimals

**Returns**: Total assets normalized to 18 decimals

---

### convertToShares(uint256 assets) → uint256

**Description**: Converts an amount of assets to the equivalent amount of shares

**Access Control**: External view

**Parameters**:
- `assets`: The amount of assets to convert (in asset's native decimals)

**Implementation**: In this implementation, shares are 1:1 with normalized assets (18 decimals) due to missing dynamic pricing context that would be required for more complex calculations

**Returns**: The equivalent amount of shares (normalized to 18 decimals)

---

### convertToAssets(uint256 shares) → uint256

**Description**: Converts an amount of shares to the equivalent amount of assets

**Access Control**: External view

**Parameters**:
- `shares`: The amount of shares to convert (normalized 18 decimals)

**Implementation**: In this implementation, shares are 1:1 with normalized assets (18 decimals) due to missing dynamic pricing context that would be required for more complex calculations. Uses floor rounding when converting back to native decimals.

**Returns**: The equivalent amount of assets (in asset's native decimals)

---

### deposit(uint256 assets, address receiver) → uint256 shares

**Description**: Deposits assets into vault and mints USDM shares using controller's dynamic pricing

**Access Control**: External, callable by users

**Parameters**:
- `assets`: Amount of assets to deposit (in asset's native decimals)
- `receiver`: Address to receive USDM shares

**Implementation Flow**:
1. Delegates to controller for share calculation and minting (normalizes assets to 18 decimals)
2. Transfers assets from caller to vault
3. Calls `_afterDeposit()` hook for custom logic (e.g., strategy allocation)
4. Emits Deposit event

**State Changes**:
- Vault receives assets from user
- Controller mints USDM shares to receiver
- May trigger strategy allocation via hooks

**Returns**: Number of USDM shares minted (normalized to 18 decimals)

---

### mint(uint256 shares, address receiver) → uint256 assets

**Description**: Mints specific amount of USDM shares by depositing required assets calculated via controller

**Access Control**: External, callable by users

**Parameters**:
- `shares`: Amount of USDM shares to mint (normalized to 18 decimals)
- `receiver`: Address to receive USDM shares

**Implementation Flow**:
1. Delegates to controller for asset calculation and share minting (uses ceiling rounding for assets calculation)
2. Transfers calculated assets from caller to vault
3. Calls `_afterDeposit()` hook for custom logic
4. Emits Deposit event

**Validation**:
- Assets and shares must both be greater than zero (reverts with `ZeroAssetsOrShares` if either is zero)

**State Changes**:
- Vault receives calculated assets from user
- Controller mints USDM shares to receiver
- May trigger strategy allocation via hooks

**Returns**: Number of assets required and deposited (in asset's native decimals)

---

### withdraw(uint256 assets, address receiver, address owner) → uint256 shares

**Description**: Withdraws specific amount of assets by burning required USDM shares calculated via controller

**Access Control**: External, callable by users (with allowance check if caller ≠ owner)

**Parameters**:
- `assets`: Amount of assets to withdraw (in asset's native decimals)
- `receiver`: Address to receive withdrawn assets
- `owner`: Address that owns the shares to be burned

**Implementation Flow**:
1. Delegates to controller for share calculation and burning (normalizes assets to 18 decimals)
2. Calls `_beforeWithdraw()` hook to prepare liquidity (e.g., strategy withdrawal)
3. Transfers assets from vault to receiver
4. Emits Withdraw event

**Validation**:
- Assets and shares must both be greater than zero (reverts with `ZeroAssetsOrShares` if either is zero)

**State Changes**:
- Controller burns USDM shares from owner
- Vault transfers assets to receiver
- May trigger strategy withdrawal via hooks

**Returns**: Number of USDM shares burned (normalized to 18 decimals)

---

### redeem(uint256 shares, address receiver, address owner) → uint256 assets

**Description**: Burns USDM shares and withdraws calculated amount of assets via controller

**Access Control**: External, callable by users (with allowance check if caller ≠ owner)

**Parameters**:
- `shares`: Amount of USDM shares to burn (normalized to 18 decimals)
- `receiver`: Address to receive withdrawn assets
- `owner`: Address that owns the shares to be burned

**Implementation Flow**:
1. Delegates to controller for asset calculation and share burning (uses floor rounding for assets calculation)
2. Calls `_beforeWithdraw()` hook to prepare liquidity
3. Transfers calculated assets from vault to receiver
4. Emits Withdraw event

**Validation**:
- Assets and shares must both be greater than zero (reverts with `ZeroAssetsOrShares` if either is zero)

**State Changes**:
- Controller burns USDM shares from owner
- Vault transfers calculated assets to receiver
- May trigger strategy withdrawal via hooks

**Returns**: Number of assets withdrawn (in asset's native decimals)

---

### controllerWithdraw(address asset, uint256 assets, address receiver)

**Description**: Withdraws assets from the vault by the controller

**Access Control**: External, only callable by controller

**Parameters**:
- `asset`: The address of the asset to withdraw (can be a reward token)
- `assets`: Amount of assets to withdraw (in asset's native decimals)
- `receiver`: The address that will receive the withdrawn assets

**Implementation Flow**:
1. Validates caller is controller (reverts with `CallerNotController` if not)
2. Calls `_beforeWithdraw()` hook to prepare liquidity (only if withdrawing the vault's primary asset)
3. Transfers assets to specified receiver using SafeERC20
4. Emits ControllerWithdraw event

**State Changes**:
- Vault transfers assets to specified receiver
- May trigger strategy withdrawal via hooks (only for primary asset)

**Notes**:
- Supports withdrawal of different asset types, not just the vault's primary asset
- Used for both rebalancing operations and reward token withdrawals
- The `_beforeWithdraw()` hook is only called when withdrawing the vault's primary asset

---

### controllerDeposit(uint256 assets)

**Description**: Deposits assets into the vault by the controller

**Access Control**: External, only callable by controller

**Parameters**:
- `assets`: Amount of assets to deposit (in asset's native decimals)

**Implementation Flow**:
1. Validates caller is controller (reverts with `CallerNotController` if not)
2. Calls `_afterDeposit()` hook for post-deposit processing
3. Emits ControllerDeposit event

**Note**: The controller is expected to transfer the assets into the vault before calling this function

**State Changes**:
- May trigger strategy allocation via hooks

**Notes**:
- Used during rebalancing operations to allocate assets that are already present in the vault
- Used following rewards swapping activities to deposit converted assets

---

### Preview Functions

**previewDeposit(uint256 assets) → uint256 shares**
- Simulates deposit, delegates to controller with normalized assets
- Returns shares that would be minted (18 decimals)

**previewMint(uint256 shares) → uint256 assets**
- Simulates mint, delegates to controller and denormalizes result using ceiling rounding
- Returns assets required (native decimals)

**previewWithdraw(uint256 assets) → uint256 shares**
- Simulates withdrawal, delegates to controller with normalized assets
- Returns shares that would be burned (18 decimals)

**previewRedeem(uint256 shares) → uint256 assets**
- Simulates redemption, delegates to controller and denormalizes result using floor rounding
- Returns assets that would be withdrawn (native decimals)

---

### Limit Functions

**maxDeposit(address receiver) → uint256 assets**
- Delegates to controller and denormalizes result
- Returns maximum assets that can be deposited (native decimals)

**maxMint(address receiver) → uint256 shares**
- Delegates to controller
- Returns maximum shares that can be minted (18 decimals)

**maxWithdraw(address owner) → uint256 assets**
- Considers available assets vs controller limit, denormalizes result
- Returns maximum assets that can be withdrawn (native decimals)

**maxRedeem(address owner) → uint256 shares**
- Considers available assets vs controller limit
- Returns maximum shares that can be redeemed (18 decimals)

---

### Virtual Hooks (for extension by child contracts)

**_additionalOwnedAssets() → uint256**
- Hook for child contracts to report assets in strategies
- Base implementation returns 0
- Should return amount in asset's native decimals

**_additionalAvailableAssets() → uint256**
- Hook for child contracts to report immediately available strategy assets
- Base implementation returns 0
- Should return amount in asset's native decimals

**_beforeWithdraw(uint256 assets)**
- Hook called before withdrawals to prepare liquidity
- Base implementation is empty
- Child contracts can override for strategy withdrawal logic

**_afterDeposit(uint256 assets)**
- Hook called after deposits for post-deposit processing
- Base implementation is empty
- Child contracts can override for strategy allocation logic

---

## 6. Internal Helper Functions

### _upscaleDecimals(uint256 value) → uint256

**Description**: Converts asset amount to normalized 18 decimals

**Parameters**:
- `value`: The amount in asset's native decimals

**Implementation**: Multiplies by 10^decimalsOffset to scale up to 18 decimals

**Returns**: The amount scaled up to 18 decimals

---

### _downscaleDecimals(uint256 value, Math.Rounding rounding) → uint256

**Description**: Converts normalized amount back to asset's native decimals

**Parameters**:
- `value`: The amount in normalized 18 decimals
- `rounding`: The rounding mode to use (Floor or Ceil)

**Implementation**: Divides by 10^decimalsOffset to scale down to native decimals, applying the specified rounding mode

**Returns**: The amount scaled down to asset's native decimals

---

### _deposit(address receiver, uint256 assets, uint256 shares)

**Description**: Internal function handling asset transfer and event emission for deposits

**Parameters**:
- `receiver`: Address receiving the USDM shares
- `assets`: Amount of assets being deposited (native decimals)
- `shares`: Amount of shares being minted (18 decimals)

**Validation**:
- Assets and shares must both be greater than zero (reverts with `ZeroAssetsOrShares` if either is zero)

**Implementation Flow**:
1. Validates assets and shares are non-zero
2. Transfers assets from caller to vault using SafeERC20
3. Calls `_afterDeposit()` hook for custom post-deposit logic
4. Emits Deposit event

---

### _withdraw(address receiver, address owner, uint256 assets, uint256 shares)

**Description**: Internal function handling asset transfer and event emission for withdrawals

**Parameters**:
- `receiver`: Address receiving the withdrawn assets
- `owner`: Address owning the shares being burned
- `assets`: Amount of assets being withdrawn (native decimals)
- `shares`: Amount of shares being burned (18 decimals)

**Validation**:
- Assets and shares must both be greater than zero (reverts with `ZeroAssetsOrShares` if either is zero)

**Implementation Flow**:
1. Validates assets and shares are non-zero
2. Calls `_beforeWithdraw()` hook for liquidity preparation
3. Transfers assets from vault to receiver using SafeERC20
4. Emits Withdraw event

---

## 7. Integration Patterns

### Decimal Normalization Flow
```
User Input (Native Decimals) → _upscaleDecimals() → Controller (18 decimals)
Controller (18 decimals) → _downscaleDecimals() → User Output (Native Decimals)
```

### Controller Delegation Flow
```
User Call → Vault → Controller (for pricing/shares) → Vault (for assets)
```

### Hook Extension Flow
```
Base Operation → Virtual Hook → Child Contract Override → Custom Logic
```

## 8. Security Considerations

### Decimal Handling
- Automatic normalization prevents decimal-related vulnerabilities
- Consistent 18-decimal standard across all controller operations
- `mint()` and `redeem()` functions include validation to prevent zero asset/share operations via `ZeroAssetsOrShares` error
- Proper rounding modes used in calculations (ceiling for mint, floor for redeem)

### Controller Integration
- All pricing decisions delegated to controller for consistency
- Controller-only rebalancing functions protect vault integrity
- Immutable controller prevents unauthorized changes

### Access Control
- Constructor validation ensures non-zero addresses
- Controller-only functions prevent unauthorized rebalancing
- Hook system allows extension without compromising base security

## 9. Extensibility

### Virtual Hooks
The contract provides four virtual hooks for child contracts to override:

1. **_additionalOwnedAssets()** - Include strategy/external assets in total
2. **_additionalAvailableAssets()** - Include liquid external assets
3. **_beforeWithdraw()** - Prepare liquidity before withdrawals
4. **_afterDeposit()** - Process assets after deposits

### Implementation Guidelines
- Child contracts should maintain decimal consistency (native decimals for hooks)
- Hook implementations should handle edge cases gracefully
- Strategy integrations should use SafeERC20 for transfers
- Access control should be maintained in child contracts
