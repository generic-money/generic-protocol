# Contract Specification: ERC7575Vault

## 1. Overview

### Purpose

ERC7575Vault is a multi-instance vault contract that accepts stablecoin deposits (e.g., USDC, USDT, USDS) and manages them as collateral for the USDM synthetic dollar system. Unlike traditional ERC4626 vaults that issue their own shares, ERC7575Vault integrates with USDM as the external share token, following the ERC7575 multi-asset vault standard. The vault implements a hybrid operational model: synchronous deposits with immediate USDM minting and asynchronous redemptions with a request/claim pattern to manage liquidity efficiently.

### Key Features

- **Multi-instance deployment**: One contract code, deployed separately for each collateral asset
- **External share token**: Uses USDM as the share token via mint/burn operations
- **Hybrid sync/async model**: Instant deposits, queued redemptions
- **Price-aware operations**: Integrates Chainlink oracles with TWAP validation (TBD on what TWAP to use and integrate with)
- **Yield generation**: Deploys capital to whitelisted strategies (Morpho, Aave, Sky)
- **Circuit breakers**: Automatic pause on price deviations or oracle failures
- **Cap enforcement**: Respects per-vault limits set in USDM contract

## 2. Architecture

### Contract Hierarchy

```
ERC7575Vault Contract Structure:

Implements Interfaces:
├── IERC7575Vault (custom vault operations)
├── IERC4626 (standard vault interface)
├── IERC7540 (async redemption operations)
├── IAccessControl (role management)
└── IERC165 (interface detection)

Inherits From:
├── ERC4626 (base vault functionality)
├── AccessControl (role management)
├── Pausable (emergency pause)
├── ReentrancyGuard (reentrancy protection)
└── ERC165 (interface detection)
```

### External Dependencies

- **USDM Contract**: The share token that this vault mints/burns
  - Must have VAULT\_ROLE granted by USDM to call mint/burn
  - Vault operations respect USDM's global pause state
  - Cap enforcement checked via USDM's vaultMaxBps

- **OpenZeppelin Contracts**:
  - ERC4626: Base vault implementation
  - AccessControl: Role-based permissions
  - Pausable: Emergency pause functionality
  - ReentrancyGuard: Reentrancy protection

- **Oracle Dependencies**:
  - Chainlink Price Feed: Primary price source for collateral/USD
  - DEX TWAP Oracle: Secondary validation source (e.g., Curve pool)

- **Strategy Interfaces**:
  - IStrategy: Abstract interface for yield strategies
  - Morpho, Aave, Sky protocol interfaces

### Inheritance Tree

- `ERC4626` - Standard vault operations (modified for external shares)
- `AccessControl` - Role management for keepers and admins
- `Pausable` - Emergency pause mechanism
- `ReentrancyGuard` - Protection against reentrancy attacks
- `ERC165` - Interface detection support

## 3. Interface Definition

### Core Interfaces

```solidity
interface IERC7575Vault {
    // Synchronous Deposit Operations
    function deposit(uint256 assets, address receiver) external returns (uint256 shares);
    function mint(uint256 shares, address receiver) external returns (uint256 assets);

    // Asynchronous Redemption Operations
    function requestRedeem(uint256 shares, address owner) external returns (uint256 requestId);
    function pendingRedeemRequest(uint256 requestId) external view returns (uint256 shares, address owner, uint256 claimableAssets);

    // Standard ERC4626 Claiming Functions (for processed requests)
    function redeem(uint256 shares, address receiver, address owner) external returns (uint256 assets);
    function withdraw(uint256 assets, address receiver, address owner) external returns (uint256 shares);

    // Preview Functions (MUST revert for async vaults per ERC7540)
    function previewRedeem(uint256 shares) external view returns (uint256 assets);
    function previewWithdraw(uint256 assets) external view returns (uint256 shares);

    // Admin Functions
    function harvest() external returns (uint256 yield);
    function pause() external;
    function unpause() external;

    // View Functions
    function getPricePerShare() external view returns (uint256);
}
```

### Events

```solidity
// ERC7540 Async Request Event
event RedeemRequest(
    address indexed controller,
    address indexed owner,
    uint256 indexed requestId,
    address sender,
    uint256 shares
);

// ERC4626 Standard Events
event Deposit(
    address indexed sender,
    address indexed owner,
    uint256 assets,
    uint256 shares
);

event Withdraw(
    address indexed sender,
    address indexed receiver,
    address indexed owner,
    uint256 assets,
    uint256 shares
);

// Custom Vault Events
event RedemptionProcessed(uint256 indexed requestId, uint256 assets);
event StrategyDeployment(address indexed strategy, uint256 amount);
event StrategyWithdrawal(address indexed strategy, uint256 amount);
event HarvestCompleted(uint256 yield, uint256 totalAssets);
event PriceDeviationDetected(uint256 chainlinkPrice, uint256 twapPrice, uint256 deviation);

// Parameter Update Events
event MinDepositUpdated(uint256 oldValue, uint256 newValue);
event MaxRedemptionQueueUpdated(uint256 oldValue, uint256 newValue);
event ProcessingBatchSizeUpdated(uint256 oldValue, uint256 newValue);
event PriceBandsUpdated(uint256 stable, uint256 discount, uint256 swap, uint256 pause);
```

