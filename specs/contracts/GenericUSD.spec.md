# Contract Specification: GenericUSD

## 1. Overview

### Purpose

GenericUSD is a fully collateralized, omnichain stablecoin implementation that serves as a whitelabeled unit token within the Generic Protocol ecosystem. It wraps underlying Generic units (value units), enabling seamless integration with the protocol's ERC-4626 vault infrastructure while maintaining 1:1 parity through wrap/unwrap mechanisms. GenericUSD provides a branded interface for the Generic USD token with predefined name and symbol, while offering wrapping/unwrapping functionality for underlying unit tokens.

### Key Features

- [x] Whitelabeled unit token wrapping underlying Generic units
- [x] ERC20 compliance for standard token operations
- [x] ERC20Permit (EIP-2612) support for gasless approvals
- [x] 1:1 wrapping and unwrapping of underlying unit tokens
- [x] Upgradeable proxy pattern for future enhancements
- [x] Safe token transfers using OpenZeppelin's SafeERC20
- [x] Event emission for transparent tracking of wrap/unwrap operations
- [x] Predefined token metadata (name: "Generic USD", symbol: "GUSD")

## 2. Architecture

### Contract Hierarchy

```
ERC20Upgradeable, ERC20PermitUpgradeable
    ↑ inherits
IWhitelabeledUnit
    ↑ implements
WhitelabeledUnitUpgradeable
    ↑ extends
GenericUSD
```

### External Dependencies

- **WhitelabeledUnitUpgradeable**: Base contract providing wrapping/unwrapping functionality
- **IWhitelabeledUnit**: Interface defining core wrap/unwrap operations
- **ERC20PermitUpgradeable**: Upgradeable ERC20 with permit functionality
- **IERC20**: Standard ERC20 interface for underlying unit token
- **SafeERC20**: Safe token transfer utilities from OpenZeppelin

## 3. Implementation

### Contract Code

```solidity
contract GenericUSD is WhitelabeledUnitUpgradeable {
    /**
     * @notice Initializes the GenericUSD contract with the specified underlying unit token
     * @param genericUnit The address of the underlying unit token to wrap
     */
    function initialize(IERC20 genericUnit) external initializer {
        __WhitelabeledUnit_init("Generic USD", "GUSD", genericUnit);
    }
}
```

### Initialization Pattern

GenericUSD uses the upgradeable proxy pattern with an `initialize` function instead of a constructor. This enables:
- Future contract upgrades while preserving state
- Deployment through proxy contracts
- Gas-efficient deployment patterns

The initialization sets:
- Token name: "Generic USD"
- Token symbol: "GUSD"
- Underlying unit token address for wrapping operations

### initialize(IERC20 genericUnit)

```solidity
function initialize(IERC20 genericUnit) external initializer
```

**Description**: Initializes the GenericUSD contract with the specified underlying unit token

**Parameters**:

- `genericUnit`: Address of the underlying Generic unit token to wrap

**Implementation Details**:

- Calls `__WhitelabeledUnit_init("Generic USD", "GUSD", genericUnit)`
- Sets token name to "Generic USD"
- Sets token symbol to "GUSD"
- Configures the underlying unit token for wrapping operations
- Uses upgradeable initializer pattern

**State Changes**:

- Sets token metadata (`_name`, `_symbol`)
- Sets `_genericUnit` to the provided unit token address
- Initializes ERC20 and ERC20Permit state

**Access Control**: Can only be called once during proxy deployment

## 4. Core Functionality

### Wrapping/Unwrapping Operations

#### wrap(address owner, uint256 amount)

```solidity
function wrap(address owner, uint256 amount) external virtual
```

**Description**: Wraps underlying unit tokens into GenericUSD tokens for a specified owner

**Parameters**:
- `owner`: Address that will receive the minted GenericUSD tokens
- `amount`: Amount of underlying unit tokens to wrap

**Implementation**:
- Transfers `amount` of underlying unit tokens from caller to this contract
- Mints equivalent `amount` of GenericUSD tokens to `owner`
- Maintains 1:1 parity between underlying units and GenericUSD

