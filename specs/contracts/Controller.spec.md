# Contract Specification: Controller

## 1. Overview

### Purpose
The Controller is the central coordination hub of the protocol, implementing core business logic for asset-to-share conversion and protocol operations. It provides a modular architecture with specialized manager contracts handling different aspects like price feeds, vault management, and yield distribution. The Controller is called by vault contracts to perform conversion calculations and share token operations, while vaults handle actual asset transfers.

### Key Features
- [x] Modular architecture with specialized manager contracts
- [x] Asset-to-share conversion logic with dynamic pricing
- [x] Share token (IGenericShare) minting and burning operations
- [x] Price feed management with staleness protection
- [x] Vault registration and settings management with linked list storage
- [x] Protocol configuration management (safety buffer, slippage limits, rewards)
- [x] Emergency pause functionality for protocol protection
- [x] Cross-asset rebalancing coordination with slippage protection
- [x] Yield distribution management with safety buffer deduction
- [x] Rewards processing, claiming, and selling functionality
- [x] Role-based access control with multiple permission levels
- [x] Vault capacity and proportionality limit enforcement

## 2. Architecture

### Contract Hierarchy
```
IController (interface)
    ↑ implements
Controller (multi-inheritance implementation)
    ↑ inherits from
├── PriceFeedManager (asset price oracle management)
├── VaultManager (vault registration and lifecycle management)
├── ConfigManager (protocol configuration including safety buffer, slippage limits, and rewards settings)
├── PeripheryManager (swapper and yield distributor integration)
├── AccountingLogic (asset-to-share conversion calculations)
├── RebalancingManager (cross-vault asset rebalancing with slippage protection)
├── VaultLimitsLogic (vault capacity and proportionality limit enforcement)
├── YieldManager (yield distribution coordination and management)
├── EmergencyManager (emergency pause and safety buffer skip functionality)
└── RewardsManager (rewards processing, claiming, and selling functionality)
    ↑ all inherit from
BaseController (shared state variables, constants, and access control foundation)
    ↑ inherits from
├── AccessControlUpgradeable (OpenZeppelin role-based access control)
└── ReentrancyGuardTransientUpgradeable (OpenZeppelin reentrancy protection)
```

### External Dependencies
- **IGenericShare**: Share token contract for minting/burning operations
- **IControlledVault**: Vault contracts managing individual collateral assets (ERC7575-compliant)
- **ISwapper**: Cross-asset swapping for rebalancing operations
- **IYieldDistributor**: Cross-chain yield distribution to L2 networks
- **IChainlinkAggregatorLike**: Price oracles for asset pricing - one per asset
- **AccessControlUpgradeable**: Role-based access control from OpenZeppelin
- **ReentrancyGuardTransientUpgradeable**: Reentrancy protection from OpenZeppelin

### Inheritance Tree
The Controller uses a modular architecture with multiple manager contracts:
- `IController` - Core controller operations interface
- `PriceFeedManager` - Asset price feed management
- `VaultManager` - Vault registration, removal, and settings management
- `ConfigManager` - Protocol configuration including safety buffer, slippage limits, and rewards management
- `PeripheryManager` - Integration with swapper and yield distributor
- `RebalancingManager` - Cross-vault asset rebalancing with slippage protection
- `AccountingLogic` - Asset-to-share conversion calculations
- `VaultLimitsLogic` - Vault capacity and proportionality limit enforcement
- `YieldManager` - Yield distribution coordination
- `EmergencyManager` - Emergency pause functionality
- `RewardsManager` - Rewards processing, claiming, and selling functionality
- `BaseController` - Shared state variables, constants, and access control
- `AccessControlUpgradeable` - Role-based permissions
- `ReentrancyGuardTransientUpgradeable` - Reentrancy protection

## 3. Interface Definition

The Controller implements the `IController` interface which defines the core functionality for asset-to-share conversion calculations and share token operations.

**Interface Specification**: See [IController Interface Specification](./interfaces/IController.spec.md) for detailed interface documentation.

**Key Interface Groups**:
- **Core ERC4626-like Operations**: deposit, mint, withdraw, redeem
- **Preview Functions**: previewDeposit, previewMint, previewWithdraw, previewRedeem
- **Limit Functions**: maxDeposit, maxMint, maxWithdraw, maxRedeem
- **Informational Functions**: vaultFor, share

## 4. State Variables

