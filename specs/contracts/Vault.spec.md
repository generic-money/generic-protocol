# Contract Specification: Vault

## 1. Overview

### Purpose
Vault contracts manage individual collateral assets (USDC, USDT, USDS) in the USDM protocol. Each vault is part of an ERC7575 multi-asset setup and handles asset storage and strategy management while delegating core operations to the Controller for dynamic pricing and share management. The vault handles asset transfers while the Controller manages USDM minting/burning with oracle-based pricing ratios, and automatically deploys assets to yield-generating Yearn strategies.

### Key Features
- [x] Multi-asset vault design compatible with ERC7575 standard
- [x] Controller-based delegation for all user operations with dynamic pricing
- [x] Oracle-based dynamic share ratios (min/max pricing logic)
- [x] Vault-handled asset transfers with Controller share management
- [x] Automatic strategy integration for yield generation
- [x] Capacity management for deposit limits
- [x] Immutable implementation for security
- [x] Dynamic asset-to-share conversion based on market prices
- [x] Rebalancing support for cross-vault operations

## 2. Architecture

### Contract Hierarchy
```
IVault (interface)
    ↑
Vault (implementation)
```

### External Dependencies
- **IController**: Central controller for all vault operations
- **IUSDM**: Share token (USDM) for 1:1 minting/burning
- **IStrategy**: Yearn strategy contracts for yield generation
- **IERC20**: Underlying asset contract (USDC/USDT/USDS)

### Inheritance Tree
- `IVault` - Custom vault functions for controller integration
- `ReentrancyGuard` - Protection against reentrancy attacks

## 3. Interface Definition

```solidity
interface IVault {
    // Events
    event StrategyDeposit(uint256 assets);
    event StrategyWithdraw(uint256 assets);
    event RebalanceWithdraw(uint256 assets);

    // Controller Integration Functions
    function controller() external view returns (address);
    function share() external view returns (address);
    function strategy() external view returns (address);
    function vaultSettings() external view returns (VaultSettings memory);
    function vaultValue() external view returns (uint256);
    function assetPrice() external view returns (uint256);
    function totalAssets() external view returns (uint256);

    struct VaultSettings {
        uint256 maxCapacity;
        uint256 maxProportionality;
        uint256 minProportionality;
    }

    function convertToShares(uint256 assets) external view returns (uint256);
    function convertToAssets(uint256 shares) external view returns (uint256);

    // Vault Operations (called by Controller)
    function deposit(uint256 assets, address receiver) external returns (uint256 shares);
    function mint(uint256 shares, address receiver) external returns (uint256 assets);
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

    // Strategy Management Functions
    function strategyDeposit(uint256 assets) external;
    function strategyWithdraw(uint256 assets) external;
    function rebalanceWithdraw(uint256 assets) external;
}
```

## 4. State Variables

### Storage Layout
```solidity
// Vault-specific storage
address public immutable controller;     // Controller contract address
address public immutable strategy;       // Yearn strategy address
IERC20 public immutable asset;           // Underlying asset contract

// Runtime storage for strategy accounting
uint256 private strategyBalance;         // Assets currently deployed to strategy
```

### Constants
```solidity
// No fixed conversion ratios - all conversions are dynamic based on asset pricing
// No ERC20 functionality - vault is part of ERC7575 multi-asset setup
```

### Immutables
```solidity
address public immutable controller;
address public immutable strategy;
IERC20 public immutable asset;
```

## 5. Functions Specification

### Constructor

```solidity
constructor(
    address asset_,
    address controller_,
    address strategy_
)
```

**Description**: Initializes the vault with asset, controller, and strategy

**Parameters**:
- `asset_`: Underlying asset contract (USDC/USDT/USDS)
- `controller_`: Controller contract address
- `strategy_`: Yearn strategy contract address

**Validation**:
- All addresses must be non-zero
- Asset must be ERC20 compliant
- Controller must implement IController interface

**State Changes**:
- Sets immutable addresses
- Initializes vault with asset and metadata

---

### deposit(uint256 assets, address receiver) → uint256 shares

**Description**: Deposits assets into vault with dynamic pricing via Controller delegation

**Access Control**: External, callable by users

**Parameters**:
- `assets`: Amount of assets to deposit
- `receiver`: Address to receive USDM shares

**Implementation Flow**:
1. Transfers assets from user to vault
2. Calls Controller for dynamic pricing calculation
3. Updates internal asset accounting
4. Automatically deposits assets to strategy if configured
5. Calls Controller to mint USDM shares to receiver
6. Returns number of shares minted