## 4. State Variables

### Storage Layout

```solidity
// Core Vault State
IUSDM public usdm;                          // USDM share token contract
IERC20 public asset;                        // Underlying collateral asset (USDC, USDT, etc.)

// Oracle Configuration (Internal)
AggregatorV3Interface internal chainlinkFeed; // Chainlink price feed
address internal twapOracle;                  // Secondary price source (DEX pool)
uint256 internal maxPriceDeviation;           // Max allowed deviation (basis points)
uint256 internal priceUpdateThreshold;        // Max staleness for price feeds (seconds)

// Async Redemption State (Simplified)
struct RedemptionRequest {
    address owner;                          // Who requested the redemption
    uint256 shares;                         // Amount of shares to redeem
    uint256 claimableAssets;               // Assets available after processing
    bool processed;                         // Whether request has been processed
}

mapping(uint256 => RedemptionRequest) public redemptionRequests;
uint256 public nextRequestId;               // Counter for request IDs

// Strategy Management (Internal)
address internal strategy;                    // Single strategy for this vault

// Configurable Parameters
uint256 public minDeposit;                    // Minimum deposit amount (in asset decimals)
uint256 public maxRedemptionQueue;            // Maximum pending redemption requests
uint256 public processingBatchSize;           // Redemption requests processed per batch

// Price Bands (from whitepaper section 4.2) - Configurable for governance flexibility
uint256 public priceStable;                  // Default: 998 (0.998 scaled by 1000)
uint256 public priceDiscount;                // Default: 995 (0.995)
uint256 public priceSwap;                    // Default: 985 (0.985)
uint256 public pricePause;                   // Default: 985 (circuit breaker threshold)

// Access Control Roles
bytes32 public constant GUARDIAN_ROLE = keccak256("GUARDIAN_ROLE");
bytes32 public constant MANAGER_ROLE = keccak256("MANAGER_ROLE");

```

### Constants

```solidity
// Mathematical and Protocol Constants (Immutable)
uint256 public constant BASIS_POINTS = 10000;
uint256 public constant DECIMALS_SCALE = 1e18;
uint8 public constant SHARE_DECIMALS = 18;      // USDM is always 18 decimals
uint256 public constant VIRTUAL_SHARES = 10**10; // Virtual share offset for inflation attack prevention

// Decimal management for cross-decimal operations
uint8 public immutable assetDecimals;           // Detected from asset (6 for USDC/USDT, 18 for DAI)
uint256 public immutable DECIMAL_OFFSET;        // 10^(18 - assetDecimals)
uint256 public immutable VIRTUAL_ASSETS;        // Calculated based on asset decimals
```

## 5. Functions Specification

### Constructor

```solidity
constructor(
    address _asset,
    address _usdm,
    address _chainlinkFeed,
    address _admin
) ERC4626(IERC20(_asset))
```

**Description**: Initializes the vault with asset configuration and oracle setup

**Access Control**: Called once during contract deployment

---

### initialize(address _asset, address_usdm, address _chainlinkFeed, address_admin)

```solidity
function initialize(
    address _asset,
    address _usdm,
    address _chainlinkFeed,
    address _admin
) public initializer
```

**Description**: Initializes the vault proxy with asset configuration and oracle setup

**Access Control**: Can only be called once during proxy deployment

**Parameters**:

- `_asset`: The ERC20 collateral asset this vault will accept
- `_usdm`: USDM contract address for minting/burning shares
- `_chainlinkFeed`: Chainlink price feed for asset/USD
- `_admin`: Initial admin address

**State Changes**:

1. Sets asset and USDM contract references
2. Configures oracle feed
3. Initializes access control roles
4. Sets initial parameters (price deviation, thresholds)
5. **Sets default operational parameters**:
   ```solidity
   minDeposit = assetDecimals == 6 ? 1e6 : 1e18;  // 1 USDC/USDT or 1 DAI
   maxRedemptionQueue = 1000;                      // Max pending redemptions
   processingBatchSize = 50;                       // Redemptions per batch
   
   // Price bands from whitepaper section 4.2
   priceStable = 998;                              // 0.998 (scaled by 1000)
   priceDiscount = 995;                            // 0.995
   priceSwap = 985;                                // 0.985
   pricePause = 985;                               // Circuit breaker threshold
   ```