### Storage Layout
```solidity
// BaseController inherited state
bool public paused;                      // Emergency pause state
bool public skipNextRebalanceSafetyBufferCheck; // Flag to skip safety buffer check on next rebalance
IGenericShare internal _share;              // Share token contract

// Price feed management
mapping(address asset => PriceFeed) public priceFeeds; // Asset price feeds

// Vault management
mapping(address vault => VaultSettings) public vaultSettings; // Vault configuration settings
mapping(address asset => address) internal _vaultFor; // Main vault for each asset
mapping(address vault => address nextVault) internal _vaults; // Linked list of vaults
uint8 internal _vaultsCount;             // Total number of registered vaults

// Configuration management
address public rewardsCollector;         // Address that collects rewards from yield optimization
mapping(address => bool) public isRewardAsset; // Mapping of tokens approved as reward assets
uint256 public safetyBufferYieldDeduction; // Safety buffer deducted from yield
uint16 public maxProtocolRebalanceSlippage; // Maximum slippage for rebalancing (basis points)

// Periphery integration
ISwapper internal _swapper;              // Token swapper contract
IYieldDistributor internal _yieldDistributor; // Yield distribution contract

struct PriceFeed {
    IChainlinkAggregatorLike feed;       // Chainlink-compatible price feed
    uint24 heartbeat;                    // Maximum staleness allowed (seconds)
}

struct VaultSettings {
    uint224 maxCapacity;                 // Maximum vault capacity
    uint16 minProportionality;           // Minimum proportion of total assets (basis points)
    uint16 maxProportionality;           // Maximum proportion of total assets (basis points)
}
```

### Constants
```solidity
// Base constants
uint256 public constant MAX_BPS = 10_000;           // 100% in basis points
address public constant SENTINEL_VAULTS = address(0x1); // Linked list sentinel

// Price feed management constants
uint256 public constant HEARTBEAT_BUFFER = 1 minutes; // Price feed heartbeat buffer
uint8 public constant NORMALIZED_PRICE_DECIMALS = 18; // Normalized price decimals

// Accounting logic constants
uint256 public constant SHARE_MINT_PRICE = 1 * 10 ** NORMALIZED_PRICE_DECIMALS; // Fixed share mint price (1.0)
uint256 public constant ASSET_DEPOSIT_MAX_PRICE = 1 * 10 ** NORMALIZED_PRICE_DECIMALS; // Max price cap for deposits
uint256 public constant ASSET_REDEMPTION_MIN_PRICE = 1 * 10 ** NORMALIZED_PRICE_DECIMALS; // Min price floor for redemptions

// Role constants from various manager contracts
bytes32 public constant VAULT_MANAGER_ROLE = keccak256("VAULT_MANAGER_ROLE");
bytes32 public constant PRICE_FEED_MANAGER_ROLE = keccak256("PRICE_FEED_MANAGER_ROLE");
bytes32 public constant EMERGENCY_MANAGER_ROLE = keccak256("EMERGENCY_MANAGER_ROLE");
bytes32 public constant PERIPHERY_MANAGER_ROLE = keccak256("PERIPHERY_MANAGER_ROLE");
bytes32 public constant REBALANCING_MANAGER_ROLE = keccak256("REBALANCING_MANAGER_ROLE");
bytes32 public constant CONFIG_MANAGER_ROLE = keccak256("CONFIG_MANAGER_ROLE");
bytes32 public constant YIELD_MANAGER_ROLE = keccak256("YIELD_MANAGER_ROLE");
bytes32 public constant REWARDS_MANAGER_ROLE = keccak256("REWARDS_MANAGER_ROLE");

// OpenZeppelin AccessControl constants
bytes32 public constant DEFAULT_ADMIN_ROLE = bytes32(0); // Root admin role from AccessControl
```

## 5. Functions Specification

### Constructor / Initializer

```solidity
function initialize(
    address admin,
    IGenericShare share_,
    address rewardsCollector_,
    ISwapper swapper_,
    IYieldDistributor yieldDistributor_
) external initializer
```

**Description**: Initializes the Controller contract with core dependencies

**Parameters**:
- `admin`: Admin address that will receive DEFAULT_ADMIN_ROLE
- `share_`: IGenericShare contract instance for share token operations
- `rewardsCollector_`: Address that will collect rewards from yield optimization
- `swapper_`: Swapper contract for cross-asset rebalancing
- `yieldDistributor_`: YieldDistributor contract for yield distribution

**Validation**:
- Admin address must be non-zero
- Share contract address must be non-zero
- All other addresses should be valid contracts

