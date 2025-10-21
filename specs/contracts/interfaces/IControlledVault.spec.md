# Interface Specification: IControlledVault

## 1. Overview

### Purpose
IControlledVault defines the interface for vaults that can be managed by a controller contract within the Generic protocol. This interface enables controller contracts to interact with and manage vault operations, particularly for rebalancing, cross-vault asset management, and reward token handling purposes. It provides the necessary abstraction for controller-managed operations while maintaining strict access control and supporting multi-asset operations.

### Context in Generic Protocol
- Enables centralized management of multiple vaults through a single Controller
- Supports rebalancing operations across different asset vaults
- Handles reward token withdrawals and swapping operations
- Provides normalized asset calculations for consistent cross-vault operations
- Supports multi-asset operations beyond the vault's primary asset
- Ensures proper access control for controller-only functions

## 2. Interface Definition

```solidity
interface IControlledVault {
    /**
     * @notice Emitted when assets are withdrawn from the vault by the controller
     * @dev This event is triggered when the controller initiates a withdrawal for
     * rebalancing operations or rewards swapping activities
     * @param asset The address of the asset withdrawn (can be a reward token)
     * @param assets The amount of assets withdrawn from the vault
     * @param receiver The address that received the withdrawn assets
     */
    event ControllerWithdraw(address indexed asset, uint256 assets, address indexed receiver);

    /**
     * @notice Emitted when assets are deposited into the vault by the controller
     * @dev This event is triggered when the controller deposits assets into the vault
     * for rebalancing operations or following rewards swapping activities
     * @param assets The amount of assets deposited into the vault
     */
    event ControllerDeposit(uint256 assets);

    /**
     * @notice Thrown when a caller other than the designated controller attempts to perform
     * a controller-only operation
     */
    error CallerNotController();

    /**
     * @notice Returns the address of the underlying asset managed by the vault
     * @dev This is typically an ERC20 token address that the vault holds and manages
     * @return The address of the underlying asset
     */
    function asset() external view returns (address);

    /**
     * @notice Returns the address of the controller contract that manages this vault
     * @dev The controller has special privileges to perform operations like rebalancing
     * @return The address of the controller contract
     */
    function controller() external view returns (address);

    /**
     * @notice Returns the total amount of normalized assets held by the vault
     * @dev Normalized assets are standardized to 18 decimals regardless of the underlying
     * asset's actual decimal places. The vault automatically scales asset amounts
     * up or down to maintain this 18-decimal standard for consistent cross-vault
     * calculations and comparisons
     * @return The total normalized asset amount (always in 18 decimals)
     */
    function totalNormalizedAssets() external view returns (uint256);

    /**
     * @notice Withdraws a specified amount of assets from the vault by controller
     * @dev This function can only be called by the designated controller contract.
     * It's typically used during rebalancing operations to redistribute assets
     * across different vaults.
     * @param asset The address of the asset to withdraw (can be a reward token)
     * @param assets The amount of assets to withdraw (in asset's native decimals)
     * @param receiver The address that will receive the withdrawn assets
     */
    function controllerWithdraw(address asset, uint256 assets, address receiver) external;

    /**
     * @notice Deposits a specified amount of assets into the vault by controller
     * @dev This function can only be called by the designated controller contract.
     * It's typically used to add assets back into the vault following a rebalancing operation.
     * @param assets The amount of assets to deposit (in asset's native decimals)
     */
    function controllerDeposit(uint256 assets) external;
}
```

## 3. Functions

### asset() → address

**Description**: Returns the address of the underlying asset managed by the vault.

**Returns**: The address of the underlying asset

**Access**: Public view function

**Notes**:
- This is typically an ERC20 token address that the vault holds and manages
- Used by the controller to identify which asset type the vault manages
- Essential for multi-asset operations and asset-specific logic

**Security Considerations**:
- Should return the correct asset address consistently
- Critical for proper asset handling in controller operations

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

### controllerWithdraw(address asset, uint256 assets, address receiver)

**Description**: Withdraws a specified amount of assets from the vault by the controller.