**State Changes**:
- Vault receives assets from user
- Updates internal asset accounting
- Vault automatically deposits assets to strategy if configured
- Controller mints USDM shares to receiver

**Returns**: Number of USDM shares minted (dynamic based on asset price)

---

### mint(uint256 shares, address receiver) → uint256 assets

**Description**: Mints specific amount of USDM shares with dynamic asset requirements

**Access Control**: External, callable by users

**Parameters**:
- `shares`: Amount of USDM shares to mint
- `receiver`: Address to receive USDM shares

**Implementation Flow**:
1. Calls Controller to calculate required assets using min(1, assetPrice) ratio
2. Transfers calculated assets from user to vault
3. Updates internal asset accounting
4. Automatically deposits assets to strategy if configured
5. Calls Controller to mint USDM shares to receiver
6. Returns number of assets that were required

**State Changes**:
- Vault receives calculated assets from user
- Updates internal asset accounting
- Vault automatically deposits assets to strategy if configured
- Controller mints USDM shares to receiver

**Returns**: Number of assets required (dynamic based on asset price)

---

### withdraw(uint256 assets, address receiver, address owner) → uint256 shares

**Description**: Withdraws assets from vault with dynamic USDM share burning

**Access Control**: External, callable by users and approved spenders

**Parameters**:
- `assets`: Amount of assets to withdraw
- `receiver`: Address to receive assets
- `owner`: Owner of the USDM shares to burn

**Implementation Flow**:
1. Calls Controller to calculate shares to burn using max(1, assetPrice) ratio
2. Controller burns USDM shares from owner
3. Withdraws assets from strategy if needed
4. Transfers assets to receiver
5. Updates internal asset accounting
6. Returns number of shares burned

**State Changes**:
- Controller burns USDM shares from owner
- Updates internal asset accounting
- Vault transfers assets to receiver
- Strategy assets may be withdrawn if needed

**Returns**: Number of USDM shares burned (dynamic based on asset price)

---

### redeem(uint256 shares, address receiver, address owner) → uint256 assets

**Description**: Redeems USDM shares for assets with dynamic asset calculation

**Access Control**: External, callable by users and approved spenders

**Parameters**:
- `shares`: Amount of USDM shares to redeem
- `receiver`: Address to receive assets
- `owner`: Owner of the USDM shares to burn

**Implementation Flow**:
1. Calls Controller to calculate assets to return using max(1, assetPrice) ratio
2. Controller burns USDM shares from owner
3. Withdraws assets from strategy if needed
4. Transfers calculated assets to receiver
5. Updates internal asset accounting
6. Returns number of assets transferred

**State Changes**:
- Controller burns USDM shares from owner
- Updates internal asset accounting
- Vault transfers calculated assets to receiver
- Strategy assets may be withdrawn if needed

**Returns**: Number of assets transferred (dynamic based on asset price)

---

### totalAssets() → uint256

**Description**: Returns total assets under management (vault + strategy)

**Access Control**: Public view function

**Returns**: Total assets held by vault and deployed to strategy

**Implementation**:
```solidity
function totalAssets() public view returns (uint256) {
    return asset.balanceOf(address(this)) + strategyBalance;
}
```

---

### convertToShares(uint256 assets) → uint256

**Description**: Converts assets to shares at 1:1 ratio. This function always returns a 1:1 conversion because dynamic pricing requires operation context (deposit vs withdraw). For actual conversions with dynamic pricing based on asset oracles, use the preview functions (previewDeposit, previewWithdraw, etc.).

**Access Control**: Public view function

**Parameters**:
- `assets`: Amount of assets to convert

**Returns**: Equal amount of shares (1:1 conversion)

**Implementation**:
```solidity
function convertToShares(uint256 assets) public pure override returns (uint256) {
    return assets; // Always 1:1 - dynamic pricing requires context
}
```

**Note**: For context-aware conversions:
- Use `previewDeposit()` for deposit-context pricing (min(1, assetPrice))
- Use `previewWithdraw()` for withdraw-context pricing (max(1, assetPrice))

---

### convertToAssets(uint256 shares) → uint256

**Description**: Converts shares to assets at 1:1 ratio. This function always returns a 1:1 conversion because dynamic pricing requires operation context (deposit vs withdraw). For actual conversions with dynamic pricing based on asset oracles, use the preview functions (previewMint, previewRedeem, etc.).

**Access Control**: Public view function

**Parameters**:
- `shares`: Amount of shares to convert