**State Changes**:
- Grants DEFAULT_ADMIN_ROLE to admin
- Sets share contract reference
- Initializes all manager components
- Sets initial rewards collector

---

### deposit(uint256 normalizedAssets, address receiver) → uint256 shares

**Description**: Mints share tokens based on normalized asset amounts deposited by main vaults

**Access Control**: External, only callable by main vaults when not paused

**Parameters**:
- `normalizedAssets`: Amount of normalized assets being deposited by the vault
- `receiver`: Address to receive the minted share tokens

**Preconditions**:
- Caller must be a registered main vault for its asset
- Protocol must not be paused
- Deposit must not exceed maximum deposit limit
- Caller must have sufficient capacity and proportionality limits

**Logic Flow**:
1. Validates caller is the main vault for its asset
2. Calculates vaults overview (without total value calculation for efficiency)
3. Validates deposit doesn't exceed maximum deposit limit
4. Calculates shares to mint using asset deposit price and share deposit price
5. Mints calculated share tokens to receiver

**Returns**: Number of share tokens minted (using floor rounding)

**Revert Conditions**:
- `Controller_CallerNotVault()`: If caller is not a registered vault
- `Controller_CallerNotMainVault()`: If caller is not the main vault for its asset
- `Controller_DepositExceedsMax()`: If deposit would exceed maximum deposit limit
- `EmergencyManager_ControllerPaused()`: If protocol is currently paused (via `notPaused` modifier)

---

### mint(uint256 shares, address receiver) → uint256 normalizedAssets

**Description**: Calculates required normalized assets and mints specific amount of share tokens

**Access Control**: External, only callable by main vaults when not paused

**Parameters**:
- `shares`: Amount of share tokens to mint
- `receiver`: Address to receive the minted share tokens

**Preconditions**:
- Caller must be a registered main vault for its asset
- Protocol must not be paused
- Required assets must not exceed maximum deposit limit

**Logic Flow**:
1. Validates caller is the main vault for its asset
2. Calculates vaults overview (without total value calculation for efficiency)
3. Calculates required normalized assets using asset deposit price and share deposit price (ceiling rounding)
4. Validates required assets don't exceed maximum deposit limit
5. Mints share tokens to receiver

**Returns**: Number of normalized assets required for the mint (using ceiling rounding)

**Revert Conditions**:
- `Controller_CallerNotVault()`: If caller is not a registered vault
- `Controller_CallerNotMainVault()`: If caller is not the main vault for its asset
- `Controller_MintExceedsMax()`: If required assets would exceed maximum deposit limit
- `EmergencyManager_ControllerPaused()`: If protocol is currently paused (via `notPaused` modifier)

---

### withdraw(uint256 normalizedAssets, address spender, address owner) → uint256 shares

**Description**: Burns share tokens for normalized asset withdrawal by vaults

**Access Control**: External, only callable by vaults when not paused

**Parameters**:
- `normalizedAssets`: Amount of normalized assets being withdrawn
- `spender`: Address authorized to spend the owner's shares
- `owner`: Address that owns the share tokens to burn

**Preconditions**:
- Caller must be a registered vault
- Protocol must not be paused
- Withdrawal must not exceed maximum withdrawal limit
- Owner must have sufficient share balance

**Logic Flow**:
1. Validates caller is a registered vault
2. Calculates vaults overview (with total value calculation for share pricing)
3. Validates withdrawal doesn't exceed maximum withdrawal limit
4. Calculates shares to burn using asset redemption price and share redemption price (ceiling rounding)
5. Validates owner has sufficient share balance
6. Burns calculated share tokens from owner

**Returns**: Number of share tokens burned (using ceiling rounding)

**Revert Conditions**:
- `Controller_CallerNotVault()`: If caller is not a registered vault
- `Controller_WithdrawExceedsMax()`: If withdrawal exceeds maximum limit or owner balance
- `EmergencyManager_ControllerPaused()`: If protocol is currently paused (via `notPaused` modifier)

---

### redeem(uint256 shares, address spender, address owner) → uint256 normalizedAssets

**Description**: Burns share tokens and calculates corresponding normalized assets for vault withdrawal

**Access Control**: External, only callable by vaults when not paused

**Parameters**:
- `shares`: Amount of share tokens to burn
- `spender`: Address authorized to spend the owner's shares
- `owner`: Address that owns the share tokens to burn

**Preconditions**:
- Caller must be a registered vault
- Protocol must not be paused
- Owner must have sufficient share balance
- Redemption must not exceed maximum withdrawal limit