**Parameters**:
- `asset`: The address of the asset to withdraw (can be a reward token)
- `assets`: The amount of assets to withdraw (in asset's native decimals)
- `receiver`: The address that will receive the withdrawn assets

**Access**: Controller-only function

**Security**:
- MUST validate that `msg.sender` is the authorized controller
- MUST revert with `CallerNotController()` if called by unauthorized address

**Notes**:
- Used during rebalancing operations to redistribute assets across vaults
- Can withdraw different asset types, not just the vault's primary asset
- Supports reward token withdrawals for rewards swapping activities
- Assets are withdrawn in the specified asset's native decimals
- The vault handles any internal decimal scaling as needed
- Withdrawn assets are transferred to the specified receiver address

**Process Flow**:
1. Verify caller is the authorized controller
2. Withdraw the specified amount of the specified asset from vault storage/strategies
3. Transfer assets to the specified receiver
4. Emit `ControllerWithdraw` event
5. Update internal accounting

**Error Conditions**:
- Reverts with `CallerNotController()` if caller is not the controller
- May revert if insufficient assets available for withdrawal
- May revert if withdrawal would violate vault constraints
- May revert if asset transfer to receiver fails

### controllerDeposit(uint256 assets)

**Description**: Deposits a specified amount of assets into the vault by the controller.

**Parameters**:
- `assets`: The amount of assets to deposit (in asset's native decimals)

**Access**: Controller-only function

**Security**:
- MUST validate that `msg.sender` is the authorized controller
- MUST revert with `CallerNotController()` if called by unauthorized address

**Notes**:
- Used during rebalancing operations to add assets back into the vault
- Used following rewards swapping activities to deposit converted assets
- Assets are deposited in the underlying asset's native decimals
- The vault handles any internal decimal scaling as needed
- Deposited assets typically come from other vaults or the Controller

**Process Flow**:
1. Verify caller is the authorized controller
2. Accept the asset transfer from the controller
3. Update vault storage/strategy allocations as appropriate
4. Emit `ControllerDeposit` event
5. Update internal accounting

**Error Conditions**:
- Reverts with `CallerNotController()` if caller is not the controller
- May revert if deposit would violate vault constraints
- May revert if asset transfer fails

## 4. Events

### ControllerWithdraw(address indexed asset, uint256 assets, address indexed receiver)

**Description**: Emitted when assets are withdrawn from the vault by the controller.

**When Emitted**: During `controllerWithdraw()` function execution

**Parameters**:
- `asset`: The address of the asset withdrawn (can be a reward token)
- `assets`: The amount of assets withdrawn from the vault (in native asset decimals)
- `receiver`: The address that received the withdrawn assets

**Usage**:
- Enables tracking of rebalancing operations and reward token withdrawals
- Provides transparency for controller-initiated withdrawals
- Can be used for analytics and monitoring
- Allows tracking of multi-asset operations

**Notes**:
- The `assets` parameter is in the specified asset's native decimals, not normalized
- The `asset` parameter identifies which specific asset was withdrawn
- The `receiver` parameter shows where the assets were sent
- This allows external systems to understand the actual asset amounts and destinations

### ControllerDeposit(uint256 assets)

**Description**: Emitted when assets are deposited into the vault by the controller.

**When Emitted**: During `controllerDeposit()` function execution

**Parameters**:
- `assets`: The amount of assets deposited into the vault (in native asset decimals)

**Usage**:
- Enables tracking of rebalancing operations and post-swap deposits
- Provides transparency for controller-initiated deposits
- Can be used for analytics and monitoring

**Notes**:
- The `assets` parameter is in the underlying asset's native decimals, not normalized
- This allows external systems to understand the actual asset amounts transferred
- Used for both rebalancing deposits and deposits following rewards swapping

## 5. Errors

### CallerNotController()

**Description**: Thrown when a caller other than the designated controller attempts to perform a controller-only operation.

**When Thrown**:
- `controllerWithdraw()` called by unauthorized address
- `controllerDeposit()` called by unauthorized address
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

1. **Discovery**: Query `totalNormalizedAssets()` for rebalancing calculations and `asset()` for asset identification
2. **Authorization**: Ensure proper authentication before calling restricted functions
3. **Coordination**: Coordinate rebalancing across multiple vaults using both withdrawal and deposit operations
4. **Multi-Asset Support**: Handle different asset types through the flexible `controllerWithdraw()` interface
5. **Reward Management**: Utilize reward token withdrawal capabilities for yield optimization
6. **Error Handling**: Handle vault-specific errors appropriately

### Vault Implementation

Vaults implementing this interface should:

1. **Access Control**: Implement robust controller verification
2. **Decimal Handling**: Correctly implement normalization logic
3. **State Management**: Maintain accurate asset tracking for multiple asset types
4. **Event Emission**: Emit required events with complete parameter information for transparency
5. **Multi-Asset Support**: Handle withdrawals of different asset types beyond the primary vault asset
6. **Receiver Management**: Support flexible asset transfer destinations

## 9. Use Cases

### Cross-Vault Rebalancing

The Controller can use this interface to:
- Query normalized asset levels across all vaults using `totalNormalizedAssets()`
- Identify vault asset types using `asset()`
- Calculate optimal asset distribution
- Execute coordinated withdrawals and deposits for rebalancing
- Maintain target allocation ratios
- Transfer assets directly between vaults through flexible receiver specification

### Reward Token Management

The interface enables:
- Withdrawal of reward tokens from vaults for swapping
- Centralized reward token processing and conversion
- Optimal yield harvesting across multiple vaults
- Flexible asset routing to external swap contracts

### Risk Management

The interface enables:
- Centralized monitoring of vault asset levels
- Emergency asset reallocation with flexible destinations
- Automated rebalancing based on market conditions
- Coordinated response to liquidity events
- Multi-asset emergency withdrawals
