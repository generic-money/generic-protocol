# Interface Specification: IGenericShare

## 1. Overview

### Purpose
The IGenericShare interface defines the external API for the GenericShare token, which is an ERC20-compliant share token with controlled minting and burning capabilities. This interface extends the standard ERC20 functionality and implements the ERC7575Share standard for multi-asset vault systems, along with administrative functions for token supply management with proper access control.

### Key Features
- ERC20 compliance for standard token operations
- ERC7575Share compliance for multi-asset vault integration
- Controlled minting and burning functionality with access control
- Share token representing proportional claims on multiple underlying assets
- GenericShare serves as a synthetic asset backed by multiple stablecoin vaults

## 2. Architecture

### Inheritance Tree
- `IERC20` - Standard token operations (transfer, approve, allowance)
- `IERC165` - Interface detection support
- `IERC7575Share` - Share token functionality for multi-asset vault systems

## 3. Interface Definition

```solidity
interface IGenericShare is IERC7575Share {
    /**
     * @notice Emitted when new tokens are minted to an address.
     * @dev This event is emitted after successful execution of the mint function.
     * It provides transparency for token supply increases.
     * @param to The address receiving the minted tokens
     * @param amount Number of tokens minted
     */
    event Mint(address indexed to, uint256 amount);

    /**
     * @notice Emitted when tokens are burned from an address.
     * @dev This event is emitted after successful execution of the burn function.
     * It provides transparency for token supply decreases.
     * @param from Address whose tokens are burned
     * @param amount Number of tokens burned
     */
    event Burn(address indexed from, uint256 amount);

    /**
     * @notice Mints new tokens to the specified address, increasing total supply.
     * @dev Only callable by the contract owner.
     * This function increases both the total supply and the recipient's balance.
     *
     * Requirements:
     * - Caller must be the owner
     * - `to` address must not be zero
     *
     * Emits:
     * - {Mint} event with recipient and amount
     * - {Transfer} event from zero address to recipient
     *
     * @param to Address to receive the newly minted tokens
     * @param amount Amount of tokens to mint
     */
    function mint(address to, uint256 amount) external;

    /**
     * @notice Burns tokens from the specified address, decreasing total supply.
     * @dev Only callable by the contract owner.
     * This function decreases both the total supply and the target address's balance.
     *
     * Requirements:
     * - Caller must be the owner
     * - `from` address must not be zero
     * - `from` must have sufficient balance
     * - If `from` is different from `spender`, `spender` must have allowance for `from`'s tokens
     *
     * Emits:
     * - {Burn} event with source address and amount
     * - {Transfer} event from source address to zero address
     *
     * @param from Address to burn tokens from
     * @param spender Address initiating the burn (for allowance checks if different from `from`)
     * @param amount Amount of tokens to burn
     */
    function burn(address from, address spender, uint256 amount) external;
}
```

## 4. Events Specification

### Mint(address indexed to, uint256 amount)

**Description**: Emitted when new tokens are minted to an address.

**Parameters**:
- `to`: Address receiving the minted tokens
- `amount`: Number of tokens minted

**When Emitted**:
- After successful execution of the `mint` function

**Purpose**:
- Provides transparency for token supply increases
- Enables tracking of minting operations

---

### Burn(address indexed from, uint256 amount)

**Description**: Emitted when tokens are burned from an address.

**Parameters**:
- `from`: Address whose tokens are burned
- `amount`: Number of tokens burned

**When Emitted**:
- After successful execution of the `burn` function

**Purpose**:
- Provides transparency for token supply decreases
- Enables tracking of burning operations

## 5. Functions Specification

### mint(address to, uint256 amount)

**Description**: Mints new tokens to the specified address, increasing total supply

**Access Control**: Only owner (implementing contract must enforce this)

**Parameters**:
- `to`: Address to receive the newly minted tokens
- `amount`: Amount of tokens to mint

**Requirements**:
- Caller must be the owner
- `to` address must not be zero

**State Changes**:
- Increases total supply by `amount`
- Increases `to` address balance by `amount`

**Events**:
- `Mint(to, amount)`
- `Transfer(address(0), to, amount)` (inherited from ERC20)

**Implementation Notes**:
- This function increases both the total supply and the recipient's balance
- The implementing contract must handle access control