**Logic Flow**:
1. Validates caller is a registered vault
2. Calculates vaults overview (with total value calculation for share pricing)
3. Validates owner has sufficient share balance
4. Calculates corresponding normalized assets using asset redemption price and share redemption price
5. Validates assets don't exceed maximum withdrawal limit
6. Burns share tokens from owner

**Returns**: Number of normalized assets to withdraw (using floor rounding)

**Revert Conditions**:
- `Controller_CallerNotVault()`: If caller is not a registered vault
- `Controller_RedeemExceedsMax()`: If redemption exceeds owner balance or withdrawal limits
- `EmergencyManager_ControllerPaused()`: If protocol is currently paused (via `notPaused` modifier)

---

### share() → address

**Description**: Returns the address of the IGenericShare contract

**Access Control**: External view function

**Parameters**: None

**Returns**: Address of the share token contract

---

### vaultFor(address asset) → address

**Description**: Returns the main vault address for a given asset

**Access Control**: External view function

**Parameters**:
- `asset`: Address of the asset to query

**Returns**: Address of the main vault for the specified asset

**Usage**: Used to identify the primary vault responsible for a specific asset

---

### maxDeposit(address receiver) → uint256

**Description**: Returns the maximum amount of normalized assets that can be deposited

**Access Control**: External view function, only callable by main vaults

**Parameters**:
- `receiver`: Address that would receive the minted shares (parameter ignored in current implementation)

**Returns**: Maximum amount of normalized assets that can be deposited

---

### maxMint(address receiver) → uint256

**Description**: Returns the maximum amount of share tokens that can be minted

**Access Control**: External view function, only callable by main vaults

**Parameters**:
- `receiver`: Address that would receive the minted shares (parameter ignored in current implementation)

**Returns**: Maximum amount of share tokens that can be minted

---

### maxWithdraw(address owner, uint256 availableAssets) → uint256

**Description**: Returns the maximum amount of normalized assets that can be withdrawn by an owner

**Access Control**: External view function, only callable by vaults

**Parameters**:
- `owner`: Address that owns the share tokens
- `availableAssets`: Amount of assets currently available in the calling vault

**Returns**: Maximum amount of normalized assets that can be withdrawn

---

### maxRedeem(address owner, uint256 availableAssets) → uint256

**Description**: Returns the maximum amount of share tokens that can be redeemed by an owner

**Access Control**: External view function, only callable by vaults

**Parameters**:
- `owner`: Address that owns the share tokens
- `availableAssets`: Amount of assets currently available in the calling vault

**Returns**: Maximum amount of share tokens that can be redeemed

---

### rebalance(address fromVault, uint256 fromAmount, address toVault, uint256 minToAmount, bytes calldata swapperData)

**Description**: Rebalances assets from one vault to another, with optional asset swapping and comprehensive slippage protection

**Parameters**:
- `fromVault`: The address of the vault to withdraw assets from
- `fromAmount`: The amount of assets to withdraw from the source vault
- `toVault`: The address of the vault to deposit assets to
- `minToAmount`: The minimum amount of assets expected to be deposited (slippage protection)
- `swapperData`: Additional data passed to the swapper for asset conversion

**Access Control**: External function, only callable by REBALANCING_MANAGER_ROLE

**Preconditions**:
- Both fromVault and toVault must be registered valid vaults
- fromVault and toVault must be different addresses
- fromAmount must be greater than zero

**Slippage Protection**:
- Validates received amount meets minToAmount threshold
- Ensures protocol-wide backing value doesn't decrease beyond maxProtocolRebalanceSlippage
- Maintains safety buffer requirements after rebalancing

**Revert Conditions**:
- `Rebalance_InvalidVault()`: If either vault address is not a valid registered vault
- `Rebalance_SameVault()`: If fromVault and toVault are the same address
- `Rebalance_ZeroFromAmount()`: If fromAmount is zero
- `Rebalance_SlippageTooHigh()`: If received amount is less than minToAmount or protocol slippage limits exceeded
- Standard access control and reentrancy reverts

**Events**: Emits `Rebalanced(fromVault, toVault, fromAmount, toAmount)`

---

### distributeYield() → uint256 yield

**Description**: Distributes yield generated from backing assets to the yield distributor with automatic safety buffer deduction

**Parameters**: None (safety buffer is automatically deducted based on configured safetyBufferYieldDeduction)

**Returns**:
- `yield`: The net amount of yield distributed after fees and safety buffer deduction

**Access Control**: External function, only callable by YIELD_MANAGER_ROLE