6. **Calculates decimal offsets**:

   ```solidity
   assetDecimals = IERC20Metadata(_asset).decimals();
   require(assetDecimals <= 36, "Decimals too high");

   // Calculate decimal conversion factor
   if (assetDecimals < SHARE_DECIMALS) {
       DECIMAL_OFFSET = 10**(SHARE_DECIMALS - assetDecimals);
   } else {
       DECIMAL_OFFSET = 1;
   }

   // Set virtual assets based on asset decimals
   VIRTUAL_ASSETS = 10**(assetDecimals > 3 ? assetDecimals - 3 : 0);
   ```

**Validation**:

- All addresses must be non-zero
- Asset must be valid ERC20
- USDM must support IERC7575Share interface
- Asset decimals must be <= 36

---

### Synchronous Deposit Functions

#### deposit(uint256 assets, address receiver) → uint256 shares

```solidity
function deposit(uint256 assets, address receiver)
    public
    override
    nonReentrant
    whenNotPaused
    returns (uint256 shares)
```

**Description**: Deposits assets and immediately mints USDM to receiver

**Access Control**: Public, anyone can deposit

**Parameters**:

- `assets`: Amount of collateral to deposit
- `receiver`: Address to receive USDM shares

**Preconditions**:

- Contract not paused
- USDM not paused
- `assets >= minDeposit`
- Oracle price within acceptable range
- Vault not exceeding cap in USDM

**State Changes**:

1. Transfer assets from msg.sender to vault
2. Update totalIdle
3. Call USDM.mint(receiver, shares)
4. Update internal accounting

**Price Logic**:

```solidity
uint256 price = getOraclePrice();
if (price >= priceStable) {
    shares = assets; // 1:1 conversion
} else if (price >= priceDiscount) {
    shares = assets * price / 1000; // Discounted rate
} else if (price >= priceSwap) {
    // Swap to healthier asset first (future implementation)
    revert("Swap path not yet implemented");
} else {
    revert("Price below circuit breaker threshold");
}
```

**Events**:

- `Deposit(msg.sender, receiver, assets, shares)`

**Reverts**:

- `InsufficientDeposit()` - Below minimum deposit threshold
- `VaultCapExceeded()` - Would exceed USDM vault cap
- `PriceBelowThreshold()` - Oracle price too low
- `OracleStale()` - Price feed outdated

---

### Asynchronous Redemption Functions

#### requestRedeem(uint256 shares, address owner) → uint256 requestId

```solidity
function requestRedeem(uint256 shares, address owner)
    external
    nonReentrant
    returns (uint256 requestId)
```

**Description**: Queues a redemption request for async processing

**Access Control**: Public, but owner must have approved shares

**Parameters**:

- `shares`: Amount of USDM to redeem
- `owner`: Address that owns the shares

**Preconditions**:

- `shares > 0`
- Owner has sufficient USDM balance
- Queue size < maxRedemptionQueue

**State Changes**:

1. Create new RedemptionRequest
2. Add to pendingRequestQueue
3. Transfer USDM from owner to vault (held in escrow)
4. Increment nextRequestId

**Events**:

- `RedeemRequest(owner, owner, requestId, msg.sender, shares)`

**Returns**: Unique request ID for tracking

---

#### redeem(uint256 shares, address receiver, address owner) → uint256 assets

```solidity
function redeem(uint256 shares, address receiver, address owner)
    external
    nonReentrant
    returns (uint256 assets)
```

**Description**: Claims processed redemption by burning shares and transferring assets (ERC4626 standard)

**Access Control**: Public, but caller must be owner or have approval

**Parameters**:

- `shares`: Amount of shares to redeem from processed requests
- `receiver`: Address to receive the assets
- `owner`: Address that owns the shares (must have processed requests)

**Preconditions**:

- Owner has processed redemption requests
- Sufficient claimable assets available
- Caller has permission (is owner or approved)

**State Changes**:

1. Find and claim processed requests for owner
2. Transfer assets to receiver
3. Update totalIdle
4. Mark requests as claimed

**Events**:

- `Withdraw(msg.sender, receiver, owner, assets, shares)`

**Reverts**:

- `NoClaimableRedemptions()` - No processed requests available
- `InsufficientClaimableAssets()` - Not enough assets to claim
- `Unauthorized()` - Caller not authorized

---

#### withdraw(uint256 assets, address receiver, address owner) → uint256 shares

