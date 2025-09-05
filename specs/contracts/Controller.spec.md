# Contract Specification: Controller

## 1. Overview

### Purpose
The Controller is the central hub of the USDM protocol, orchestrating all vault operations, rebalancing, yield distribution, and user interactions. It implements the core business logic for minting/redeeming USDM tokens through multiple collateral vaults with dynamic pricing ratios based on asset market prices. The dynamic pricing mechanism uses min(1, assetPrice) for deposits/mints and max(1, assetPrice) for withdrawals/redeems, maintaining proper risk controls and yield distribution to Layer 2 networks.

### Key Features
- [x] Central coordination of multiple collateral vaults (USDC, USDT, USDS)
- [x] Vault registry for managing multiple collateral vaults per asset
- [x] ERC4626-compliant operations with dynamic pricing ratios
- [x] Oracle-based asset pricing with min(1, price) for deposits and max(1, price) for withdrawals
- [x] Cross-vault rebalancing via UniswapV3Swapper
- [x] Automated yield distribution to L2 networks via YieldDistributor
- [x] Vault addition and removal management
- [x] Upgradeable implementation
- [x] Vault capacity and proportionality management
- [x] Protocol fee collection and management

## 2. Architecture

### Contract Hierarchy
```
IController (interface)
    ↑
Controller (UUPS Proxy implementation)
```

### External Dependencies
- **IUSDM**: Share token contract for minting/burning operations
- **IERC7575Vault**: Vault contracts managing individual collateral assets
- **IUniswapV3Swapper**: Cross-asset swapping for rebalancing operations
- **IYieldDistributor**: Cross-chain yield distribution to L2 networks
- **IPriceOracle**: Price oracles for asset pricing (Chainlink or equivalent) - one per asset
- **Ownable2Step**: Two-step ownership transfer
- **UUPSUpgradeable**: Upgradeable proxy pattern from OpenZeppelin

### Inheritance Tree
- `IController` - Core controller operations and vault management
- `Ownable2Step` - Secure ownership management
- `UUPSUpgradeable` - Upgradeable implementation pattern
- `ReentrancyGuardUpgradeable` - Reentrancy protection for state changes

## 3. Interface Definition

```solidity
interface IController {
    // Events
    event VaultAdded(address indexed vault, address indexed asset, uint256 maxCapacity, uint256 maxProportionality, uint256 minProportionality);
    event VaultRemoved(address indexed vault, address indexed asset);
    event VaultSettingsUpdated(address indexed vault, uint256 maxCapacity, uint256 maxProportionality, uint256 minProportionality);
    event AssetOracleUpdated(address indexed asset, address indexed oldOracle, address indexed newOracle);
    event Rebalanced(address indexed fromVault, address indexed toVault, uint256 fromAmount, uint256 toAmount);
    event YieldDistributed(uint256 totalYield, uint256 safetyBuffer, uint256 distributedAmount);
    event ProtocolFeeUpdated(uint256 oldFee, uint256 newFee);
    event FeeCollectorUpdated(address indexed oldFeeCollector, address indexed newFeeCollector);
    event FeesCollected(uint256 amount, address indexed feeCollector);
    event ChainConfigUpdated(uint256 indexed chainId, address receiver, bytes callback);
    event ChainConfigRemoved(uint256 indexed chainId);

    // Core View Functions
    function usdm() external view returns (address);
    function yieldDistributor() external view returns (address);
    function swapper() external view returns (address);
    function protocolFee() external view returns (uint256);
    function feeCollector() external view returns (address);
    function isVault(address vault) external view returns (bool);
    function vaults() external view returns (address[] memory);
    function getVaultsForAsset(address asset) external view returns (address[] memory);
    function vaultSettings(address vault) external view returns (VaultSettings memory);
    function vaultsValue() external view returns (uint256);
    function getAssetPrice(address asset) external view returns (uint256);
    function getAssetOracle(address asset) external view returns (address);

    // Admin Functions
    function addVault(address vault, VaultSettings calldata settings) external;
    function removeVault(address vault) external;
    function setVaultSettings(address vault, VaultSettings calldata settings) external;
    function setProtocolFee(uint256 newFee) external;
    function setChainConfig(uint256 chainId, address receiver, bytes calldata callback) external;
    function removeChainConfig(uint256 chainId) external;
    function setYieldDistributor(address newYieldDistributor) external;
    function setSwapper(address newSwapper) external;
    function setFeeCollector(address newFeeCollector) external;
    function setAssetOracle(address asset, address oracle) external;

    // Vault Management Functions
    function rebalance(address fromVault, uint256 fromAmount, address toVault, uint256 minToAmount) external;

    // Yield Distribution Functions
    function distributeYield(YieldDistribution[] calldata data, uint256 safetyBuffer) external;
    function retryDistribution(uint256 chainId) external;

    // ERC4626-like Functions
    function deposit(address asset, uint256 assets, address receiver) external returns (uint256 shares);
    function mint(address asset, uint256 shares, address receiver) external returns (uint256 assets);
    function withdraw(address asset, uint256 assets, address receiver, address owner) external returns (uint256 shares);
    function redeem(address asset, uint256 shares, address receiver, address owner) external returns (uint256 assets);
    function maxDeposit(address asset, address receiver) external view returns (uint256);
    function maxMint(address asset, address receiver) external view returns (uint256);
    function maxWithdraw(address asset, address owner) external view returns (uint256);
    function maxRedeem(address asset, address owner) external view returns (uint256);
    function previewDeposit(address asset, uint256 assets) external view returns (uint256);
    function previewMint(address asset, uint256 shares) external view returns (uint256);
    function previewWithdraw(address asset, uint256 assets) external view returns (uint256);
    function previewRedeem(address asset, uint256 shares) external view returns (uint256);

    struct YieldDistribution {
        uint256 chainId;
        uint256 share;
    }

    struct VaultSettings {
        bool active;
        uint200 maxCapacity;
        uint24 maxProportionality;
        uint24 minProportionality;
    }
}
```