**Events**: Emits `Wrapped(owner, amount)`

#### unwrap(address owner, address recipient, uint256 amount)

```solidity
function unwrap(address owner, address recipient, uint256 amount) external virtual
```

**Description**: Unwraps GenericUSD tokens back to underlying unit tokens

**Parameters**:
- `owner`: Address that owns the GenericUSD tokens to be unwrapped
- `recipient`: Address that will receive the underlying unit tokens
- `amount`: Amount of GenericUSD tokens to burn and unit tokens to receive

**Implementation**:
- Burns `amount` of GenericUSD tokens from owner's balance
- If caller is not owner, checks and spends allowance
- Transfers equivalent `amount` of underlying unit tokens to recipient
- Maintains 1:1 parity in reverse direction

**Events**: Emits `Unwrapped(owner, recipient, amount)`

### View Functions

#### genericUnit() → address

```solidity
function genericUnit() external view returns (address)
```

**Description**: Returns the address of the underlying Generic unit token

**Returns**: Contract address of the underlying unit token that backs GenericUSD

#### decimals() → uint8

```solidity
function decimals() public view override returns (uint8)
```

**Description**: Returns the number of decimals used by GenericUSD

**Implementation**: Matches the decimals of the underlying unit token for consistency

### Inherited ERC20 Functions

- Standard ERC20 operations: `transfer()`, `approve()`, `allowance()`, etc.
- `totalSupply()`, `balanceOf()`, `name()`, `symbol()`
- ERC20Permit (EIP-2612) functions: `permit()`, `nonces()`, `DOMAIN_SEPARATOR()`

## 5. Use Cases

### Whitelabeled Stablecoin

GenericUSD serves as:

- A branded, user-friendly wrapper around underlying Generic unit tokens
- A fully collateralized omnichain stablecoin with 1:1 backing
- A seamless interface for users to interact with Generic Protocol assets
- A stable unit of account with custom branding (name: "Generic USD", symbol: "GUSD")

### Wrapping Operations

Users and integrators can:

- **Wrap**: Convert underlying unit tokens into GenericUSD for branded exposure
- **Unwrap**: Redeem GenericUSD back to underlying unit tokens at any time
- **Transfer**: Use standard ERC20 operations for GenericUSD transfers
- **Permit**: Use gasless approvals via EIP-2612 permit functionality

### Protocol Integration

- Provides a stable, branded interface for DeFi integrations
- Maintains 1:1 parity with underlying Generic units through transparent wrapping
- Enables cross-chain deployment through upgradeable proxy pattern
- Supports yield-bearing underlying assets while maintaining stable GenericUSD value

## 6. Security Considerations

### Wrapping Mechanics

- **1:1 Parity**: GenericUSD maintains strict 1:1 conversion with underlying unit tokens
- **Safe Transfers**: Uses OpenZeppelin's SafeERC20 for all underlying token operations
- **Allowance Checks**: Proper authorization checks when unwrapping on behalf of another address

### Upgradeable Pattern

- **Proxy Safety**: Implementation contract constructor disables initializers
- **Initialization**: Single initialization prevents configuration tampering
- **State Preservation**: Upgrades preserve all token balances and state

### Asset Security

- **Backing Guarantee**: Every GenericUSD token is backed 1:1 by underlying unit tokens
- **Transparent Operations**: All wrap/unwrap operations emit events for transparency
- **No Mint/Burn Control**: No centralized minting - only conversion between token forms

## 7. Events

### WhitelabeledUnit Events

- `Wrapped(address indexed owner, uint256 amount)` - Emitted when underlying tokens are wrapped
- `Unwrapped(address indexed owner, address indexed recipient, uint256 amount)` - Emitted when GenericUSD is unwrapped

### Inherited ERC20 Events

- `Transfer(address indexed from, address indexed to, uint256 value)` - Standard ERC20 transfers
- `Approval(address indexed owner, address indexed spender, uint256 value)` - Standard ERC20 approvals

### Upgradeable Events

- `Initialized(uint8 version)` - Emitted when contract is initialized
