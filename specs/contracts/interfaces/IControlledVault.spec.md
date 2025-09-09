# Interface Specification: IControlledVault

## 1. Overview

### Purpose
IControlledVault defines the interface for vaults that can be managed by a controller contract within the USDM protocol. This interface enables controller contracts to interact with and manage vault operations, particularly for rebalancing and cross-vault asset management purposes. It provides the necessary abstraction for controller-managed operations while maintaining strict access control.

### Context in USDM Protocol
- Enables centralized management of multiple vaults through a single Controller
- Supports rebalancing operations across different asset vaults
- Provides normalized asset calculations for consistent cross-vault operations
- Ensures proper access control for controller-only functions

## 2. Interface Definition

```solidity
interface IControlledVault {
    /**
     * @notice Emitted when assets are withdrawn from the vault during a rebalance operation
     * @param assets The amount of assets withdrawn from the vault
     */
    event RebalanceWithdraw(uint256 assets);

    /**
     * @notice Thrown when a caller other than the designated controller attempts to perform
     * a controller-only operation
     */
    error CallerNotController();

    /**
     * @notice Returns the address of the controller contract that manages this vault
     * @return The address of the controller contract
     */
    function controller() external view returns (address);

    /**
     * @notice Returns the total amount of normalized assets held by the vault
     * @return The total normalized asset amount (always in 18 decimals)
     */
    function totalNormalizedAssets() external view returns (uint256);

    /**
     * @notice Withdraws a specified amount of normalized assets from the vault for rebalancing
     * @param normalizedAssets The amount of normalized assets to withdraw (in 18 decimals)
     */
    function rebalanceWithdraw(uint256 normalizedAssets) external;
}
```

## 3. Functions

### controller() → address

**Description**: Returns the address of the controller contract that manages this vault.

**Returns**: The address of the controller contract

**Access**: Public view function

**Notes**:
- The controller has special privileges to perform operations like rebalancing
- Used for access control verification in controller-only functions
- Should be immutable once set during vault initialization

**Security Considerations**:
- Critical for access control - must return the correct controller address
- Should not be modifiable by unauthorized parties

### totalNormalizedAssets() → uint256

**Description**: Returns the total amount of normalized assets held by the vault.

**Returns**: The total normalized asset amount (always in 18 decimals)

**Access**: Public view function

**Notes**:
- Normalized assets are standardized to 18 decimals regardless of underlying asset decimals
- Enables consistent calculations across vaults with different asset types
- Includes both vault-held assets and assets deployed to strategies
- Used by the Controller for rebalancing calculations and cross-vault operations

**Calculation Logic**:
- Takes the total assets in native decimals
- Scales up to 18 decimals using appropriate multipliers
- Example: USDC (6 decimals) → multiply by 10^12 to get 18 decimals
- Example: DAI (18 decimals) → use as-is

### rebalanceWithdraw(uint256 normalizedAssets)

**Description**: Withdraws a specified amount of normalized assets from the vault for rebalancing purposes.

**Parameters**:
- `normalizedAssets`: The amount of normalized assets to withdraw (in 18 decimals)

**Access**: Controller-only function

**Security**:
- MUST validate that `msg.sender` is the authorized controller
- MUST revert with `CallerNotController()` if called by unauthorized address

**Notes**:
- Used during rebalancing operations to redistribute assets across vaults
- Assets are withdrawn in the underlying asset's native decimals after denormalization
- The vault handles internal decimal scaling from normalized to native decimals
- Withdrawn assets are typically transferred to other vaults or the Controller

**Process Flow**:
1. Verify caller is the authorized controller
2. Convert normalized assets to native asset decimals
3. Withdraw the calculated amount from vault storage/strategies
4. Transfer assets to the controller
5. Emit `RebalanceWithdraw` event
6. Update internal accounting

**Error Conditions**:
- Reverts with `CallerNotController()` if caller is not the controller
- May revert if insufficient assets available for withdrawal
- May revert if withdrawal would violate vault constraints

## 4. Events

### RebalanceWithdraw(uint256 assets)

**Description**: Emitted when assets are withdrawn from the vault during a rebalance operation.

**When Emitted**: During `rebalanceWithdraw()` function execution

**Parameters**:
- `assets`: The amount of assets withdrawn from the vault (in native asset decimals)

**Usage**:
- Enables tracking of rebalancing operations
- Provides transparency for controller-initiated withdrawals
- Can be used for analytics and monitoring

**Notes**:
- The `assets` parameter is in the underlying asset's native decimals, not normalized
- This allows external systems to understand the actual asset amounts transferred

## 5. Errors

### CallerNotController()

**Description**: Thrown when a caller other than the designated controller attempts to perform a controller-only operation.

**When Thrown**:
- `rebalanceWithdraw()` called by unauthorized address
- Any other controller-only function called by non-controller

**Usage**:
- Enforces strict access control for sensitive operations
- Provides clear error message for debugging unauthorized access attempts

**Security Impact**:
- Prevents unauthorized asset withdrawals
- Ensures only trusted controller can perform rebalancing operations

## 6. Access Control

### Controller Authorization

The interface requires implementing contracts to maintain strict access control:

1. **Controller Identification**: The `controller()` function must return the authorized controller address
2. **Access Verification**: All controller-only functions must verify `msg.sender == controller()`
3. **Error Handling**: Must revert with specific error for unauthorized access attempts

### Security Model

- **Single Controller**: Each vault should have exactly one authorized controller
- **Immutable Controller**: Controller address should be set once and not changeable
- **Fail-Safe Design**: All controller functions should fail securely if access control fails

## 7. Decimal Normalization

### Purpose
The normalized asset system enables consistent calculations across vaults managing different asset types with varying decimal places.

### Implementation Requirements

1. **Consistent Scale**: All normalized values use 18 decimals
2. **Accurate Conversion**: Must preserve value during normalization/denormalization
3. **Overflow Protection**: Must handle edge cases and potential overflows

### Conversion Examples

```solidity
// USDC (6 decimals) to normalized (18 decimals)
normalizedAmount = usdcAmount * 10**(18-6) = usdcAmount * 1e12

// USDT (6 decimals) to normalized (18 decimals)
normalizedAmount = usdtAmount * 10**(18-6) = usdtAmount * 1e12

// DAI (18 decimals) to normalized (18 decimals)
normalizedAmount = daiAmount * 10**(18-18) = daiAmount * 1
```

## 8. Integration Patterns

### Controller Integration

Controllers implementing vault management should:

1. **Discovery**: Query `totalNormalizedAssets()` for rebalancing calculations
2. **Authorization**: Ensure proper authentication before calling restricted functions
3. **Coordination**: Coordinate rebalancing across multiple vaults
4. **Error Handling**: Handle vault-specific errors appropriately

### Vault Implementation

Vaults implementing this interface should:

1. **Access Control**: Implement robust controller verification
2. **Decimal Handling**: Correctly implement normalization logic
3. **State Management**: Maintain accurate asset tracking
4. **Event Emission**: Emit required events for transparency

## 9. Use Cases

### Cross-Vault Rebalancing

The Controller can use this interface to:
- Query normalized asset levels across all vaults
- Calculate optimal asset distribution
- Execute coordinated withdrawals and deposits
- Maintain target allocation ratios

### Risk Management

The interface enables:
- Centralized monitoring of vault asset levels
- Emergency asset reallocation
- Automated rebalancing based on market conditions
- Coordinated response to liquidity events