## 4. State Variables

### Storage Layout
```solidity
address public usdm;                     // USDM token contract
address public yieldDistributor;         // Yield distribution contract
address public swapper;                  // UniswapV3 swapper contract
address public feeCollector;             // Fee collection contract/address

uint256 public protocolFee;              // Protocol fee in basis points

address[] public vaultsList;             // Array of all vault addresses
mapping(address vault => VaultSettings) public vaultSettings; // Vault configuration (includes active status)
mapping(address asset => address[]) public assetVaults; // Asset => vault addresses array
mapping(address asset => address oracle) public assetOracles; // Asset price oracles
mapping(uint256 chainId => ChainConfig) public chainConfigs; // L2 chain configurations

struct VaultSettings {
    bool active;               // Vault active status (replaces isVault mapping for gas efficiency)
    uint200 maxCapacity;       // Maximum vault capacity
    uint24 maxProportionality; // Maximum proportion of total assets
    uint24 minProportionality; // Minimum proportion of total assets
}

struct ChainConfig {
    address receiver;          // Receiver contract on L2
    bytes callback;            // LayerZero callback data
}
```

### Constants
```solidity
uint256 public constant MAX_PROTOCOL_FEE = 3000; // 30% maximum protocol fee
uint256 public constant BASIS_POINTS = 10000;    // 100% in basis points
```

## 5. Functions Specification

### Constructor / Initializer

```solidity
function initialize(
    address usdm_,
    address yieldDistributor_,
    address swapper_,
    address feeCollector_,
    address admin_
) external initializer
```

**Description**: Initializes the Controller contract with core dependencies

**Parameters**:
- `usdm_`: USDM token contract address
- `yieldDistributor_`: YieldDistributor contract address
- `swapper_`: UniswapV3Swapper contract address
- `feeCollector_`: Fee collector contract/address
- `admin_`: Admin address

**Validation**:
- All addresses must be non-zero
- Contracts must implement expected interfaces

**State Changes**:
- Sets core contract addresses
- Initializes ownership to admin
- Sets initial protocol fee to 0

---

### deposit(address asset, uint256 assets, address receiver) → uint256 shares

**Description**: Mints USDM shares based on asset price with min(1, price) ratio for assets deposited by vault

**Access Control**: External, only callable by vaults

**Parameters**:
- `asset`: Address of the asset being deposited
- `assets`: Amount of assets being deposited (for validation)
- `receiver`: Address to receive USDM shares