**Preconditions**:
- Share redemption price must equal mint price (distribution not paused)
- Available yield must be greater than the configured safetyBufferYieldDeduction
- Controller must not be paused

**Logic Flow**:
1. Calculates total available yield across all vaults
2. Validates yield exceeds configured safety buffer deduction
3. Deducts safety buffer from yield amount
4. Distributes remaining yield via yield distributor by minting shares

**Revert Conditions**:
- `Yield_DistributionPaused()`: If share redemption price != mint price
- `Yield_ExcessiveSafetyBuffer()`: If safety buffer deduction exceeds available yield
- `EmergencyManager_ControllerPaused()`: If controller is currently paused
- Standard access control and reentrancy reverts

**Events**:
- Emits `YieldDistributed(yieldDistributor, yield)`

---

### sellRewards(address vault, address rewardAsset, uint256 minAmountOut, bytes calldata swapperData) → uint256 assets

**Description**: Sells reward tokens from a vault and converts them to vault assets

**Parameters**:
- `vault`: The address of the vault containing the reward tokens
- `rewardAsset`: The address of the reward token to sell
- `minAmountOut`: The minimum amount of vault assets expected from the swap
- `swapperData`: Additional data required by the swapper for the token swap

**Returns**:
- `assets`: The amount of vault assets received from selling the rewards

**Access Control**: External function, only callable by REWARDS_MANAGER_ROLE

**Logic Flow**:
1. Validates vault is registered and reward asset is not zero or same as vault asset
2. Checks vault has reward tokens to sell
3. Withdraws reward tokens from vault to swapper
4. Swaps reward tokens for vault assets via swapper
5. Deposits received assets back into vault
6. Validates minimum amount out requirement

**Revert Conditions**:
- `Reward_InvalidVault()`: If vault is not registered
- `Reward_ZeroRewardAddress()`: If reward asset address is zero
- `Reward_SameAssets()`: If reward asset is the same as vault asset
- `Reward_ZeroRewards()`: If vault has no reward tokens to sell
- `Reward_SlippageTooHigh()`: If received assets below minimum amount

**Events**: Emits `RewardsSold(vault, rewardAsset, rewards, assets)`

---

### claimRewards(address vault, address rewardAsset, address receiver) → uint256 rewards

**Description**: Claims reward tokens from a vault and sends them to a specified receiver

**Parameters**:
- `vault`: The address of the vault containing the reward tokens
- `rewardAsset`: The address of the reward token to claim
- `receiver`: The address that will receive the claimed reward tokens

**Returns**:
- `rewards`: The amount of reward tokens claimed and transferred

**Access Control**: External function, only callable by REWARDS_MANAGER_ROLE

**Logic Flow**:
1. Validates vault is registered and reward asset is not zero or same as vault asset
2. Checks vault has reward tokens to claim
3. Withdraws all reward tokens from vault to receiver

**Revert Conditions**:
- `Reward_InvalidVault()`: If vault is not registered
- `Reward_ZeroRewardAddress()`: If reward asset address is zero
- `Reward_SameAssets()`: If reward asset is the same as vault asset
- `Reward_ZeroRewards()`: If vault has no reward tokens to claim

**Events**: Emits `RewardsClaimed(vault, rewardAsset, receiver, rewards)`

---

### Administrative Functions

### pause() → void

**Description**: Pauses the protocol to prevent deposits, mints, withdrawals, and redemptions

**Access Control**: External, only callable by EMERGENCY_MANAGER_ROLE

**State Changes**: Sets `paused` to `true`

**Revert Conditions**:
- `EmergencyManager_AlreadyPaused()`: If protocol is already paused

**Events**: Emits `Paused()`

---

### unpause() → void

**Description**: Unpauses the protocol to restore normal operations

**Access Control**: External, only callable by EMERGENCY_MANAGER_ROLE

**State Changes**: Sets `paused` to `false`

**Revert Conditions**:
- `EmergencyManager_NotPaused()`: If protocol is not currently paused

**Events**: Emits `Unpaused()`

---

### allowSkipNextRebalanceSafetyBufferCheck() → void

**Description**: Allows skipping the safety buffer check on the next rebalance operation for emergency situations

**Access Control**: External, only callable by EMERGENCY_MANAGER_ROLE

**State Changes**: Sets `skipNextRebalanceSafetyBufferCheck` to `true`

**Revert Conditions**:
- `EmergencyManager_AlreadyAllowedToSkipNextRebalanceSafetyBufferCheck()`: If already allowed to skip next check