**Returns**: Equal amount of assets (1:1 conversion)

**Implementation**:
```solidity
function convertToAssets(uint256 shares) public pure override returns (uint256) {
    return shares; // Always 1:1 - dynamic pricing requires context
}
```

**Note**: For context-aware conversions:
- Use `previewMint()` for mint-context pricing (min(1, assetPrice))
- Use `previewRedeem()` for redeem-context pricing (max(1, assetPrice))

---

### vaultSettings() → VaultSettings

**Description**: Returns vault settings from Controller as a struct

**Access Control**: Public view function

**Returns**: VaultSettings struct containing:
- `maxCapacity`: Maximum vault capacity
- `maxProportionality`: Maximum proportion of total protocol assets
- `minProportionality`: Minimum proportion of total protocol assets

**Implementation**:
```solidity
function vaultSettings() public view returns (VaultSettings memory) {
    return IController(controller).vaultSettings(address(this));
}
```

---

### vaultValue() → uint256

**Description**: Returns total value of vault assets in USD (18 decimals)

**Access Control**: Public view function

**Returns**: USD value of all vault assets

**Implementation**:
```solidity
function vaultValue() public view returns (uint256) {
    return totalAssets() * assetPrice() / 1e18;
}
```

---

### assetPrice() → uint256

**Description**: Returns price of underlying asset in USD (18 decimals) from Controller

**Access Control**: Public view function

**Returns**: Asset price from Controller's asset oracle system

**Implementation**:
```solidity
function assetPrice() public view returns (uint256) {
    return IController(controller).getAssetPrice(address(asset));
}
```

---

### maxDeposit(address receiver) → uint256

**Description**: Returns maximum amount of assets that can be deposited

**Access Control**: Public view function

**Parameters**:
- `receiver`: Address that would receive USDM shares

**Returns**: Maximum amount of assets that can be deposited

**Implementation**:
```solidity
function maxDeposit(address receiver) public view returns (uint256) {
    return IController(controller).maxDeposit(address(asset), receiver);
}
```

---

### maxMint(address receiver) → uint256

**Description**: Returns maximum amount of USDM shares that can be minted

**Access Control**: Public view function

**Parameters**:
- `receiver`: Address that would receive USDM shares

**Returns**: Maximum amount of USDM shares that can be minted

**Implementation**:
```solidity
function maxMint(address receiver) public view returns (uint256) {
    return IController(controller).maxMint(address(asset), receiver);
}
```

---

### maxWithdraw(address owner) → uint256

**Description**: Returns maximum amount of assets that can be withdrawn

**Access Control**: Public view function

**Parameters**:
- `owner`: Address that owns USDM shares

**Returns**: Maximum amount of assets that can be withdrawn (constrained by strategy liquidity)

**Implementation**:
```solidity
function maxWithdraw(address owner) public view returns (uint256) {
    uint256 controllerMax = IController(controller).maxWithdraw(address(asset), owner);
    uint256 vaultLiquidity = totalAssets(); // Available from vault + strategy
    return controllerMax > vaultLiquidity ? vaultLiquidity : controllerMax;
}
```

---

### maxRedeem(address owner) → uint256

**Description**: Returns maximum amount of USDM shares that can be redeemed

**Access Control**: Public view function

**Parameters**:
- `owner`: Address that owns USDM shares

**Returns**: Maximum amount of USDM shares that can be redeemed (constrained by strategy liquidity)

**Implementation**:
```solidity
function maxRedeem(address owner) public view returns (uint256) {
    uint256 controllerMax = IController(controller).maxRedeem(address(asset), owner);
    uint256 vaultLiquidity = totalAssets();
    uint256 maxByLiquidity = vaultLiquidity; // Direct asset amount, no conversion needed
    return controllerMax > maxByLiquidity ? maxByLiquidity : controllerMax;
}
```

---

### previewDeposit(uint256 assets) → uint256

**Description**: Previews amount of USDM shares for deposit using dynamic pricing

**Access Control**: Public view function

**Parameters**:
- `assets`: Amount of assets to deposit

**Returns**: Amount of USDM shares that would be minted

**Implementation**:
```solidity
function previewDeposit(uint256 assets) public view returns (uint256) {
    return IController(controller).previewDeposit(address(asset), assets);
}
```

---

### previewMint(uint256 shares) → uint256

**Description**: Previews amount of assets required to mint shares using dynamic pricing

**Access Control**: Public view function

**Parameters**:
- `shares`: Amount of USDM shares to mint

**Returns**: Amount of assets required