**Preconditions**:
- Caller must be a registered vault
- Asset must correspond to the calling vault's asset
- Vault must be below maxCapacity
- Deposit must not violate maxProportionality
- Asset price must be available from oracle

**Logic Flow**:
1. Validates caller is a registered vault
2. Validates asset matches the vault's configured asset
3. Fetches current asset price from asset's configured oracle
4. Calculates USDM shares using ratio = min(1, assetPrice)
5. Validates deposit limits and proportionality
6. Mints calculated USDM shares to receiver

**Returns**: Number of USDM shares minted (assets * min(1, assetPrice))

**Revert Conditions**:
- `VaultNotFound()`: If caller is not a registered vault
- `AssetMismatch()`: If asset doesn't correspond to calling vault
- `CapacityExceeded()`: If deposit would exceed vault maxCapacity
- `ProportionalityViolated()`: If deposit would violate maxProportionality
- `OracleFailure()`: If asset price cannot be retrieved from oracle
- `StalePrice()`: If oracle price is stale or invalid

---

### mint(address asset, uint256 shares, address receiver) → uint256 assets

**Description**: Calculates required assets and mints specific amount of USDM shares using min(1, price) ratio

**Access Control**: External, only callable by vaults

**Parameters**:
- `asset`: Address of the asset being deposited
- `shares`: Amount of USDM shares to mint
- `receiver`: Address to receive USDM shares

**Preconditions**:
- Caller must be a registered vault
- Asset must correspond to the calling vault
- Vault must be below maxCapacity
- Mint must not violate maxProportionality
- Asset price must be available from oracle

**State Changes**:
1. Validates caller is the vault for the given asset
2. Fetches current asset price from asset's configured oracle
3. Calculates required assets using ratio = min(1, assetPrice)
4. Validates deposit limits and proportionality
5. Mints USDM shares to receiver

**Returns**: Number of assets required for the mint (shares / min(1, assetPrice))

**Revert Conditions**:
- `VaultNotFound()`: If caller is not a registered vault
- `AssetMismatch()`: If asset doesn't correspond to calling vault
- `CapacityExceeded()`: If mint would exceed vault maxCapacity
- `ProportionalityViolated()`: If mint would violate maxProportionality
- `OracleFailure()`: If asset price cannot be retrieved from oracle
- `StalePrice()`: If oracle price is stale or invalid

---

### withdraw(address asset, uint256 assets, address receiver, address owner) → uint256 shares

**Description**: Burns USDM shares using max(1, price) ratio for assets being withdrawn by vault

**Access Control**: External, only callable by vaults

**Parameters**:
- `asset`: Address of the asset being withdrawn
- `assets`: Amount of assets being withdrawn
- `receiver`: Address to receive withdrawn assets (handled by vault)
- `owner`: Owner of the USDM shares to burn

**Preconditions**:
- Caller must be a registered vault
- Asset must correspond to the calling vault
- Owner must have sufficient USDM balance
- Withdrawal must not violate minProportionality
- Vault must have sufficient liquidity
- Asset price must be available from oracle

**State Changes**:
1. Validates caller is the vault for the given asset
2. Fetches current asset price from asset's configured oracle
3. Calculates USDM shares to burn using ratio = max(1, assetPrice)
4. Burns calculated USDM shares from owner
5. Validates proportionality limits

**Returns**: Number of USDM shares burned (assets * max(1, assetPrice))

**Revert Conditions**:
- `VaultNotFound()`: If caller is not a registered vault
- `AssetMismatch()`: If asset doesn't correspond to calling vault
- `InsufficientBalance()`: If owner doesn't have enough USDM balance
- `ProportionalityViolated()`: If withdrawal would violate minProportionality
- `InsufficientLiquidity()`: If vault doesn't have enough assets
- `OracleFailure()`: If asset price cannot be retrieved from oracle
- `StalePrice()`: If oracle price is stale or invalid

---

### redeem(address asset, uint256 shares, address receiver, address owner) → uint256 assets

**Description**: Burns USDM shares and calculates corresponding assets using max(1, price) ratio for vault withdrawal

**Access Control**: External, only callable by vaults