**Events**: Emits `SkipNextRebalanceSafetyBufferCheckAllowed()`

---

### setRewardsCollector(address newRewardsCollector) → void

**Description**: Updates the address that receives rewards from yield optimization strategies

**Access Control**: External, only callable by CONFIG_MANAGER_ROLE

**Parameters**: `newRewardsCollector` - New rewards collector address

**Revert Conditions**:
- `Config_RewardsCollectorZeroAddress()`: If newRewardsCollector is zero address

**Events**: Emits `RewardsCollectorUpdated(oldRewardsCollector, newRewardsCollector)`

---

### setRewardAsset(address asset, bool isReward) → void

**Description**: Adds or removes a token as an approved reward asset that can be transferred from vaults

**Access Control**: External, only callable by CONFIG_MANAGER_ROLE

**Parameters**:
- `asset`: Address of the token to configure as reward asset
- `isReward`: True to approve as reward asset, false to remove approval

**Revert Conditions**:
- `Config_RewardAssetZeroAddress()`: If asset is zero address

**Events**: Emits `RewardAssetUpdated(asset, isReward)`

---

### setSafetyBufferYieldDeduction(uint256 newSafetyBufferYieldDeduction) → void

**Description**: Updates the safety buffer amount deducted from yield before distribution

**Access Control**: External, only callable by CONFIG_MANAGER_ROLE

**Parameters**: `newSafetyBufferYieldDeduction` - New safety buffer amount

---

### setMaxProtocolRebalanceSlippage(uint256 newMaxSlippage) → void

**Description**: Updates the maximum allowable slippage percentage for rebalancing operations

**Access Control**: External, only callable by CONFIG_MANAGER_ROLE

**Parameters**: `newMaxSlippage` - New maximum slippage in basis points

---

### setSwapper(ISwapper newSwapper) → void

**Description**: Updates the swapper contract used for rebalancing operations

**Access Control**: External, only callable by PERIPHERY_MANAGER_ROLE

---

### setYieldDistributor(IYieldDistributor newDistributor) → void

**Description**: Updates the yield distributor contract

**Access Control**: External, only callable by PERIPHERY_MANAGER_ROLE

---

### addVault(address vault, VaultSettings calldata settings, bool isMainVaultForAsset) → void

**Description**: Adds a new vault to the system with specified settings

**Access Control**: External, only callable by VAULT_MANAGER_ROLE

**Preconditions**: Vault must implement IControlledVault and have configured price feed

---

### removeVault(address vault, address prevVault) → void

**Description**: Removes an empty vault from the system

**Access Control**: External, only callable by VAULT_MANAGER_ROLE

**Preconditions**: Vault must be empty and prevVault correctly positioned

---

### updateVaultSettings(address vault, VaultSettings calldata settings) → void

**Description**: Updates the settings for an existing vault

**Parameters**:
- `vault`: The address of the vault to update
- `settings`: New vault settings (maxCapacity, minProportionality, maxProportionality)

**Access Control**: External, only callable by VAULT_MANAGER_ROLE

---

### setMainVault(address vault) → void

**Description**: Sets the main vault for an asset

**Access Control**: External, only callable by VAULT_MANAGER_ROLE

---

### setPriceFeed(address asset, IChainlinkAggregatorLike feed, uint24 heartbeat)

**Description**: Sets or updates the price feed for a specific asset

**Parameters**:
- `asset`: The address of the asset to configure the price feed for
- `feed`: The Chainlink-compatible price feed contract
- `heartbeat`: The maximum allowed time in seconds between price updates before data is considered stale

**Access Control**: External function, only callable by PRICE_FEED_MANAGER_ROLE

**Preconditions**:
- asset must not be zero address
- feed must not be zero address
- heartbeat must be greater than zero

**Revert Conditions**:
- `PriceFeed_ZeroAsset()`: If asset address is zero
- `PriceFeed_ZeroFeed()`: If feed address is zero
- `PriceFeed_ZeroHeartbeat()`: If heartbeat is zero
- Standard access control reverts

**Events**: Emits `PriceFeedUpdated(asset, oldFeed, newFeed, heartbeat)`

**Effects**: Updates the price feed configuration for the specified asset

---

### Additional View Functions

### getAssetPrice(address asset) → uint256

**Description**: Returns normalized USD price of an asset (18 decimals)

**Access Control**: Public view function

---

### priceFeedExists(address asset) → bool

**Description**: Checks if a price feed has been configured for an asset

