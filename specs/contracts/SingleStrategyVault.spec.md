# Contract Specification: SingleStrategyVault

## 1. Overview

### Purpose
SingleStrategyVault is a concrete implementation of ControlledERC7575Vault that manages assets by depositing them into a single Yearn V3 tokenized strategy for yield generation. It provides automated allocation/deallocation functionality with configurable thresholds and manual management capabilities.

### Key Features
- [x] Extends ControlledERC7575Vault with strategy integration
- [x] Automated asset allocation to Yearn V3 strategies
- [x] Configurable auto-allocation threshold
- [x] Manual allocation/deallocation management
- [x] Automatic liquidity management for withdrawals
- [x] Manager-based access control for strategy operations
- [x] Efficient strategy approvals for gas optimization

## 2. Architecture

### Contract Hierarchy
```
IERC7575Vault (interface)
    ↑
IControlledVault (interface)
    ↑
ReentrancyGuardTransient (OpenZeppelin security)
    ↑
ControlledERC7575Vault (base implementation)
    ↑
SingleStrategyVault (strategy integration)
```

### External Dependencies
- **IController**: Central controller for vault operations and dynamic pricing
- **IYearnTokenizedStrategy**: Yearn V3 tokenized strategy for yield generation
- **IERC20**: Underlying asset contract (USDC/USDT/USDS)
- **SafeERC20**: OpenZeppelin's safe ERC20 transfer utilities

### Inheritance Tree
- `ControlledERC7575Vault` - Base ERC7575 vault with controller integration, decimal normalization, and reentrancy protection

## 3. Interface Definition

```solidity
// Inherits all interfaces from ControlledERC7575Vault plus:

// Additional Events
event Allocate(address strategy, uint256 assets);
event Deallocate(address strategy, uint256 assets);
event SetAutoAllocationThreshold(uint256 threshold);

// Additional Errors
error ZeroStrategy();
error CallerNotManager();

// Additional Functions
function strategy() external view returns (address);
function manager() external view returns (address);
function autoAllocationThreshold() external view returns (uint256);
function allocate(uint256 assets) external returns (uint256 shares);
function deallocate(uint256 assets) external returns (uint256 shares);
function setAutoAllocationThreshold(uint256 threshold) external;
```

## 4. State Variables

### Immutables (inherited + new)
```solidity
// From ControlledERC7575Vault:
IERC20 internal immutable _asset;
IController internal immutable _controller;
uint8 internal immutable _decimalsOffset;

// SingleStrategyVault specific:
IYearnTokenizedStrategy private immutable _strategy;  // Yearn V3 strategy for yield
address private immutable _manager;                   // Authorized manager address
```

### Public State
```solidity
uint256 public autoAllocationThreshold;  // Minimum deposit amount for auto-allocation
```

### Errors (inherited + new)
```solidity
// From ControlledERC7575Vault:
error ZeroAsset();
error ZeroController();
error AssetDecimalsTooHigh();

// SingleStrategyVault specific:
error ZeroStrategy();        // Thrown when strategy address is zero
error CallerNotManager();    // Thrown when caller is not authorized manager
```

## 5. Functions Specification

### Constructor

```solidity
constructor(
    IERC20 asset_,
    IController controller_,
    IYearnTokenizedStrategy strategy_,
    address manager_
)
```

**Description**: Constructs a new SingleStrategyVault with asset, controller, strategy, and manager. Approves the strategy to spend unlimited vault assets for efficient deposits. Manager can be zero address, in which case manual allocation/deallocation and threshold setting are disabled. All deposits are automatically deployed to the strategy as default autoAllocationThreshold is zero.

**Parameters**:
- `asset_`: The underlying ERC20 asset that the vault accepts
- `controller_`: The controller contract that governs this vault
- `strategy_`: The Yearn V3 tokenized strategy for yield generation (cannot be zero address)
- `manager_`: The address authorized to manage vault operations (can be zero to disable management)

**Validation**:
- Inherits all ControlledERC7575Vault constructor validations
- `strategy_` must not be the zero address
- `manager_` can be zero address (disables manual management functions)

**State Changes**:
- Sets immutable strategy and manager addresses
- Grants unlimited approval to strategy for efficient deposits
- Sets autoAllocationThreshold to 0 (all deposits auto-allocated by default)

---

### strategy() → address

**Description**: Returns the address of the underlying Yearn strategy

**Access Control**: External view

**Returns**: The address of the strategy contract

---

### manager() → address

**Description**: Returns the address of the vault manager

**Access Control**: External view

**Returns**: The address authorized to manage vault operations (may be zero)

---

### autoAllocationThreshold() → uint256

**Description**: Returns the minimum deposit amount that triggers automatic allocation

**Access Control**: External view

**Returns**: The threshold amount in asset's native decimals

---

### allocate(uint256 assets) → uint256 shares

**Description**: Manually allocates vault assets to the underlying strategy

**Access Control**: External, only callable by manager