**Parameters**:
- `asset`: Address of the asset to receive
- `shares`: Amount of USDM shares to redeem
- `receiver`: Address to receive withdrawn assets (handled by vault)
- `owner`: Owner of the USDM shares to burn

**Preconditions**:
- Caller must be a registered vault
- Asset must correspond to the calling vault
- Owner must have sufficient USDM balance
- Redemption must not violate minProportionality
- Vault must have sufficient liquidity
- Asset price must be available from oracle

**State Changes**:
1. Validates caller is the vault for the given asset
2. Fetches current asset price from asset's configured oracle
3. Burns USDM shares from owner
4. Calculates corresponding assets using ratio = max(1, assetPrice)
5. Validates proportionality limits

**Returns**: Number of assets to withdraw (shares / max(1, assetPrice))

**Revert Conditions**:
- `VaultNotFound()`: If caller is not a registered vault
- `AssetMismatch()`: If asset doesn't correspond to calling vault
- `InsufficientBalance()`: If owner doesn't have enough USDM balance
- `ProportionalityViolated()`: If redemption would violate minProportionality
- `InsufficientLiquidity()`: If vault doesn't have enough assets
- `OracleFailure()`: If asset price cannot be retrieved from oracle
- `StalePrice()`: If oracle price is stale or invalid

---

### rebalance(address fromVault, uint256 fromAmount, address toVault, uint256 minToAmount) → void

**Description**: Rebalances assets between vaults via swapping to maintain target proportions

**Access Control**: External, only callable by admin/authorized rebalancer

**Parameters**:
- `fromVault`: Source vault to withdraw from
- `fromAmount`: Amount to withdraw from source vault
- `toVault`: Destination vault to deposit to
- `minToAmount`: Minimum amount expected after swap (ignored for same-asset transfers)

**Preconditions**:
- Both vaults must exist and be registered
- Source vault has sufficient liquidity
- Rebalancing is within proportionality targets

**Logic Flow**:
1. Withdraws assets from source vault via rebalanceWithdraw()
2. If vaults have same asset: directly transfers assets to destination vault
3. If vaults have different assets: swaps assets via UniswapV3Swapper
4. Deposits resulting assets to destination vault

**State Changes**:
1. Withdraws assets from source vault
2. Swaps assets via UniswapV3Swapper (only if different assets)
3. Deposits assets to destination vault

**Events**:
- `Rebalanced(fromVault, toVault, fromAmount, toAmount)`

**Security Notes**:
- Enables asset migration between vaults of the same asset without swapping
- Supports cross-asset rebalancing via UniswapV3Swapper
- Used for vault migrations and proportionality management

---

### distributeYield(YieldDistribution[] calldata data, uint256 safetyBuffer) → void

**Description**: Distributes accrued yield to L2 networks proportionally

**Access Control**: External, only callable by admin

**Parameters**:
- `data`: Array of chain distributions with chainId and share percentage
- `safetyBuffer`: Amount to keep as safety buffer (not distributed)

**Preconditions**:
- Total shares must equal 10000 (100%)
- All chainIds must be configured
- Sufficient yield available for distribution

**State Changes**:
1. Calculates total yield across all vaults
2. Mints new USDM equal to (yield - safetyBuffer)
3. Calls YieldDistributor.distributeYield

**Events**:
- `YieldDistributed(totalYield, safetyBuffer, distributedAmount)`

---

### setFeeCollector(address newFeeCollector) → void

**Description**: Updates the fee collector address for protocol fee collection

**Access Control**: External, only callable by admin

**Parameters**:
- `newFeeCollector`: New fee collector contract/address

**Preconditions**:
- New fee collector must be non-zero address
- Caller must be admin

**State Changes**:
1. Validates new fee collector address
2. Updates fee collector address
3. Emits FeeCollectorUpdated event

**Events**:
- `FeeCollectorUpdated(oldFeeCollector, newFeeCollector)`

---

### getAssetPrice(address asset) → uint256

**Description**: Returns the current USD price of an asset from the asset's configured oracle

**Access Control**: External view function

**Parameters**:
- `asset`: Address of the asset to get price for

**Returns**: Asset price in USD with 18 decimals (e.g., 1.05e18 for $1.05)