**Parameters**:
- `asset`: The address of the asset to check

**Access Control**: Public view function

**Returns**: True if a price feed exists for the asset, false otherwise

---

### isVault(address vault) → bool

**Description**: Checks if an address is a registered vault

**Access Control**: Public view function

---

### vaults() → address[]

**Description**: Returns array of all registered vault addresses

**Access Control**: Public view function

---

### swapper() → address

**Description**: Returns the current swapper contract address

**Access Control**: Public view function

---

### yieldDistributor() → address

**Description**: Returns the current yield distributor contract address

**Access Control**: Public view function

---

### backingAssetsValue() → uint256

**Description**: Calculates total USD value of all backing assets

**Access Control**: Public view function

**Usage**: Used for share pricing and protocol health monitoring

---

### assetDepositPrice(address asset) → uint256

**Description**: Returns the normalized price (18 decimals) for depositing an asset

**Parameters**:
- `asset`: The address of the asset to get the deposit price for

**Access Control**: Public view function

**Returns**: The asset's current price normalized to 18 decimals from price feeds

---

### assetRedemptionPrice(address asset) → uint256

**Description**: Returns the normalized price (18 decimals) for redeeming an asset

**Parameters**:
- `asset`: The address of the asset to get the redemption price for

**Access Control**: Public view function

**Returns**: The asset's current price normalized to 18 decimals from price feeds

---

### shareDepositPrice() → uint256

**Description**: Returns the price for depositing (minting) shares

**Access Control**: Public pure function

**Returns**: Always returns SHARE_MINT_PRICE (1e18)

---

### shareRedemptionPrice() → uint256

**Description**: Returns the current price for redeeming shares based on backing assets

**Access Control**: Public view function

**Returns**: The current share redemption price based on total backing assets value and share supply

---

## 6. Security Considerations

### Access Control Matrix

**Admin Functions (DEFAULT_ADMIN_ROLE)**:
- Admin: ✅ (can grant/revoke all roles)
- Other roles: ❌
- User: ❌
- Vault: ❌

**Vault Management (VAULT_MANAGER_ROLE)**:
- Vault Manager: ✅ (addVault, removeVault, setVaultSettings)
- Admin: ❌ (only grants/revokes roles)
- User: ❌
- Vault: ❌

**Price Feed Management (PRICE_FEED_MANAGER_ROLE)**:
- Price Feed Manager: ✅ (setPriceFeed)
- Admin: ❌ (only grants/revokes roles)
- User: ❌
- Vault: ❌

**Emergency Controls (EMERGENCY_MANAGER_ROLE)**:
- Emergency Manager: ✅ (pause, unpause, allowSkipNextRebalanceSafetyBufferCheck)
- Admin: ❌ (only grants/revokes roles)
- User: ❌
- Vault: ❌

**Periphery Management (PERIPHERY_MANAGER_ROLE)**:
- Periphery Manager: ✅ (setSwapper, setYieldDistributor)
- Admin: ❌ (only grants/revokes roles)
- User: ❌
- Vault: ❌

**Rebalancing (REBALANCING_MANAGER_ROLE)**:
- Rebalancing Manager: ✅ (rebalance operations)
- Admin: ❌ (only grants/revokes roles)
- User: ❌
- Vault: ❌

**Configuration Management (CONFIG_MANAGER_ROLE)**:
- Config Manager: ✅ (setRewardsCollector, setRewardAsset, setSafetyBufferYieldDeduction, setMaxProtocolRebalanceSlippage)
- Admin: ❌ (only grants/revokes roles)
- User: ❌
- Vault: ❌

**Rewards Management (REWARDS_MANAGER_ROLE)**:
- Rewards Manager: ✅ (sellRewardsFor, claimRewardsFor)
- Admin: ❌ (only grants/revokes roles)
- User: ❌
- Vault: ❌

**Yield Management (YIELD_MANAGER_ROLE)**:
- Yield Manager: ✅ (distributeYield)
- Admin: ❌ (only grants/revokes roles)
- User: ❌
- Vault: ❌

**ERC4626 Operations**:
- Admin: ❌
- User: ❌
- Main Vault: ✅ (for deposit/mint operations)
- Any Vault: ✅ (for withdraw/redeem operations)

### Known Risks & Mitigations

**Centralized Admin Control** (Medium):
- Risk: Admin roles have significant control over protocol operations
- Mitigation: Multi-sig admin wallets; role-based access control; time delays for critical changes

