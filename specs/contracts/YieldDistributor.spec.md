# Contract Specification: YieldDistributor

## 1. Overview

### Purpose
YieldDistributor manages the cross-chain distribution of yield from the GUSD protocol to Layer 2 networks. It receives minted GUSD tokens from the Controller and distributes them proportionally to configured L2 chains using LayerZero's OFT (Omnichain Fungible Token) standard for cross-chain messaging.

### Key Features
- [x] Cross-chain yield distribution via LayerZero OFT
- [x] Proportional distribution based on L2 GUSD holdings
- [x] Failed distribution retry mechanism
- [x] Pending distribution tracking and management
- [x] Controller-only access for security
- [x] Immutable implementation for reliability

## 2. Architecture

### Contract Hierarchy
```
IYieldDistributor (interface)
    ↑
YieldDistributor (implementation)
```

### External Dependencies
- **IController**: Controller contract for yield distribution calls
- **IGUSD**: GUSD token for cross-chain transfers
- **ILayerZeroEndpoint**: LayerZero endpoint for cross-chain messaging
- **IOFT**: LayerZero OFT standard for token transfers
- **ReentrancyGuard**: Protection against reentrancy attacks

### Inheritance Tree
- `IYieldDistributor` - Core yield distribution interface
- `ReentrancyGuard` - Reentrancy protection for external calls

## 3. Interface Definition

```solidity
interface IYieldDistributor {
    // Events
    event YieldDistributed(
        uint256 indexed chainId,
        address indexed receiver,
        uint256 amount,
        bool success
    );
    event DistributionRetried(
        uint256 indexed chainId,
        address indexed receiver,
        uint256 amount,
        bool success
    );
    event PendingDistributionUpdated(
        uint256 indexed chainId,
        uint256 oldAmount,
        uint256 newAmount
    );

    // View Functions
    function controller() external view returns (address);
    function gusd() external view returns (address);
    function layerZeroEndpoint() external view returns (address);
    function pendingDistributions(uint256 chainId) external view returns (uint256);

    // Core Functions
    function distributeYield(DistributionData[] calldata data) external;
    function retryDistribution(
        uint256 chainId,
        address receiver,
        bytes calldata callback
    ) external;

    struct DistributionData {
        uint256 chainId;
        address receiver;
        bytes callback;
        uint256 amount;
    }
}
```

## 4. State Variables

### Storage Layout
```solidity
address public immutable controller;        // Controller contract address
address public immutable gusd;             // GUSD token address
address public immutable layerZeroEndpoint; // LayerZero endpoint address

mapping(uint256 chainId => uint256) public pendingDistributions; // chainId => pending amount
```

### Immutables
```solidity
address public immutable controller;
address public immutable gusd;
address public immutable layerZeroEndpoint;
```

## 5. Functions Specification

### Constructor

```solidity
constructor(
    address controller_,
    address gusd_,
    address layerZeroEndpoint_
)
```

**Description**: Initializes the YieldDistributor with necessary contract addresses

**Parameters**:
- `controller_`: Controller contract address
- `gusd_`: GUSD token contract address
- `layerZeroEndpoint_`: LayerZero endpoint for cross-chain messaging

**Validation**:
- All addresses must be non-zero
- GUSD must implement IOFT interface
- LayerZero endpoint must be valid

**State Changes**:
- Sets immutable contract addresses
- Initializes empty pending distributions

---

### distributeYield(DistributionData[] calldata data) → void

**Description**: Distributes yield to multiple L2 chains via LayerZero OFT transfers

**Access Control**: External, only callable by Controller

**Parameters**:
- `data`: Array of distribution data containing chainId, receiver, callback, and amount

**Preconditions**:
- Caller must be Controller
- Controller must have transferred GUSD tokens to this contract
- All chainIds must be valid LayerZero chain IDs
- Total distribution amount must not exceed available balance

**Logic Flow**:
1. Validates all distribution data
2. Attempts LayerZero OFT transfer for each chain
3. On success: Records distribution, emits success event
4. On failure: Adds to pending distributions, emits failure event

**State Changes**:
1. Updates `pendingDistributions[chainId]` for failed distributions

**Events**:
- `YieldDistributed(chainId, receiver, amount, success)` for each distribution
- `PendingDistributionUpdated(chainId, oldAmount, newAmount)` when pending amounts change

