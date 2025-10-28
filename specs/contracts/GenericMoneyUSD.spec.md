# Contract Specification: GenericUSD

## 1. Overview

### Purpose

GenericUSD is a synthetic asset backed by multiple stablecoin vaults, serving as the Share contract in the ERC7575 Multi-asset vault standard. The GenericUSD contract is a simple wrapper around GenericShare that provides a specific deployment instance with predefined name and symbol. It inherits all functionality from GenericShare while offering a clean, branded interface for the Generic USD token.

### Key Features

- [x] Inherits all GenericShare functionality
- [x] ERC20 compliance for standard token operations
- [x] ERC20Permit (EIP-2612) support for gasless approvals
- [x] ERC7575Share compliance for multi-asset vault integration
- [x] Controlled minting & burning functionality with owner access control
- [x] Two-step ownership transfer for secure administrative control
- [x] Predefined token metadata (name: "Generic USD", symbol: "GUSD")

## 2. Architecture

### Contract Hierarchy

```
Ownable2Step, ERC20, ERC20Permit
    ↑ inherits
IERC20Mintable
    ↑ implements
ERC20Mintable
    ↑ extends
IGenericShare, IERC7575Share
    ↑ implements
GenericShare
    ↑ extends
GenericUSD
```

### External Dependencies

- **GenericShare**: Base contract providing all token functionality
- **IController**: Controller interface for vault management integration

## 3. Implementation

### Contract Code

```solidity
contract GenericUSD is GenericShare {
    constructor(address controller) GenericShare(controller, "Generic USD", "GUSD") { }
}
```

### Constructor

```solidity
constructor(address controller)
```

**Description**: Initializes the GenericUSD token by calling the GenericShare constructor with predefined metadata

**Parameters**:

- `controller`: Address of the controller contract that will own this token and manage vaults

**Implementation Details**:

- Calls `GenericShare(controller, "Generic USD", "GUSD")`
- Sets token name to "Generic USD"
- Sets token symbol to "GUSD"
- Sets the controller as the owner of the contract
- Inherits 18 decimal places from ERC20 default

**State Changes**:

- Sets `_owner` to `controller` address
- Sets token metadata (`_name`, `_symbol`)
- Initializes ERC20 state (balances, allowances mappings)

## 4. Inherited Functionality

All functionality is inherited from GenericShare. See GenericShare specification for detailed function documentation.

### Core Functions (from GenericShare)

- `mint(address to, uint256 amount)` - Owner-only minting
- `burn(address from, address spender, uint256 amount)` - Owner-only burning with allowance checks
- `vault(address asset)` - Returns vault address for an asset
- `supportsInterface(bytes4 interfaceId)` - Interface detection
- `renounceOwnership()` - Disabled, always reverts

### ERC20 Functions (inherited)

- Standard ERC20 operations: transfer, approve, allowance, etc.
- `totalSupply()`, `balanceOf()`, `decimals()` (18), `name()`, `symbol()`
- ERC20Permit (EIP-2612) functions: `permit()`, `nonces()`, `DOMAIN_SEPARATOR()`

### Ownership Functions (inherited)

- `owner()` - Returns current owner
- `pendingOwner()` - Returns pending owner
- `transferOwnership(address newOwner)` - Initiate ownership transfer
- `acceptOwnership()` - Accept pending ownership transfer

## 5. Use Cases

### Protocol Integration

GenericUSD serves as:

- The primary share token for the Generic protocol
- A unified interface to multiple stablecoin vaults
- A synthetic stablecoin backed by diversified assets
- The token that users receive when depositing into the protocol

### Controller Relationship

The controller (owner) can:

- Mint GenericUSD tokens when users deposit assets
- Burn GenericUSD tokens when users redeem assets (with allowance checks if burning on behalf of another address)
- Manage the relationship between assets and their corresponding vaults
- Coordinate rebalancing operations across vaults

## 6. Security Considerations

### Access Control

- Only the controller can mint and burn tokens
- Ownership transfer requires two-step process for safety
- Ownership renunciation is disabled to maintain protocol control

### Asset Backing

- GenericUSD represents claims on underlying vault assets
- Controller ensures proper asset backing through mint/burn operations
- Vault mappings are managed by the controller for consistency

## 7. Events

### Inherited Events

All events are inherited from GenericShare:

- `Mint(address indexed to, uint256 amount)`
- `Burn(address indexed from, uint256 amount)`
- `Transfer(address indexed from, address indexed to, uint256 value)` (ERC20)
- `Approval(address indexed owner, address indexed spender, uint256 value)` (ERC20)
- `OwnershipTransferStarted(address indexed previousOwner, address indexed newOwner)`
- `OwnershipTransferred(address indexed previousOwner, address indexed newOwner)`
