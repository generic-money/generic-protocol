# Contract Specification: UniswapV3Swapper

## 1. Overview

### Purpose
UniswapV3Swapper provides asset swapping functionality for the Generic protocol's rebalancing operations. It handles general asset swaps via Uniswap V3 pools, with special handling for USDS conversions through a dedicated DAI conversion contract due to limited USDS liquidity.

### Key Features
- [x] Uniswap V3 integration for stablecoin swapping
- [x] Special USDS handling via DAI conversion contract
- [x] Slippage protection with minimum output guarantees
- [x] Flexible pool fee tier configuration
- [x] Immutable implementation for security
- [x] Public access for permissionless swapping

## 2. Architecture

### Contract Hierarchy
```
IUniswapV3Swapper (interface)
    ↑
UniswapV3Swapper (implementation)
```

### External Dependencies
- **IUniswapV3Router**: Uniswap V3 router for swap execution
- **IDaiToUsdsConverter**: 1:1 DAI to USDS conversion contract
- **IERC20**: Token interfaces for assets being swapped

### Inheritance Tree
- `IUniswapV3Swapper` - Core swapping interface
- `ReentrancyGuard` - Protection against reentrancy attacks

## 3. Interface Definition

```solidity
interface IUniswapV3Swapper {
    // Events
    event Swap(
        address indexed assetIn,
        address indexed assetOut,
        uint256 amountIn,
        uint256 amountOut
    );
    event DaiUsdsConversion(
        address indexed fromAsset,
        address indexed toAsset,
        uint256 amount
    );

    // Core Functions
    function getAmountOut(address assetIn, uint256 amountIn, address assetOut, bytes calldata swapperData) external view returns (uint256 amountOut);
    function swap(
        address assetIn,
        uint256 amountIn,
        address assetOut,
        uint256 minAmountOut,
        address recipient,
        bytes calldata swapperData
    ) external returns (uint256 amountOut);

    // View Functions
    function daiToUsdsConverter() external view returns (address);
    function uniswapRouter() external view returns (address);
}
```

## 4. State Variables

### Storage Layout
```solidity
address public immutable daiToUsdsConverter; // DAI<->USDS converter contract
address public immutable uniswapRouter;    // Uniswap V3 router address

// Token addresses (immutable) - only special handling tokens
address public immutable DAI;
address public immutable USDS;
```

### Constants
```solidity
uint256 public constant MAX_SLIPPAGE = 500;     // 5% maximum slippage
uint256 public constant BASIS_POINTS = 10000;   // 100% in basis points
```

### Immutables
```solidity
address public immutable daiToUsdsConverter;
address public immutable uniswapRouter;
address public immutable DAI;
address public immutable USDS;
```

## 5. Functions Specification

### Constructor

```solidity
constructor(
    address daiToUsdsConverter_,
    address uniswapRouter_,
    address dai_,
    address usds_
)
```

**Description**: Initializes the swapper with necessary contract addresses

**Parameters**:
- `daiToUsdsConverter_`: DAI<->USDS 1:1 converter contract
- `uniswapRouter_`: Uniswap V3 router contract
- `dai_`: DAI token address
- `usds_`: USDS token address

**Validation**:
- All addresses must be non-zero
- Router must be valid Uniswap V3 router
- DAI and USDS tokens must be valid ERC20 contracts

**State Changes**:
- Sets all immutable addresses
- Approves maximum allowances for router and converter

---

### swap(address assetIn, uint256 amountIn, address assetOut, uint256 minAmountOut, address recipient, bytes calldata swapperData) → uint256 amountOut

**Description**: Swaps one stablecoin for another with special USDS handling

**Access Control**: External, callable by anyone

**Parameters**:
- `assetIn`: Input asset address
- `amountIn`: Amount of input asset to swap
- `assetOut`: Output asset address
- `minAmountOut`: Minimum acceptable output amount (slippage protection)
- `recipient`: Address to receive the output tokens
- `swapperData`: ABI-encoded pool fee tier for Uniswap V3

**Preconditions**:
- `amountIn` of `assetIn` must be transferred to this contract before call
- Both assets must be supported stablecoins
- `minAmountOut` must be reasonable
- `recipient` must be a valid address (non-zero)

**Logic Flow**:
1. **Direct swap**: If neither asset is USDS, swap directly via Uniswap V3
2. **USDS input**: If `assetIn` is USDS:
   - Convert USDS → DAI via converter (1:1)
   - Swap DAI → `assetOut` via Uniswap V3