**Implementation**:
1. Looks up the oracle address for the given asset from assetOracles mapping
2. Fetches price from the asset's configured price oracle (Chainlink)
3. Returns the asset price

**Security Notes**:
- View function with no state changes
- Used for calculating dynamic mint/burn ratios
- Price staleness and validity checks should be implemented
- Each asset has a dedicated oracle configuration

---

### getAssetOracle(address asset) → address

**Description**: Returns the oracle address configured for a specific asset

**Access Control**: External view function

**Parameters**:
- `asset`: Address of the asset to get oracle for

**Returns**: Address of the price oracle contract for the asset

**Implementation**: Returns the oracle address from assetOracles mapping

---

### setAssetOracle(address asset, address oracle) → void

**Description**: Sets or updates the price oracle for a specific asset

**Access Control**: External, only callable by admin

**Parameters**:
- `asset`: Address of the asset to configure
- `oracle`: Address of the price oracle contract

**Preconditions**:
- Oracle address must be non-zero
- Oracle must implement expected interface
- Caller must be admin

**State Changes**:
1. Validates oracle address and interface
2. Updates assetOracles mapping
3. Emits AssetOracleUpdated event

**Events**:
- `AssetOracleUpdated(asset, oldOracle, newOracle)`

---

### addVault(address vault, VaultSettings calldata settings) → void

**Description**: Adds a pre-deployed vault to the Controller's registry

**Access Control**: External, only callable by admin

**Parameters**:
- `vault`: Address of the vault contract to add
- `settings`: Vault configuration settings

**Preconditions**:
- Vault address must be non-zero
- Vault must not already be registered
- Vault must implement IERC7575Vault interface
- Vault's asset must have configured oracle
- Caller must be admin

**Logic Flow**:
1. Validates vault is not already registered
2. Validates vault contract implements IERC7575Vault interface
3. Gets vault's asset from vault.asset() call
4. Validates asset has configured oracle
5. Validates settings are within bounds
6. Adds vault to registry and mappings

**State Changes**:
1. Adds vault to vaultsList array
2. Sets vaultSettings[vault] to provided settings with active = true
3. Sets vaultAssets[vault] to vault's asset
4. Adds vault to assetVaults[asset] array

**Events**:
- `VaultAdded(vault, asset, maxCapacity, maxProportionality, minProportionality)`

**Reverts**:
- `VaultAlreadyExists()` - When vault is already registered
- `InvalidVault()` - When vault doesn't implement IERC7575Vault
- `OracleNotConfigured()` - When vault's asset has no oracle
- `InvalidSettings()` - When vault settings are invalid

**Security Notes**:
- Multiple vaults per asset are allowed
- Vault must be pre-deployed and functional
- Asset oracle must be configured before adding vault

---

### removeVault(address vault) → void

**Description**: Removes an empty vault from the Controller's registry

**Access Control**: External, only callable by admin

**Parameters**:
- `vault`: Address of the vault to remove

**Preconditions**:
- Vault must exist and be registered
- Vault must be completely empty (totalAssets() == 0)
- Caller must be admin

**Logic Flow**:
1. Validates vault exists in registry
2. Checks vault is empty via totalAssets() call
3. Gets vault's asset from vaultAssets mapping
4. Removes vault from all mappings and arrays
5. Removes vault from asset's vault list

**State Changes**:
1. Removes vault from vaultsList array
2. Deletes vaultSettings[vault]
3. Deletes vaultAssets[vault]
4. Removes vault from assetVaults[asset] array

**Events**:
- `VaultRemoved(vault, asset)`

**Reverts**:
- `VaultNotFound()` - When vault is not registered
- `VaultNotEmpty()` - When vault still has assets

**Security Notes**:
- Only empty vaults can be removed
- Ensures no assets are lost during removal
- Asset migration should be done via rebalancing before removal

---

### getVaultsForAsset(address asset) → address[]

**Description**: Returns all vault addresses for a specific asset

**Access Control**: External view function

**Parameters**:
- `asset`: Address of the asset to query

**Returns**: Array of vault addresses for the asset

**Implementation**: Returns assetVaults[asset]

**Usage**: Used to get all vaults managing a specific asset

---

### isVault(address vault) → bool

**Description**: Checks if an address is a registered and active vault

