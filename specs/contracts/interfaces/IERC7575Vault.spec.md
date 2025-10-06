# Interface Specification: IERC7575Vault

## 1. Overview

### Purpose

IERC7575Vault defines the core vault interface for ERC7575-compliant vault contracts. This interface establishes the standard operations for managing underlying assets in a multi-asset vault ecosystem, enabling deposits, withdrawals, and share management with flexible pricing mechanisms.

### Context in gmUSD Protocol

- Each vault manages a single underlying asset (USDC, USDT, USDS)
- All vaults share the same gmUSD token as their share representation
- Dynamic pricing is handled by a central Controller
- Enables seamless multi-asset collateral management

## 2. Interface Definition

```solidity
interface IERC7575Vault {
    event Deposit(address indexed sender, address indexed owner, uint256 assets, uint256 shares);
    event Withdraw(
        address indexed sender, address indexed receiver, address indexed owner, uint256 assets, uint256 shares
    );

    // Core Vault Information
    function share() external view returns (address);
    function asset() external view returns (address);
    function totalAssets() external view returns (uint256);

    // Conversion Functions
    function convertToShares(uint256 assets) external view returns (uint256);
    function convertToAssets(uint256 shares) external view returns (uint256);

    // Deposit/Mint Functions
    function deposit(uint256 assets, address receiver) external returns (uint256 shares);
    function mint(uint256 shares, address receiver) external returns (uint256 assets);

    // Withdraw/Redeem Functions
    function withdraw(uint256 assets, address receiver, address owner) external returns (uint256 shares);
    function redeem(uint256 shares, address receiver, address owner) external returns (uint256 assets);

    // Preview Functions
    function previewDeposit(uint256 assets) external view returns (uint256 shares);
    function previewMint(uint256 shares) external view returns (uint256 assets);
    function previewWithdraw(uint256 assets) external view returns (uint256 shares);
    function previewRedeem(uint256 shares) external view returns (uint256 assets);

    // Limit Functions
    function maxDeposit(address receiver) external view returns (uint256);
    function maxMint(address receiver) external view returns (uint256);
    function maxWithdraw(address owner) external view returns (uint256);
    function maxRedeem(address owner) external view returns (uint256);
}
```

## 3. Functions

### Core Vault Information

#### share() → address

**Description**: Returns the address of the share token used by this vault.

**Returns**: The address of the share token contract

**Notes**:

- In multi-asset vault systems, multiple vaults can share the same share token
- This enables unified liquidity across different asset types

#### asset() → address

**Description**: Returns the address of the underlying asset token managed by this vault.

**Returns**: The address of the underlying asset ERC20 contract

**Notes**: Each vault manages a single underlying asset type

#### totalAssets() → uint256

**Description**: Returns the total amount of underlying assets managed by the vault.

**Returns**: The total amount of underlying assets in the vault's management

**Notes**:

- Includes assets held directly in the vault plus assets deployed to yield strategies
- Amount is in the underlying asset's native decimals

### Conversion Functions

#### convertToShares(uint256 assets) → uint256

**Description**: Converts an amount of assets to the equivalent amount of shares.

**Parameters**:

- `assets`: The amount of underlying assets to convert

**Returns**: The equivalent amount of shares

**Notes**:

- Implementation-specific conversion logic
- May return a simple 1:1 ratio or more complex calculations
- Use preview functions for accurate pricing calculations in specific operations

#### convertToAssets(uint256 shares) → uint256

**Description**: Converts an amount of shares to the equivalent amount of assets.

**Parameters**:

- `shares`: The amount of shares to convert

**Returns**: The equivalent amount of underlying assets

**Notes**:

- Implementation-specific conversion logic
- May return a simple 1:1 ratio or more complex calculations
- Use preview functions for accurate pricing calculations in specific operations

### Deposit/Mint Functions

#### deposit(uint256 assets, address receiver) → uint256

**Description**: Deposits assets into the vault and mints shares to the receiver.

**Parameters**:

- `assets`: The amount of underlying assets to deposit
- `receiver`: The address that will receive the minted gmUSD shares

**Returns**: The amount of shares minted (calculated using vault-specific pricing)

**Notes**:

- Uses vault-specific pricing logic
- Emits `Deposit` event
- Requires prior approval of assets to the vault

#### mint(uint256 shares, address receiver) → uint256

**Description**: Mints a specific amount of shares by depositing the required assets.

**Parameters**:

- `shares`: The exact amount of shares to mint
- `receiver`: The address that will receive the minted shares

**Returns**: The amount of underlying assets required and deposited

**Notes**:

- Uses vault-specific pricing logic to calculate required assets
- Emits `Deposit` event
- Requires prior approval of assets to the vault

### Withdraw/Redeem Functions

#### withdraw(uint256 assets, address receiver, address owner) → uint256

**Description**: Withdraws a specific amount of assets by burning the required shares.

**Parameters**:

- `assets`: The exact amount of underlying assets to withdraw
- `receiver`: The address that will receive the withdrawn assets
- `owner`: The address that owns the shares to be burned

**Returns**: The amount of shares burned (calculated using vault-specific pricing)

**Notes**:

- Uses vault-specific pricing logic
- Emits `Withdraw` event
- Requires owner approval if caller is not the owner

#### redeem(uint256 shares, address receiver, address owner) → uint256

**Description**: Burns shares and withdraws the equivalent amount of assets.

**Parameters**:

- `shares`: The amount of shares to burn
- `receiver`: The address that will receive the withdrawn assets
- `owner`: The address that owns the shares to be burned

**Returns**: The amount of underlying assets withdrawn (calculated using vault-specific pricing)

**Notes**:

- Uses vault-specific pricing logic
- Emits `Withdraw` event
- Requires owner approval if caller is not the owner

### Preview Functions

#### previewDeposit(uint256 assets) → uint256

**Description**: Simulates the effects of a deposit without executing it.

**Parameters**:

- `assets`: The amount of underlying assets to simulate depositing

**Returns**: The amount of shares that would be minted

**Notes**:

- Uses current vault-specific pricing logic
- Read-only function for estimation purposes

#### previewMint(uint256 shares) → uint256

**Description**: Simulates the effects of a mint without executing it.

**Parameters**:

- `shares`: The amount of shares to simulate minting

**Returns**: The amount of underlying assets that would be required

**Notes**:

- Uses current vault-specific pricing logic
- Read-only function for estimation purposes

#### previewWithdraw(uint256 assets) → uint256

**Description**: Simulates the effects of a withdrawal without executing it.

**Parameters**:

- `assets`: The amount of underlying assets to simulate withdrawing

**Returns**: The amount of shares that would be burned

**Notes**:

- Uses current vault-specific pricing logic
- Read-only function for estimation purposes

#### previewRedeem(uint256 shares) → uint256

**Description**: Simulates the effects of a redemption without executing it.

**Parameters**:

- `shares`: The amount of shares to simulate redeeming

**Returns**: The amount of underlying assets that would be withdrawn

**Notes**:

- Uses current vault-specific pricing logic
- Read-only function for estimation purposes

### Limit Functions

#### maxDeposit(address receiver) → uint256

**Description**: Returns the maximum amount of assets that can be deposited for a given receiver.

**Parameters**:

- `receiver`: The address that would receive the minted shares

**Returns**: The maximum amount of underlying assets that can be deposited

**Notes**: Takes into account vault capacity limits and protocol constraints

#### maxMint(address receiver) → uint256

**Description**: Returns the maximum amount of shares that can be minted for a given receiver.

**Parameters**:

- `receiver`: The address that would receive the minted shares

**Returns**: The maximum amount of shares that can be minted

**Notes**: Takes into account vault capacity limits and implementation constraints

#### maxWithdraw(address owner) → uint256

**Description**: Returns the maximum amount of assets that can be withdrawn by a given owner.

**Parameters**:

- `owner`: The address that owns the shares to be burned

**Returns**: The maximum amount of underlying assets that can be withdrawn

**Notes**:

- Takes into account owner's share balance and vault capacity limits
- Limited by available liquidity in the vault

#### maxRedeem(address owner) → uint256

**Description**: Returns the maximum amount of gmUSD shares that can be redeemed by a given owner.

**Parameters**:

- `owner`: The address that owns the shares to be burned

**Returns**: The maximum amount of shares that can be redeemed

**Notes**:

- Takes into account owner's share balance and vault capacity limits
- Limited by available liquidity in the vault

## 4. Events

### Deposit(address indexed sender, address indexed owner, uint256 assets, uint256 shares)

**Description**: Emitted when assets are deposited into the vault and shares are minted.

**When Emitted**: During `deposit()` and `mint()` operations

**Parameters**:

- `sender`: The address that initiated the transaction (indexed)
- `owner`: The address that owns the minted shares (indexed)
- `assets`: The amount of underlying assets deposited
- `shares`: The amount of shares minted using vault-specific pricing

### Withdraw(address indexed sender, address indexed receiver, address indexed owner, uint256 assets, uint256 shares)

**Description**: Emitted when assets are withdrawn from the vault and shares are burned.

**When Emitted**: During `withdraw()` and `redeem()` operations

**Parameters**:

- `sender`: The address that initiated the transaction (indexed)
- `receiver`: The address that receives the withdrawn assets (indexed)
- `owner`: The address that owns the burned shares (indexed)
- `assets`: The amount of underlying assets withdrawn
- `shares`: The amount of shares burned using vault-specific pricing

## 5. ERC7575 Compliance

This interface follows the ERC7575 standard with the following key characteristics:

1. **Multi-Asset Support**: Multiple vaults can use the same share token
2. **Flexible Pricing**: Share/asset conversion uses implementation-specific pricing mechanisms
3. **Standard Operations**: Supports deposit, mint, withdraw, and redeem operations
4. **Preview Functions**: Provides simulation capabilities for all operations
5. **Limit Functions**: Enables discovery of maximum operation amounts

## 6. Integration with gmUSD Protocol

### Controller Integration

- All pricing calculations delegate to the Controller contract
- Dynamic pricing adjusts based on market conditions and protocol parameters
- Controller manages gmUSD minting and burning across all vaults

### Multi-Asset Architecture

- Each vault implements this interface for different collateral assets
- Unified gmUSD share token across all vaults
- Enables cross-collateral operations and rebalancing

## 7. References

- [EIP-7575: Multi-Asset Vaults](https://eips.ethereum.org/EIPS/eip-7575)
- [EIP-4626: Tokenized Vaults](https://eips.ethereum.org/EIPS/eip-4626)
- [EIP-165: Standard Interface Detection](https://eips.ethereum.org/EIPS/eip-165)
- [EIP-20: Token Standard](https://eips.ethereum.org/EIPS/eip-20)