---

### burn(address from, address spender, uint256 amount)

**Description**: Burns tokens from the specified address, decreasing total supply

**Access Control**: Only owner (implementing contract must enforce this)

**Parameters**:
- `from`: Address to burn tokens from
- `spender`: Address initiating the burn (for allowance checks if different from `from`)
- `amount`: Amount of tokens to burn

**Requirements**:
- Caller must be the owner
- `from` address must not be zero
- `from` must have sufficient balance
- If `from` is different from `spender`, `spender` must have allowance for `from`'s tokens

**State Changes**:
- Decreases total supply by `amount`
- Decreases `from` address balance by `amount`
- If `from` != `spender`, decreases allowance of `spender` for `from` by `amount`

**Events**:
- `Burn(from, amount)`
- `Transfer(from, address(0), amount)` (inherited from ERC20)

**Implementation Notes**:
- This function decreases both the total supply and the target address's balance
- When `from` != `spender`, the function checks and decreases the allowance
- The implementing contract must handle access control and balance/allowance validation

## 6. Inherited Functionality

### From IERC7575Share

**vault(address asset) → address**:
- Returns the address of the vault for the given asset
- Enables multi-asset vault integration

**VaultUpdate(address indexed asset, address vault)**:
- Emitted when a vault is updated for a specific asset
- Provides transparency for vault management

### From IERC20

Standard ERC20 functions:
- `totalSupply()` - Returns total token supply
- `balanceOf(address account)` - Returns balance of an account
- `transfer(address to, uint256 amount)` - Transfers tokens
- `allowance(address owner, address spender)` - Returns allowance
- `approve(address spender, uint256 amount)` - Approves spending
- `transferFrom(address from, address to, uint256 amount)` - Transfers on behalf

### From IERC165

**supportsInterface(bytes4 interfaceId) → bool**:
- Returns true if the contract implements the interface
- Must return true for `0xf815c03d` (ERC7575Share interface ID)

## 7. Security Considerations

### Access Control Matrix

**mint()**:
- Owner: ✅ (must be enforced by implementing contract)
- User: ❌
- External Contract: ❌

**burn()**:
- Owner: ✅ (must be enforced by implementing contract)
- User: ❌
- External Contract: ❌

**Note**: The burn function includes allowance checks when `from` != `spender`, allowing authorized burning of tokens on behalf of another address.

**ERC20 Operations**:
- Owner: ✅
- User: ✅
- External Contract: ✅

**ERC7575Share Operations**:
- All users can query vault addresses
- Only authorized entities should update vault mappings (implementation dependent)

### Interface Considerations

**Access Control Implementation**:
- This interface does not include ownership functionality
- Implementing contracts must provide their own access control mechanisms
- Access control enforcement is the responsibility of the concrete implementation

**Balance and Supply Validation**:
- Implementing contracts must ensure sufficient balance exists before burning
- Total supply calculations must be handled correctly
- Overflow/underflow protection should be implemented

**Asset and Vault Management**:
- Vault address updates should be properly secured
- Asset-to-vault mappings should be validated
- Interface detection should be properly implemented

## 8. Integration Patterns

### Multi-Asset Vault Integration

The GenericShare token integrates with multiple asset vaults through:
- ERC7575Share interface for vault discovery
- Proportional claims on underlying assets
- Synthetic asset representation backed by stablecoin vaults

### Controller Integration

GenericShare tokens work with controller contracts to:
- Manage token supply based on vault asset levels
- Coordinate minting and burning operations
- Maintain backing asset ratios

### User Interaction

Users can:
- Transfer GenericShare tokens using standard ERC20 operations
- Query vault addresses for specific assets
- Hold tokens representing claims on multiple underlying assets

## 9. Use Cases

### Synthetic Stablecoin

GenericShare serves as:
- A synthetic asset backed by multiple stablecoin vaults (USDC, USDT, USDS)
- A unified token representing diversified stablecoin exposure
- A mechanism for users to gain exposure to multiple assets through a single token

### Liquidity and Redemption

The token enables:
- Proportional claims on underlying vault assets
- Coordinated minting when assets are deposited
- Coordinated burning when assets are redeemed
- Cross-asset rebalancing through the controller system