3. **USDS output**: If `assetOut` is USDS:
   - Swap `assetIn` → DAI via Uniswap V3
   - Convert DAI → USDS via converter (1:1)

**State Changes**:
1. Executes appropriate swap path
2. Transfers output tokens to specified recipient
3. Updates any necessary accounting

**Returns**: Actual amount of output asset received

**Events**:
- `Swap(assetIn, assetOut, amountIn, amountOut)` - For Uniswap swaps
- `DaiUsdsConversion(fromAsset, toAsset, amount)` - For DAI<->USDS conversions

**Reverts**:
- `InsufficientOutput()` - When output < minAmountOut
- `UnsupportedAsset()` - When asset is not whitelisted
- `SwapFailed()` - When Uniswap swap fails
- `InvalidRecipient()` - When recipient is zero address

**Security Notes**:
- Permissionless access allows anyone to perform swaps
- Slippage protection via minAmountOut
- Special handling for USDS avoids low liquidity issues

---

### getAmountOut(address assetIn, uint256 amountIn, address assetOut, bytes calldata swapperData) → uint256 amountOut

**Description**: Preview function to estimate swap output amount

**Access Control**: External view function

**Parameters**:
- `assetIn`: Input asset address
- `amountIn`: Amount of input asset
- `assetOut`: Output asset address
- `swapperData`: ABI-encoded pool fee tier for Uniswap V3

**Returns**: Estimated output amount (before slippage)

**Implementation**: Queries Uniswap V3 quoter for price estimation

**Security Notes**:
- View function with no state changes
- Estimates may differ from actual execution due to slippage

## 6. Security Considerations

### Access Control Matrix

**swap()**:
- Anyone: ✅
- User: ✅
- External Contract: ✅

**View Functions**:
- Anyone: ✅
- User: ✅
- External Contract: ✅

### Known Risks & Mitigations

**Slippage Risk** (Medium):
- Risk: Large swaps could experience significant slippage
- Mitigation: minAmountOut protection; Controller manages swap sizes

**USDS Liquidity Risk** (Low):
- Risk: Direct USDS swaps might fail due to low liquidity
- Mitigation: DAI conversion path provides reliable liquidity

**Converter Dependency** (Medium):
- Risk: DAI<->USDS converter could fail or be paused
- Mitigation: Monitor converter health; fallback mechanisms

**MEV Attacks** (Low):
- Risk: Swaps could be front-run for profit
- Mitigation: Private mempool usage; reasonable slippage tolerances

**Recipient Validation** (Low):
- Risk: Tokens could be sent to invalid or zero addresses
- Mitigation: Recipient address validation in swap function

### Invariants (Must Always Hold)

1. **Permissionless Access**: Anyone can execute swaps
2. **Asset Conservation**: Input assets consumed equal output assets produced (minus fees)
3. **Slippage Protection**: Output always >= minAmountOut
4. **Conversion Parity**: DAI<->USDS conversions maintain 1:1 ratio
5. **Valid Recipients**: Output tokens only sent to valid, non-zero addresses

## 7. Gas Optimization Notes

### Efficient Swapping
- Pre-approved token allowances reduce gas per swap
- Optimal routing through DAI for USDS operations
- Minimal external calls in swap paths

### Pool Selection
- Configurable fee tiers for optimal routing
- Default to most liquid pools for standard operations

## 8. Deployment & Verification

### Deployment Checklist
- [ ] Deploy with correct router and converter addresses
- [ ] Verify token addresses match mainnet contracts
- [ ] Test DAI<->USDS conversion functionality
- [ ] Verify Uniswap V3 integration works
- [ ] Confirm slippage protection works
- [ ] Test all swap paths (direct, via DAI)

## 9. Integration Notes

### Expected Callers
- Anyone (for swapping operations)
- Users, contracts, or automated systems
- No access restrictions

### Dependencies
- Uniswap V3 router for swap execution
- DAI<->USDS converter for USDS operations

### Swap Paths
1. **DAI ↔ USDS**: Direct 1:1 conversion via DAI<->USDS converter
2. **Other assets**: Standard Uniswap V3 swaps
3. **Asset → USDS**: Asset → DAI → USDS (for any asset needing USDS)
4. **USDS → Asset**: USDS → DAI → Asset (for any asset from USDS)