**Access Control**: External view function

**Parameters**:
- `vault`: Address to check

**Returns**: True if the vault is registered and active, false otherwise

**Implementation**: Returns vaultSettings[vault].active

**Usage**: Used to verify if an address is a valid, active vault in the registry

---

### previewDeposit(address asset, uint256 assets) → uint256

**Description**: Previews the amount of USDM shares that would be minted for a given asset deposit using min(1, price) ratio

**Access Control**: External view function

**Parameters**:
- `asset`: Address of the asset being deposited
- `assets`: Amount of assets to deposit

**Returns**: Number of USDM shares that would be minted (assets * min(1, assetPrice))

**Implementation**:
1. Looks up the oracle address for the given asset from assetOracles mapping
2. Fetches current asset price from asset's configured oracle
3. Calculates shares using ratio = min(1, assetPrice)
4. Returns assets * min(1, assetPrice)

---

### previewMint(address asset, uint256 shares) → uint256

**Description**: Previews the amount of assets required to mint specific USDM shares using min(1, price) ratio

**Access Control**: External view function

**Parameters**:
- `asset`: Address of the asset being deposited
- `shares`: Amount of USDM shares to mint

**Returns**: Number of assets required for the mint (shares / min(1, assetPrice))

**Implementation**:
1. Looks up the oracle address for the given asset from assetOracles mapping
2. Fetches current asset price from asset's configured oracle
3. Calculates required assets using ratio = min(1, assetPrice)
4. Returns shares / min(1, assetPrice)

---

### previewWithdraw(address asset, uint256 assets) → uint256

**Description**: Previews the amount of USDM shares that would be burned for a given asset withdrawal using max(1, price) ratio

**Access Control**: External view function

**Parameters**:
- `asset`: Address of the asset being withdrawn
- `assets`: Amount of assets to withdraw

**Returns**: Number of USDM shares that would be burned (assets * max(1, assetPrice))

**Implementation**:
1. Looks up the oracle address for the given asset from assetOracles mapping
2. Fetches current asset price from asset's configured oracle
3. Calculates shares to burn using ratio = max(1, assetPrice)
4. Returns assets * max(1, assetPrice)

---

### previewRedeem(address asset, uint256 shares) → uint256

**Description**: Previews the amount of assets that would be received for redeeming USDM shares using max(1, price) ratio

**Access Control**: External view function

**Parameters**:
- `asset`: Address of the asset to receive
- `shares`: Amount of USDM shares to redeem

**Returns**: Number of assets that would be received (shares / max(1, assetPrice))

**Implementation**:
1. Looks up the oracle address for the given asset from assetOracles mapping
2. Fetches current asset price from asset's configured oracle
3. Calculates assets to receive using ratio = max(1, assetPrice)
4. Returns shares / max(1, assetPrice)

---

### maxDeposit(address asset, address receiver) → uint256

**Description**: Returns the maximum amount of assets that can be deposited for a given receiver

**Access Control**: External view function

**Parameters**:
- `asset`: Address of the asset being deposited
- `receiver`: Address that would receive USDM shares

**Returns**: Maximum amount of assets that can be deposited

**Implementation**:
1. Checks if asset has corresponding vault
2. Calculates remaining vault capacity
3. Calculates proportionality limits based on maxProportionality
4. Returns minimum of capacity and proportionality limits

---

### maxMint(address asset, address receiver) → uint256

**Description**: Returns the maximum amount of USDM shares that can be minted for a given receiver

**Access Control**: External view function

**Parameters**:
- `asset`: Address of the asset being deposited
- `receiver`: Address that would receive USDM shares

**Returns**: Maximum amount of USDM shares that can be minted

**Implementation**:
1. Calls maxDeposit to get maximum asset deposit
2. Uses previewDeposit to convert to shares with current pricing
3. Returns maximum mintable shares

---

### maxWithdraw(address asset, address owner) → uint256

**Description**: Returns the maximum amount of assets that can be withdrawn by an owner

**Access Control**: External view function

**Parameters**:
- `asset`: Address of the asset to withdraw
- `owner`: Address that owns USDM shares

**Returns**: Maximum amount of assets that can be withdrawn