```solidity
function withdraw(uint256 assets, address receiver, address owner)
    external
    nonReentrant
    returns (uint256 shares)
```

**Description**: Claims specific asset amount from processed redemptions (ERC4626 standard)

**Access Control**: Public, but caller must be owner or have approval

**Parameters**:

- `assets`: Exact amount of assets to withdraw
- `receiver`: Address to receive the assets
- `owner`: Address that owns the shares (must have processed requests)

**Preconditions**:

- Owner has processed redemption requests
- Claimable assets >= requested assets
- Caller has permission (is owner or approved)

**State Changes**:

1. Calculate shares needed for requested assets
2. Find and claim processed requests for owner
3. Transfer exact assets to receiver
4. Update totalIdle
5. Mark requests as claimed

**Events**:

- `Withdraw(msg.sender, receiver, owner, assets, shares)`

**Reverts**:

- `NoClaimableRedemptions()` - No processed requests available
- `InsufficientClaimableAssets()` - Not enough assets to claim
- `Unauthorized()` - Caller not authorized

---

#### previewRedeem(uint256 shares) → uint256 assets

```solidity
function previewRedeem(uint256 shares)
    external
    view
    returns (uint256 assets)
```

**Description**: MUST revert for async vaults per ERC7540 standard

**Implementation**: `revert("ERC7540: Use requestRedeem for async operations")`

---

#### previewWithdraw(uint256 assets) → uint256 shares

```solidity
function previewWithdraw(uint256 assets)
    external
    view
    returns (uint256 shares)
```

**Description**: MUST revert for async vaults per ERC7540 standard

**Implementation**: `revert("ERC7540: Use requestRedeem for async operations")`

---

### Admin Functions

#### harvest() → uint256 yield

```solidity
function harvest()
    external
    returns (uint256 yield)
```

**Description**: Harvests yield from this vault's strategy per whitepaper section 3.3 (Public - anyone can call)

**Logic**:

1. Collect yield from this vault's strategy
2. Mint new USDM backed by harvested yield
3. Prepare for distribution to rollups

**Events**:

- `HarvestCompleted(yield, totalAssets())`

---

#### pause() / unpause()

```solidity
function pause() external onlyRole(GUARDIAN_ROLE)
function unpause() external onlyRole(GUARDIAN_ROLE)
```

**Description**: Emergency pause mechanism per whitepaper section 4.5

---

### Oracle Functions (Internal)

#### getOraclePrice() → uint256

```solidity
function getOraclePrice() public view returns (uint256)
```

**Description**: Gets validated price from oracles

**Logic**:

1. Fetch Chainlink price
2. Fetch TWAP price
3. Validate deviation within threshold
4. Check staleness
5. Return price (scaled to 1000 = $1.00)

**Reverts**:

- `OracleStale()` - Feed older than threshold
- `PriceDeviationTooHigh()` - Chainlink/TWAP mismatch
- `InvalidPrice()` - Price is 0 or clearly wrong

---

### View Functions

#### totalAssets() → uint256

```solidity
function totalAssets() public view override returns (uint256)
```

**Returns**: Total vault assets (held + deployed to strategies)

---

#### getPricePerShare() → uint256

```solidity
function getPricePerShare() public view returns (uint256)
```

**Returns**: Current price per USDM share in asset terms

---

### Internal Implementation Notes

#### Automatic Strategy Allocation

When users call `deposit()`, the vault automatically allocates assets to strategies:

```solidity
function deposit(uint256 assets, address receiver) external returns (uint256 shares) {
    // 1. Accept user assets
    // 2. Mint USDM shares
    // 3. Automatically deploy to strategy via _allocateToStrategy()
}

function _allocateToStrategy(uint256 amount) internal {
    // Automatically deploy to this vault's strategy (e.g., Morpho for USDC vault)
}
```

---

#### setOracleConfig(address _chainlinkFeed, address_twapOracle, uint256 \_maxDeviation)

```solidity
function setOracleConfig(
    address _chainlinkFeed,
    address _twapOracle,
    uint256 _maxDeviation
) external onlyRole(MANAGER_ROLE)
```

**Description**: Updates oracle configuration

---

### Parameter Management Functions

#### setMinDeposit(uint256 _minDeposit)

```solidity
function setMinDeposit(uint256 _minDeposit) external onlyRole(MANAGER_ROLE)
```

**Description**: Updates the minimum deposit amount

**Access Control**: MANAGER_ROLE only

**Parameters**:
- `_minDeposit`: New minimum deposit amount (in asset decimals)

**Validation**:
- `_minDeposit > 0`
- `_minDeposit <= 1000 * 10**assetDecimals` (reasonable upper bound)

**Events**: `MinDepositUpdated(oldValue, newValue)`