**Price Feed Manipulation** (High):
- Risk: Malicious or incorrect oracle prices could affect conversion ratios
- Mitigation: Price staleness checks; heartbeat validation; multiple oracle sources; deviation bounds

**Vault Registration Attacks** (Medium):
- Risk: Malicious vaults could be registered to exploit the system
- Mitigation: Vault validation checks; controller verification; asset price feed requirements

**Emergency Manager Abuse** (Low):
- Risk: Emergency pause and safety buffer skip could be misused to halt normal operations or bypass safety checks
- Mitigation: Designated emergency manager role; transparent emergency conditions; time-limited pauses; safety buffer skip is one-time use

**Conversion Logic Precision** (Low):
- Risk: Rounding errors in asset-to-share conversions could accumulate
- Mitigation: Careful rounding strategies; precision testing; favor protocol on uncertain operations

**Modular Architecture Complexity** (Medium):
- Risk: Interactions between multiple manager contracts could create unexpected behaviors
- Mitigation: Comprehensive integration testing; clear interface boundaries; atomic operations

### Invariants (Must Always Hold)

1. **Share Conservation**: Total share supply accurately represents protocol asset values with current pricing
2. **Conversion Consistency**: Asset-to-share conversions are consistent with current price feeds
3. **Vault Registration Integrity**: Only valid vaults with proper controller references are registered
4. **Main Vault Uniqueness**: Each asset has exactly one designated main vault
5. **Access Control Integrity**: Only authorized roles can perform privileged operations
6. **Price Feed Validity**: All registered assets have valid, non-stale price feeds
7. **Vault Limits Enforcement**: All vault operations respect capacity and proportionality limits
8. **Emergency State Respect**: Critical operations are properly blocked during emergency pause
9. **Linked List Integrity**: Vault linked list maintains proper structure and count
10. **Safety Buffer Management**: Safety buffer deduction is properly enforced during yield distribution

## 7. Gas Optimization Notes

### Efficient Storage
- Packed structs for vault and chain settings
- Minimal external calls in critical paths
- Batch operations for multiple vault interactions
- Cache oracle prices within transaction blocks

## 8. Deployment & Verification

### Deployment Checklist
- [ ] Deploy Controller implementation contract
- [ ] Deploy proxy
- [ ] Deploy and configure IGenericShare contract
- [ ] Deploy swapper and yield distributor contracts
- [ ] Initialize proxy with admin, IGenericShare, rewards collector, swapper, and yield distributor
- [ ] Configure admin roles and permissions:
  - [ ] Set DEFAULT_ADMIN_ROLE (root admin)
  - [ ] Grant VAULT_MANAGER_ROLE to vault management addresses
  - [ ] Grant PRICE_FEED_MANAGER_ROLE to price feed management addresses
  - [ ] Grant EMERGENCY_MANAGER_ROLE to emergency response addresses
  - [ ] Grant PERIPHERY_MANAGER_ROLE to periphery management addresses
  - [ ] Grant REBALANCING_MANAGER_ROLE to rebalancing system addresses
  - [ ] Grant CONFIG_MANAGER_ROLE to configuration management addresses
  - [ ] Grant REWARDS_MANAGER_ROLE to rewards management addresses
  - [ ] Grant YIELD_MANAGER_ROLE to yield distribution addresses
- [ ] Set up asset price feeds for each supported asset (with proper heartbeat settings)
- [ ] Deploy and register initial vaults for supported assets
- [ ] Configure vault settings (capacity, proportionality limits) for each vault
- [ ] Set main vault designation for each asset
- [ ] Configure rewards collection settings and approved reward assets
- [ ] Test price feed updates and staleness protection
- [ ] Test vault registration and settings management
- [ ] Test asset-to-share conversion logic with various price scenarios
- [ ] Test emergency pause functionality and safety buffer skip feature
- [ ] Test all role-based access control functions
- [ ] Test vault capacity and proportionality limit enforcement

## 9. Integration Notes

### Expected Callers
- Vault contracts (for ERC4626-like operations and limit queries)
- Admin and role holders (for configuration and management)
- Yield distribution systems (for yield management)
- Rebalancing systems (for cross-vault operations)
- Price feed oracles (as data sources)

### Dependencies
- IGenericShare contract for share token minting/burning
- Vault contracts implementing IControlledVault for asset management
- Price feed contracts (Chainlink-compatible) for asset pricing
- Swapper contracts for cross-asset rebalancing
- Yield distributor contracts for yield distribution
- OpenZeppelin access control and reentrancy protection contracts