**Parameters**:
- `assets`: The amount of assets to allocate to the strategy (in asset's native decimals)

**Implementation Flow**:
1. Validates caller is manager
2. Calls internal `_allocate()` function
3. Deposits assets into strategy and receives strategy shares
4. Emits Allocate event

**State Changes**:
- Strategy receives assets from vault
- Vault receives strategy shares
- Reduces vault's direct asset balance

**Returns**: Number of strategy shares received in return

---

### deallocate(uint256 assets) → uint256 shares

**Description**: Manually deallocates assets from the underlying strategy

**Access Control**: External, only callable by manager

**Parameters**:
- `assets`: The amount of assets to withdraw from the strategy (in asset's native decimals)

**Implementation Flow**:
1. Validates caller is manager
2. Calls internal `_deallocate()` function
3. Withdraws assets from strategy back to vault
4. Emits Deallocate event

**State Changes**:
- Strategy transfers assets to vault
- Vault burns strategy shares
- Increases vault's direct asset balance

**Returns**: Number of strategy shares burned in the process

---

### setAutoAllocationThreshold(uint256 threshold)

**Description**: Sets the threshold for automatic allocation of deposited assets

**Access Control**: External, only callable by manager

**Parameters**:
- `threshold`: The minimum deposit amount that triggers automatic allocation (in asset's native decimals)

**Implementation Flow**:
1. Validates caller is manager
2. Updates autoAllocationThreshold state variable
3. Emits SetAutoAllocationThreshold event

**State Changes**:
- Updates autoAllocationThreshold

**Events Emitted**:
- `SetAutoAllocationThreshold(threshold)`: Emitted when the threshold is successfully updated

**Usage**: When deposits equal or exceed this threshold, assets are automatically allocated to the strategy

---

## 6. Overridden Hook Implementations

### _additionalOwnedAssets() → uint256

**Description**: Calculates assets owned by the vault but not held directly in the vault

**Override**: From ControlledERC7575Vault base implementation

**Implementation**:
- Gets vault's strategy share balance
- Converts strategy shares to underlying asset value using strategy's convertToAssets
- Returns amount in asset's native decimals

**Returns**: Amount of underlying assets owned through strategy allocation

---

### _additionalAvailableAssets() → uint256

**Description**: Calculates maximum assets immediately available for withdrawal from strategy

**Override**: From ControlledERC7575Vault base implementation

**Implementation**:
- Uses strategy's maxWithdraw function to get immediately available liquidity
- Returns amount in asset's native decimals

**Returns**: Amount of assets that can be withdrawn from strategy without waiting

---

### _beforeWithdraw(uint256 assets)

**Description**: Hook executed before withdrawals to ensure sufficient liquidity

**Override**: From ControlledERC7575Vault base implementation

**Parameters**:
- `assets`: The amount of assets being withdrawn (in asset's native decimals)

**Implementation Flow**:
1. Checks vault's direct asset balance
2. If assets needed exceed direct balance, automatically deallocates the difference from strategy
3. Ensures vault has sufficient liquid assets for the withdrawal

**State Changes**:
- May trigger automatic deallocation from strategy
- Ensures sufficient vault liquidity

---

### _afterDeposit(uint256 assets)

**Description**: Hook executed after deposits to potentially auto-allocate assets

**Override**: From ControlledERC7575Vault base implementation

**Parameters**:
- `assets`: The amount of assets that were deposited (in asset's native decimals)

**Implementation Flow**:
1. Checks if deposited amount meets or exceeds autoAllocationThreshold
2. If threshold is met, automatically allocates the deposited assets to strategy
3. Optimizes capital efficiency by deploying assets to yield generation

**State Changes**:
- May trigger automatic allocation to strategy
- Maintains optimal asset deployment

---

## 7. Internal Functions

### _allocate(uint256 assets) → uint256 shares

**Description**: Internal function to allocate assets to the strategy

**Parameters**:
- `assets`: The amount of assets to deposit into the strategy (in asset's native decimals)

**Implementation Flow**:
1. Calls strategy.deposit() with assets and vault as receiver
2. Emits Allocate event with strategy address and asset amount
3. Returns strategy shares received

**State Changes**:
- Strategy receives assets from vault
- Vault receives strategy shares

**Returns**: Number of strategy shares received

---

### _deallocate(uint256 assets) → uint256 shares

**Description**: Internal function to deallocate assets from the strategy

**Parameters**:
- `assets`: The amount of assets to withdraw from the strategy (in asset's native decimals)

**Implementation Flow**:
1. Calls strategy.withdraw() with assets, vault as receiver and owner
2. Emits Deallocate event with strategy address and asset amount
3. Returns strategy shares burned

**State Changes**:
- Strategy transfers assets to vault
- Vault burns strategy shares

**Returns**: Number of strategy shares burned

---

## 8. Integration Patterns

### Automatic Allocation Flow
```
User Deposit → ControlledERC7575Vault.deposit()
             → _afterDeposit() hook
             → if assets ≥ autoAllocationThreshold
             → _allocate() → strategy.deposit()
```

### Automatic Deallocation Flow
```
User Withdrawal → ControlledERC7575Vault.withdraw()
                → _beforeWithdraw() hook
                → if assets > vault balance
                → _deallocate() → strategy.withdraw()
```

### Asset Accounting Flow
```
totalAssets() → vault balance + _additionalOwnedAssets()
              → vault balance + strategy.convertToAssets(vault strategy shares)
```

## 9. Security Considerations

### Access Control
- Manager-only functions prevent unauthorized strategy operations
- Manager can be zero address to disable manual management
- Controller-only functions inherited from base implementation

### Strategy Integration
- Unlimited approval to strategy set in constructor for gas efficiency
- Strategy must be non-zero address (validated in constructor)
- Strategy operations use vault as both receiver and owner for security

### Liquidity Management
- Automatic deallocation ensures withdrawals can always be fulfilled
- Available assets calculation includes strategy liquidity
- Hooks provide flexible asset management without breaking core vault operations

### Reentrancy Protection
- Inherits reentrancy protection from `ReentrancyGuardTransient` via `ControlledERC7575Vault`
- Transient storage optimization reduces gas costs for reentrancy checks

## 10. Gas Optimization

### Efficient Approvals
- Single unlimited approval to strategy in constructor
- Avoids approval overhead on each allocation

### Automated Management
- Auto-allocation reduces need for manual intervention
- Threshold-based logic optimizes capital deployment

### Strategy Integration
- Direct strategy calls without intermediate transfers
- Vault acts as both receiver and owner for strategy operations