---

#### setMaxRedemptionQueue(uint256 _maxQueue)

```solidity
function setMaxRedemptionQueue(uint256 _maxQueue) external onlyRole(MANAGER_ROLE)
```

**Description**: Updates the maximum number of pending redemption requests

**Access Control**: MANAGER_ROLE only

**Parameters**:
- `_maxQueue`: New maximum queue size

**Validation**:
- `_maxQueue >= 100` (minimum viable queue)
- `_maxQueue <= 10000` (prevent excessive memory usage)

**Events**: `MaxRedemptionQueueUpdated(oldValue, newValue)`

---

#### setProcessingBatchSize(uint256 _batchSize)

```solidity
function setProcessingBatchSize(uint256 _batchSize) external onlyRole(MANAGER_ROLE)
```

**Description**: Updates the number of redemption requests processed per batch

**Access Control**: MANAGER_ROLE only

**Parameters**:
- `_batchSize`: New batch processing size

**Validation**:
- `_batchSize >= 10` (minimum efficiency)
- `_batchSize <= 200` (prevent gas limit issues)

**Events**: `ProcessingBatchSizeUpdated(oldValue, newValue)`

---

#### setPriceBands(uint256 _stable, uint256 _discount, uint256 _swap, uint256 _pause)

```solidity
function setPriceBands(
    uint256 _stable,
    uint256 _discount, 
    uint256 _swap,
    uint256 _pause
) external onlyRole(MANAGER_ROLE)
```

**Description**: Updates the price band thresholds for mint/redeem logic

**Access Control**: MANAGER_ROLE only

**Parameters**:
- `_stable`: Price threshold for 1:1 conversion (scaled by 1000)
- `_discount`: Price threshold for discounted minting (scaled by 1000)
- `_swap`: Price threshold requiring asset swaps (scaled by 1000)
- `_pause`: Price threshold triggering circuit breaker (scaled by 1000)

**Validation**:
- `_stable >= _discount >= _swap >= _pause` (logical ordering)
- `_stable <= 1000` (cannot exceed $1.00)
- `_pause >= 900` (minimum 90 cents for safety)

**Events**: `PriceBandsUpdated(_stable, _discount, _swap, _pause)`

**Reverts**:
- `InvalidPriceBands()` - Price bands not in correct order
- `PriceThresholdTooLow()` - Circuit breaker threshold too low

---

### Internal Hooks Framework

The vault implements an optional hooks system for extensibility:

```solidity
interface IVaultHooks {
    function beforeDeposit(address user, uint256 assets) external returns (bool);
    function afterDeposit(address user, uint256 shares) external;
    function beforeWithdraw(address user, uint256 shares) external returns (bool);
    function afterWithdraw(address user, uint256 assets) external;
    function beforeRedeem(address user, uint256 shares) external returns (bool);
    function afterRedeem(address user, uint256 assets) external;
}
```

**Usage Pattern**:

```solidity
IVaultHooks public hooks; // Optional hooks contract

function deposit(uint256 assets, address receiver) external returns (uint256 shares) {
    // Pre-deposit hook
    if (address(hooks) != address(0)) {
        require(hooks.beforeDeposit(msg.sender, assets), "Hook rejected deposit");
    }

    // Core deposit logic
    shares = _deposit(assets, receiver);

    // Post-deposit hook
    if (address(hooks) != address(0)) {
        hooks.afterDeposit(msg.sender, shares);
    }
}
```

**Potential Use Cases**:

- KYC/AML checks
- Custom fee logic
- Loyalty rewards
- Deposit limits per user
- Integration with external protocols

---

### Batch Operations

For gas efficiency and improved UX, the vault supports batch operations:

#### batchDeposit(address[] calldata receivers, uint256[] calldata amounts) → uint256[] shares

```solidity
function batchDeposit(
    address[] calldata receivers,
    uint256[] calldata amounts
) external nonReentrant returns (uint256[] memory shares)
```

**Description**: Processes multiple deposits in a single transaction

**Parameters**:

- `receivers`: Array of addresses to receive shares
- `amounts`: Array of asset amounts to deposit

**Logic**:

1. Validate arrays have same length
2. Calculate total assets needed
3. Transfer total from msg.sender once
4. Process each deposit internally
5. Return array of shares minted

**Gas Optimization**: Single transfer for all deposits

---

#### batchProcessRedemptions(uint256[] calldata requestIds)

```solidity
function batchProcessRedemptions(
    uint256[] calldata requestIds
) external onlyRole(KEEPER_ROLE)
```

**Description**: Process multiple redemption requests efficiently

---

### Emergency Withdrawal Pattern (Under Evaluation)