**Implementation**:
```solidity
function previewMint(uint256 shares) public view returns (uint256) {
    return IController(controller).previewMint(address(asset), shares);
}
```

---

### previewWithdraw(uint256 assets) → uint256

**Description**: Previews amount of USDM shares to burn for withdrawal using dynamic pricing

**Access Control**: Public view function

**Parameters**:
- `assets`: Amount of assets to withdraw

**Returns**: Amount of USDM shares that would be burned

**Implementation**:
```solidity
function previewWithdraw(uint256 assets) public view returns (uint256) {
    return IController(controller).previewWithdraw(address(asset), assets);
}
```

---

### previewRedeem(uint256 shares) → uint256

**Description**: Previews amount of assets for redeeming shares using dynamic pricing

**Access Control**: Public view function

**Parameters**:
- `shares`: Amount of USDM shares to redeem

**Returns**: Amount of assets that would be received

**Implementation**:
```solidity
function previewRedeem(uint256 shares) public view returns (uint256) {
    return IController(controller).previewRedeem(address(asset), shares);
}
```

---

### strategyDeposit(uint256 assets) → void

**Description**: Deposits assets from vault to the yield-generating strategy

**Access Control**: External, only callable by Controller or authorized vault manager

**Parameters**:
- `assets`: Amount of assets to deposit to strategy

**Preconditions**:
- Caller must be Controller or authorized vault manager
- Vault must have at least `assets` amount of unallocated balance
- Strategy must be active and accepting deposits

**Implementation Flow**:
1. Validates caller permissions
2. Checks vault has sufficient unallocated assets
3. Transfers assets from vault to strategy
4. Updates internal accounting for strategy allocation
5. Calls strategy.deposit() to deploy assets for yield

**State Changes**:
- Reduces vault's unallocated asset balance
- Increases strategy allocation tracking
- Strategy receives assets for yield generation

**Events**:
- `StrategyDeposit(assets)`

**Reverts**:
- `OnlyControllerOrManager()` - When caller lacks permissions
- `InsufficientVaultBalance()` - When vault has insufficient unallocated assets
- `StrategyDepositFailed()` - When strategy deposit operation fails

**Security Notes**:
- Only authorized entities can manage strategy allocations
- Maintains accurate accounting of vault vs strategy balances
- Strategy deposit failures are handled gracefully

---

### strategyWithdraw(uint256 assets) → void

**Description**: Withdraws assets from strategy back to vault's unallocated balance

**Access Control**: External, only callable by Controller or authorized vault manager

**Parameters**:
- `assets`: Amount of assets to withdraw from strategy

**Preconditions**:
- Caller must be Controller or authorized vault manager
- Strategy must have at least `assets` amount available for withdrawal
- Strategy must be operational and allow withdrawals

**Implementation Flow**:
1. Validates caller permissions
2. Checks strategy has sufficient assets available
3. Calls strategy.withdraw() to retrieve assets
4. Receives assets from strategy to vault
5. Updates internal accounting for strategy allocation
6. Increases vault's unallocated asset balance

**State Changes**:
- Increases vault's unallocated asset balance
- Decreases strategy allocation tracking
- Strategy releases assets back to vault

**Events**:
- `StrategyWithdraw(assets)`

**Reverts**:
- `OnlyControllerOrManager()` - When caller lacks permissions
- `InsufficientStrategyBalance()` - When strategy has insufficient assets
- `StrategyWithdrawFailed()` - When strategy withdrawal operation fails

**Security Notes**:
- Only authorized entities can manage strategy allocations
- Maintains accurate accounting of vault vs strategy balances
- Strategy withdrawal failures are handled gracefully

---

### rebalanceWithdraw(uint256 assets) → void

**Description**: Withdraws assets from vault to Controller for rebalancing operations, automatically withdrawing from strategy if vault's unallocated balance is insufficient

**Access Control**: External, only callable by Controller

**Parameters**:
- `assets`: Amount of assets to withdraw for rebalancing

**Preconditions**:
- Caller must be Controller
- Total vault assets (vault + strategy) must be at least `assets`
- Sufficient liquidity available across vault and strategy

**Implementation Flow**:
1. Validates caller is Controller
2. Checks vault's unallocated balance
3. If vault balance >= `assets`:
   - Transfers `assets` directly from vault to Controller
4. If vault balance < `assets`:
   - Calculates shortfall: `shortfall = assets - vaultBalance`
   - Withdraws `shortfall` from strategy to vault
   - Transfers full `assets` amount from vault to Controller