**Implementation**:
1. Gets owner's USDM balance
2. Uses previewRedeem to convert to assets with current pricing
3. Checks vault liquidity constraints
4. Checks proportionality limits (minProportionality)
5. Returns minimum of all constraints

---

### maxRedeem(address asset, address owner) → uint256

**Description**: Returns the maximum amount of USDM shares that can be redeemed by an owner

**Access Control**: External view function

**Parameters**:
- `asset`: Address of the asset to receive
- `owner`: Address that owns USDM shares

**Returns**: Maximum amount of USDM shares that can be redeemed

**Implementation**:
1. Gets owner's USDM balance
2. Checks vault liquidity constraints
3. Checks proportionality limits (minProportionality)
4. Returns minimum of balance and operational constraints

---

## 6. Security Considerations

### Access Control Matrix

**Admin Functions**:
- Admin: ✅
- User: ❌
- Vault: ❌

**ERC4626 Operations**:
- Admin: ❌
- User: ❌
- Vault: ✅

**Rebalancing**:
- Authorized Rebalancer: ✅
- User: ❌

### Known Risks & Mitigations

**Centralized Control** (Medium):
- Risk: Admin has significant control over protocol operations
- Mitigation: Multi-sig admin; proper access controls

**Fee Collection Manipulation** (Low):
- Risk: Malicious fee collector could drain accumulated fees
- Mitigation: Admin can update fee collector; transparent fee collection logic

**Rebalancing Manipulation** (Medium):
- Risk: Malicious rebalancing could drain vaults
- Mitigation: Authorized rebalancers only; slippage protection; monitoring

**Yield Distribution Failure** (Low):
- Risk: Failed L2 distributions could lock yield
- Mitigation: Retry mechanism; pending distribution tracking

**Oracle Price Manipulation** (High):
- Risk: Malicious or incorrect oracle prices could affect mint/burn ratios
- Mitigation: Price staleness checks; multiple oracle sources; deviation bounds; emergency pause

**Oracle Availability** (Medium):
- Risk: Oracle downtime could halt deposits/withdrawals
- Mitigation: Fallback oracle sources; emergency override mechanisms

### Invariants (Must Always Hold)

1. **Dynamic Supply Conservation**: Total USDM supply reflects vault assets adjusted by oracle pricing
2. **Capacity Limits**: No vault exceeds its maximum capacity
3. **Proportionality**: Vault proportions stay within configured bounds
4. **Yield Backing**: All distributed yield is backed by vault appreciation
5. **Price Bounds**: Oracle prices are within acceptable deviation from market rates
6. **Fee Consistency**: Collected fees are properly accounted for and transferred
7. **Multiple Vaults Per Asset**: Assets can have multiple vaults for diversified strategies
8. **Vault Registry Integrity**: All vaults are properly registered and tracked by Controller
9. **Removal Safety**: Only empty vaults can be removed from the registry

## 7. Gas Optimization Notes

### Efficient Storage
- Packed structs for vault and chain settings
- Minimal external calls in critical paths
- Batch operations for multiple vault interactions
- Cache oracle prices within transaction blocks

## 8. Deployment & Verification

### Deployment Checklist
- [ ] Deploy Controller implementation contract
- [ ] Deploy UUPS proxy
- [ ] Initialize with correct addresses (including fee collector)
- [ ] Configure multi-sig admin
- [ ] Deploy and register initial vaults for supported assets
- [ ] Configure vault settings for each vault
- [ ] Set up asset oracles for each supported asset
- [ ] Set up fee collector address
- [ ] Test asset-specific oracle price feeds
- [ ] Test fee collection mechanism
- [ ] Test vault addition and removal
- [ ] Test rebalancing between vaults of same asset
- [ ] Test upgrade mechanism

## 9. Integration Notes

### Expected Callers
- Vault contracts (for ERC4626 delegation)
- Admin (for configuration and management)
- Yield harvesters (for distribution)
- Authorized rebalancers (for cross-vault operations)

### Dependencies
- USDM contract for share minting/burning
- Pre-deployed vault contracts for asset management
- UniswapV3Swapper for cross-asset rebalancing
- YieldDistributor for cross-chain operations
- Asset-specific Price Oracles for dynamic pricing ratios
- Fee Collector for protocol fee management