**Note**: This pattern is under evaluation for potential inclusion. It provides emergency exit capabilities but requires careful consideration of economic implications.

```solidity
bool public emergencyShutdown;

modifier whenNotShutdown() {
    require(!emergencyShutdown, "Vault in emergency shutdown");
    _;
}

function triggerEmergencyShutdown() external onlyRole(GUARDIAN_ROLE) {
    emergencyShutdown = true;
    emit EmergencyShutdown(block.timestamp);
}

function emergencyWithdraw() external nonReentrant {
    require(emergencyShutdown, "Not in emergency");

    uint256 shares = usdm.balanceOf(msg.sender);
    require(shares > 0, "No shares");

    // Calculate proportional share of all assets
    uint256 totalShares = usdm.totalSupply();
    uint256 totalAssets = totalAssets();
    uint256 userAssets = (shares * totalAssets) / totalShares;

    // Burn user's USDM
    usdm.burn(msg.sender, shares);

    // Withdraw proportionally from strategies if needed
    if (userAssets > totalIdle) {
        _emergencyWithdrawFromStrategies(userAssets - totalIdle);
    }

    // Transfer assets to user
    asset.safeTransfer(msg.sender, userAssets);

    emit EmergencyWithdrawal(msg.sender, shares, userAssets);
}
```

**Considerations**:

- May cause losses if strategies cannot exit immediately
- Could trigger bank run dynamics
- Requires coordination across multiple vaults
- Should only be used in extreme circumstances

## 6. Security Considerations

### Oracle Risks (Critical Focus)

**Price Manipulation**:

- Risk: Attacker manipulates Chainlink or TWAP feeds to mint/redeem at favorable rates
- Mitigation:
  - Dual oracle system (Chainlink + TWAP) with deviation checks
  - Maximum deviation threshold (default 0.5%)
  - Circuit breaker on extreme deviations

**Oracle Staleness**:

- Risk: Using outdated prices during market volatility
- Mitigation:
  - Heartbeat checks (max 10 minutes staleness)
  - Automatic pause if feeds go stale
  - Manual fallback via admin intervention

**Oracle Failure**:

- Risk: Complete oracle failure prevents operations
- Mitigation:
  - Graceful degradation to pause state
  - Admin can switch to backup oracles
  - No operations proceed without valid prices

**Flash Loan Attacks**:

- Risk: Manipulating TWAP via flash loans
- Mitigation:
  - 30-minute TWAP window resists short-term manipulation
  - Cross-validation with Chainlink
  - Minimum deposit amounts

### Role Documentation

#### GUARDIAN_ROLE
- **Purpose**: Emergency circuit breaker for crisis situations
- **Powers**: 
  - `pause()` - Immediately stop all deposits/mints
  - `unpause()` - Resume operations after pause
  - `triggerEmergencyShutdown()` - Enable emergency withdrawal mode
- **Intended Holder**: Multi-sig wallet or DAO governance with timelock
- **Risk Level**: HIGH - Can halt all vault operations
- **Notes**: Should be separate from daily operations, focused purely on emergency response

#### MANAGER_ROLE  
- **Purpose**: Operational configuration and strategy management
- **Powers**:
  - `setStrategy()` - Change the vault's yield strategy
  - `setOracleConfig()` - Update price feed configuration  
  - `setMinDeposit()` - Adjust minimum deposit threshold
  - `setMaxRedemptionQueue()` - Configure redemption queue capacity
  - `setProcessingBatchSize()` - Optimize batch processing parameters
  - `setPriceBands()` - Update price thresholds for mint/redeem logic
- **Intended Holder**: Vault management team or protocol DAO
- **Risk Level**: MEDIUM - Can redirect funds and change operational parameters but cannot pause operations
- **Notes**: Responsible for adapting vault configuration to market conditions and optimizing operational efficiency

#### No Role Required (Public Functions)
- **Purpose**: Core vault operations and yield optimization
- **Powers**:
  - All deposit/mint/redeem/withdraw operations
  - `harvest()` - Anyone can trigger yield collection
  - All view functions
- **Benefits**: Decentralized operation, no single point of control failure
- **Incentive**: `harvest()` could reward caller with small percentage of yield

### Role Management

The vault uses OpenZeppelin's `AccessControl` for role management:

```solidity
// Role assignment
_grantRole(GUARDIAN_ROLE, guardianAddress);
_grantRole(MANAGER_ROLE, managerAddress);

// Role revocation  
_revokeRole(GUARDIAN_ROLE, oldGuardian);

// Role admin (can manage other roles)
// DEFAULT_ADMIN_ROLE can grant/revoke all other roles
```