**Reverts**:
- `OnlyController()` - When caller is not Controller
- `InvalidChainId(uint256 chainId)` - When chainId is not a valid LayerZero chain
- `InsufficientBalance()` - When insufficient GUSD balance
- `InvalidDistributionData()` - When data validation fails

**Security Notes**:
- Controller-only access prevents unauthorized distributions
- Failed distributions safely tracked for retry
- Batch processing with reasonable limits

---

### retryDistribution(uint256 chainId, address receiver, bytes calldata callback) → void

**Description**: Retries a failed distribution to a specific L2 chain

**Access Control**: External, only callable by Controller

**Parameters**:
- `chainId`: Target chain ID for retry
- `receiver`: Receiver contract address on target chain
- `callback`: LayerZero callback data for the transfer

**Preconditions**:
- Caller must be Controller
- Chain must have pending distributions

**Logic Flow**:
1. Validates retry conditions
2. Attempts LayerZero OFT transfer with full pending amount
3. On success: Clears pending distributions
4. On failure: Maintains pending distributions for future retry

**State Changes**:
1. On success: Reduces `pendingDistributions[chainId]` to zero

**Events**:
- `DistributionRetried(chainId, receiver, amount, success)`
- `PendingDistributionUpdated(chainId, oldAmount, newAmount)` when pending amounts are cleared

**Reverts**:
- `OnlyController()` - When caller is not Controller
- `NoPendingDistribution(uint256 chainId)` - When no pending distributions

---

### pendingDistributions(uint256 chainId) → uint256

**Description**: Returns amount of yield pending distribution to specific chain

**Access Control**: Public view function (auto-generated mapping getter)

**Parameters**:
- `chainId`: Chain ID to query

**Returns**: Amount of GUSD pending distribution to the chain

**Implementation Notes**:
- This is an automatically generated getter function for the public mapping
- Returns 0 for chains with no pending distributions

## 6. Security Considerations

### Access Control Matrix

**distributeYield()**:
- Controller: ✅
- User: ❌
- External Contract: ❌

**retryDistribution()**:
- Controller: ✅
- User: ❌
- External Contract: ❌

### Known Risks & Mitigations

**Cross-Chain Failures** (Medium):
- Risk: LayerZero transfers could fail due to gas or network issues
- Mitigation: Retry mechanism; pending distribution tracking; rate limiting

**Gas Price Volatility** (Low):
- Risk: Insufficient gas for cross-chain execution
- Mitigation: Dynamic gas estimation; safety margins; monitoring

**Chain Reorganizations** (Low):
- Risk: Failed distributions due to chain reorgs
- Mitigation: Confirmation requirements; retry mechanisms

**Controller Compromise** (High):
- Risk: Malicious distributions if Controller compromised
- Mitigation: Controller has timelock; monitoring; emergency pause

### Invariants (Must Always Hold)

1. **Controller Authority**: Only Controller can initiate distributions
2. **Distribution Conservation**: Total distributed + pending = total received from Controller
3. **Chain Validity**: Only valid LayerZero chains can receive distributions
4. **Retry Safety**: Retries only possible for chains with pending distributions

## 7. Gas Optimization Notes

### Efficient Distribution
- Batch processing for multiple chains
- Optimized LayerZero parameter encoding
- Minimal storage updates per distribution

### Cross-Chain Optimization
- Dynamic gas estimation for destination chains
- Efficient callback data encoding
- Retry batching when possible

## 8. Deployment & Verification

### Deployment Checklist
- [ ] Deploy with correct Controller and GUSD addresses
- [ ] Verify LayerZero endpoint integration
- [ ] Test cross-chain transfers on testnets
- [ ] Verify retry mechanism works
- [ ] Test pending distribution tracking
- [ ] Validate LayerZero chain ID compatibility

## 9. Integration Notes

### Expected Callers
- Controller (for yield distribution operations)

### Dependencies
- Controller for yield distribution calls
- GUSD for cross-chain token transfers
- LayerZero endpoint for cross-chain messaging

### Cross-Chain Flow
1. Controller calculates yield and calls distributeYield()
2. YieldDistributor attempts LayerZero transfers
3. Successful transfers update L2 GUSD balances
4. Failed transfers added to pending for retry
5. Controller can retry failed distributions later