5. Updates internal accounting

**State Changes**:
- Reduces vault's unallocated asset balance
- May reduce strategy allocation if withdrawal needed
- Controller receives assets for rebalancing operations

**Events**:
- `StrategyWithdraw(shortfall)` - If strategy withdrawal was needed
- `RebalanceWithdraw(assets)` - For the rebalancing withdrawal operation

**Reverts**:
- `OnlyController()` - When caller is not Controller
- `InsufficientTotalAssets()` - When total vault+strategy assets < requested amount
- `StrategyWithdrawFailed()` - When required strategy withdrawal fails

**Security Notes**:
- Controller-only access prevents unauthorized asset withdrawals
- Cascading withdrawal logic ensures maximum liquidity utilization
- Maintains accurate accounting across vault and strategy balances
- Rebalancing operations are critical for protocol health

---

## 6. Security Considerations

### Access Control Matrix

**ERC7575 Vault Operations**:
- User: ✅ (deposit, mint, withdraw, redeem)
- Controller: ✅ (for pricing and share management)
- Strategy: ❌

**Strategy Management**:
- Vault Manager: ✅ (future feature)
- Controller: ✅
- User: ❌

### Known Risks & Mitigations

**Controller Dependency** (High):
- Risk: All operations depend on Controller
- Mitigation: Controller is upgradeable with timelock; multiple operation paths

**Dynamic Pricing Risk** (Medium):
- Risk: Oracle price manipulation could affect share calculations
- Mitigation: Controller implements oracle safety checks; price bounds validation

**Strategy Risk** (Medium):
- Risk: Strategy contracts could fail or be compromised
- Mitigation: Whitelisted Yearn strategies; withdrawal mechanisms; monitoring

**Asset Price Risk** (Medium):
- Risk: Asset depegging could affect dynamic conversion ratios
- Mitigation: Oracle monitoring; Controller-level pause mechanisms

### Invariants (Must Always Hold)

1. **ERC7575 User Access**: Users can directly call vault operations (deposit, mint, withdraw, redeem)
2. **Asset Conservation**: totalAssets() == vault balance + strategy balance
3. **Share Consistency**: share() returns USDM contract address
4. **Price Consistency**: assetPrice() returns Controller's oracle price
5. **Settings Alignment**: vaultSettings() matches Controller's vault configuration
6. **ERC7575 Compliance**: Vault operates as part of multi-asset setup with direct user access

## 7. Gas Optimization Notes

### Efficient Operations
- Minimal storage reads in view functions
- Batch strategy operations when possible
- Optimized asset transfer patterns
- Controller delegation reduces vault complexity

### Strategy Integration
- Automatic deposits to strategy reduce manual transactions
- Efficient withdrawal cascading (vault first, then strategy)

## 8. Deployment & Verification

### Deployment Checklist
- [ ] Deploy with correct asset, controller, share, and strategy addresses
- [ ] Verify immutable addresses are set correctly
- [ ] Test vault operations are accessible to users (direct ERC7575 access)
- [ ] Verify Controller integration works for pricing and share management
- [ ] Test strategy integration
- [ ] Confirm dynamic conversion ratios work properly via Controller
- [ ] Test asset transfer flows (vault handles transfers and Controller integration)
- [ ] Verify ERC7575 multi-asset compatibility with user access

## 9. Integration Notes

### Expected Callers
- Users (for ERC7575 vault operations: deposit, mint, withdraw, redeem)
- Controller (for pricing calculations and share management integration)
- Strategy (for yield operations)
- Direct user interaction enabled for ERC7575 functionality

### Dependencies
- Controller for all user-facing operations and dynamic pricing
- USDM for share token operations (minted/burned by Controller)
- Strategy for yield generation
- Asset contract for underlying token

### Key Changes from Previous Version
- **ERC7575 Multi-Asset Design**: Removed ERC4626 inheritance to work as part of multi-asset setup
- **Direct User Access**: All ERC7575 vault operations callable by users (deposit, mint, withdraw, redeem)
- **Controller Integration**: Controller provides pricing and share management, not access control
- **No ERC20 Functionality**: Vault doesn't implement token functionality, focuses on asset management
- **Simplified Architecture**: Removed convertToShares/convertToAssets functions
- **Dynamic Pricing**: All conversion functions integrate with Controller's oracle-based pricing
- **Asset Transfers**: Vault handles asset transfers with Controller for share operations
- **Struct Returns**: vaultSettings() returns structured data
- **Enhanced Strategy Management**: Comprehensive strategy operation specifications