**Role Admin**: The `DEFAULT_ADMIN_ROLE` can manage other roles. This should be:
- Initially: Deployer address
- Long-term: Multi-sig or DAO governance
- Emergency: Timelock contract for additional security

### Access Control Matrix

| Function           | GUARDIAN\_ROLE | MANAGER\_ROLE | Public | When Paused |
| ------------------ | -------------- | ------------- | ------ | ----------- |
| deposit            | ❌              | ❌             | ✅      | ❌           |
| mint               | ❌              | ❌             | ✅      | ❌           |
| requestRedeem      | ❌              | ❌             | ✅      | ❌           |
| redeem             | ❌              | ❌             | ✅      | ✅           |
| withdraw           | ❌              | ❌             | ✅      | ✅           |
| previewRedeem      | ❌              | ❌             | ✅      | ✅           |
| previewWithdraw    | ❌              | ❌             | ✅      | ✅           |
| harvest            | ❌              | ❌             | ✅      | ❌           |
| pause/unpause      | ✅              | ❌             | ❌      | N/A         |
| setOracleConfig    | ❌              | ✅             | ❌      | ✅           |
| setStrategy        | ❌              | ✅             | ❌      | ❌           |
| setMinDeposit      | ❌              | ✅             | ❌      | ✅           |
| setMaxRedemptionQueue | ❌           | ✅             | ❌      | ✅           |
| setProcessingBatchSize | ❌          | ✅             | ❌      | ✅           |
| setPriceBands      | ❌              | ✅             | ❌      | ✅           |
| getPricePerShare   | ❌              | ❌             | ✅      | ✅           |

### Known Risks & Mitigations

**Liquidity Risk**:

- Risk: Insufficient liquidity for redemptions
- Mitigation:
  - Async redemption queue
  - Can withdraw from strategies during processing
  - Reserve buffer maintenance

**Strategy Risk**:

- Risk: Loss of funds in yield strategies
- Mitigation:
  - Whitelisted strategies only
  - Regular harvesting and monitoring
  - First-loss absorbed by yield buffer

**Reentrancy**:

- Risk: Reentrancy in deposit/redeem flows
- Mitigation: ReentrancyGuard on all state-changing functions

**Vault Cap Enforcement**:

- Risk: Exceeding USDM's per-vault caps
- Mitigation: Check with USDM before minting

**Cross-Vault Coordination**:

- Risk: Proportional redemptions need multi-vault coordination
- Mitigation: Keeper-coordinated processing across vaults

## 7. Mathematical Formulas

### Share Price Calculation

**With Virtual Offsets and Decimal Adjustment**:

```solidity
sharePrice = (totalAssets * DECIMAL_OFFSET + VIRTUAL_ASSETS) * 10^18
           / (totalSupply + VIRTUAL_SHARES)
```

### Deposit Share Calculation

```solidity
// For 6-decimal assets (USDC/USDT)
shares = (assets * DECIMAL_OFFSET) * (totalSupply + VIRTUAL_SHARES)
       / (totalAssets * DECIMAL_OFFSET + VIRTUAL_ASSETS)

// For 18-decimal assets (DAI/USDS)
shares = assets * (totalSupply + VIRTUAL_SHARES)
       / (totalAssets + VIRTUAL_ASSETS)
```

### Redemption Asset Calculation

```solidity
// Adjusting for decimals
assets = shares * (totalAssets * DECIMAL_OFFSET + VIRTUAL_ASSETS)
       / ((totalSupply + VIRTUAL_SHARES) * DECIMAL_OFFSET)
```

### Yield Calculation (APY)

```solidity
// Calculate yield generated over period
yieldGenerated = currentTotalAssets - previousTotalAssets - netDeposits

// APY calculation (annualized)
timeElapsed = block.timestamp - lastHarvestTime
APY = (yieldGenerated * SECONDS_PER_YEAR * 10000)
    / (previousTotalAssets * timeElapsed)  // In basis points

// Performance fee on yield
performanceFee = yieldGenerated * performanceFeeRate / 10000
netYield = yieldGenerated - performanceFee
```

### Slippage Calculation for Redemptions

```solidity
// Price-based slippage
oraclePrice = getOraclePrice() // Scaled to 1000 = $1.00
slippage = (1000 - oraclePrice) * 100 / 1000 // Percentage

// Redemption with slippage
assetsRedeemed = shares * (1000 - slippage) / 1000
```

## 8. Invariants

These conditions must ALWAYS hold:

1. **Asset Conservation**: `totalAssets() == heldAssets + deployedAssets`
2. **Share Backing**: All minted USDM is backed by deposited assets
3. **Request Integrity**: Processed requests have claimableAssets set
4. **Price Bounds**: Operations only proceed within defined price bands
5. **Oracle Validation**: No operations with stale or deviant prices
6. **Cap Compliance**: Vault respects USDM's vaultMaxBps limit
7. **Strategy Integrity**: If strategy is set, it's a valid contract address
8. **No Negative Balances**: All balances >= 0
9. **Request State Machine**: Requests go pending → processed → claimed
10. **Decimal Consistency**: `shares * 10^assetDecimals == assets * 10^18` (approximately)
11. **Virtual Offset Integrity**: Virtual shares and assets never decrease

## 9. External Integrations

### USDM Integration

- Must be granted VAULT\_ROLE by USDM admin
- Calls USDM.mint() for deposits
- Calls USDM.burn() for redemptions
- Respects USDM pause state and caps

### Oracle Integration

- Chainlink: AggregatorV3Interface for price feeds
- DEX: Pool interface for TWAP calculation
- Must handle feed deprecation gracefully

### Strategy Integration

- Implements IStrategy interface
- Morpho, Aave, Sky protocols
- Must handle partial withdrawals
- Yield reporting and compounding

### Expected Callers

- End users: Deposit and request redemptions
- Keepers: Process redemptions and harvest
- Strategy managers: Rebalance deployments
- Admin: Emergency functions and upgrades

## 10. Events & Monitoring

Critical events to monitor:

- Large deposits/redemptions
- Oracle price deviations
- Strategy losses
- Queue buildup
- Processing delays
- Circuit breaker triggers

## 11. Notes

### Asynchronous Design Rationale

The async redemption model prevents liquidity crunches and allows orderly unwinding of strategy positions. This is especially important during market stress when many users might redeem simultaneously.

### Oracle Security Emphasis

Given the critical nature of price feeds in determining mint/redeem rates, oracle security is paramount. The dual-oracle system with deviation checks provides defense-in-depth against manipulation.

### Multi-Instance Considerations

Each deployed instance (USDC vault, USDT vault, etc.) operates independently but must coordinate (through the vault manager) during system-wide events like proportional redemptions or rebalancing.

### Future Enhancements

- Cross-chain deposit/redeem support (see below)
- Automated strategy rebalancing
- Dynamic fee mechanisms
- Advanced queue prioritization

### Cross-Chain Deposits (Future Research)

**LayerZero Hub-and-Spoke Architecture**:

This approach would enable deposits from any L2 while maintaining accounting on mainnet:

```solidity
// Main Vault on Ethereum (Hub)
contract MainVault is ERC7575Vault {
    mapping(uint16 => address) public remoteVaults; // chainId => vault address
    ILayerZeroEndpoint public lzEndpoint;

    function receiveDeposit(
        uint16 srcChainId,
        bytes memory srcAddress,
        uint64 nonce,
        bytes memory payload
    ) external {
        require(msg.sender == address(lzEndpoint), "Invalid caller");
        require(remoteVaults[srcChainId] == address(srcAddress), "Unknown source");

        (address user, uint256 amount, address asset) = abi.decode(
            payload,
            (address, uint256, address)
        );

        // Mint shares for cross-chain depositor
        uint256 shares = _calculateShares(amount);
        usdm.mint(user, shares);

        emit CrossChainDeposit(srcChainId, user, amount, shares);
    }
}

// Satellite Vault on L2s (Spokes)
contract L2Vault {
    ILayerZeroEndpoint public lzEndpoint;
    uint16 public mainChainId;
    address public mainVault;

    function deposit(uint256 amount) external payable {
        // Collect assets on L2
        asset.transferFrom(msg.sender, address(this), amount);

        // Bridge assets to mainnet (using native bridge or LayerZero OFT)
        _bridgeAssets(amount);

        // Send message to mainnet vault
        bytes memory payload = abi.encode(msg.sender, amount, address(asset));

        lzEndpoint.send{value: msg.value}(
            mainChainId,                    // destination chainId
            abi.encodePacked(mainVault),    // destination address
            payload,                         // deposit info
            payable(msg.sender),             // refund address
            address(0),                      // zroPaymentAddress
            bytes("")                        // adapterParams
        );
    }
}
```

**Benefits**:

- Users can deposit from any supported L2
- All accounting remains on mainnet
- Single source of truth for USDM supply
- Reduces mainnet gas costs for users

**Challenges**:

- Cross-chain message reliability
- Bridge security risks
- Latency in deposit confirmation
- Handling failed messages

**Alternative Approaches**:

- **Wormhole**: Similar architecture with different messaging protocol
- **Hyperlane**: Focus on modular interchain communication
- **Native Bridges**: Use official L2 bridges but more complex integration

This would be explored in detail for V2 implementation after core vault functionality is proven.

