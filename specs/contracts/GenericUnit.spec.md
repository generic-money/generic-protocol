# Contract Specification: GenericUnit

## 1. Overview

### Purpose
GenericUnit is a mintable ERC20 token that represents stable unit within the Generic Protocol. It serves as the Share contract in the ERC7575 Multi-asset vault standard. It implements controlled minting and burning capabilities with owner-based access control and acts as a central token representing claims against a diversified basket of stablecoin assets managed by various vault strategies.

**Note**: This specification covers the main GenericUnit contract. A simplified Layer 2 variant (`GenericUnitL2`) also exists that inherits only from `ERC20Mintable` without the ERC7575Share functionality or vault discovery capabilities.

### Key Features
- [x] ERC20 compliance for standard token operations
- [x] ERC7575Share compliance for multi-asset vault integration
- [x] Controlled minting & burning functionality with owner access control
- [x] Two-step ownership transfer for secure administrative control
- [x] Disabled ownership renunciation to maintain protocol control
- [x] Vault discovery through controller integration

## 2. Architecture

### Contract Hierarchy
```
Ownable2Step, ERC20, ERC20Permit
    ↑ inherits
ERC20Mintable
    ↑ inherits
IGenericShare, IERC7575Share, IERC20, IERC165
    ↑ implements
GenericUnit
```

### External Dependencies
- **IGenericShare**: Interface defining minting/burning functionality (extends IERC20Mintable and IERC7575Share)
- **IERC20Mintable**: Interface for controlled minting/burning functionality
- **IERC7575Share**: Share token interface for multi-asset vault systems
- **IController**: Controller interface for vault management
- **ERC20Mintable**: Base implementation with controlled minting and burning capabilities
- **Ownable2Step**: Two-step ownership transfer mechanism from OpenZeppelin
- **ERC20**: Standard ERC20 token implementation from OpenZeppelin
- **ERC20Permit**: EIP-2612 permit functionality for gasless approvals
- **IERC165**: Interface detection support from OpenZeppelin

### Inheritance Tree
- `ERC20Mintable` - Controlled minting/burning with ownership and permit functionality
  - `Ownable2Step` - Secure two-step ownership transfer with access control
  - `ERC20` - Standard fungible token implementation
  - `ERC20Permit` - EIP-2612 permit functionality for gasless approvals
- `IGenericShare` - Custom interface combining mintable and share functionality

## 3. State Variables

### Inherited State (from Ownable2Step)
```solidity
address private _owner;          // Current owner address
address private _pendingOwner;   // Pending owner for two-step transfer
```

### Inherited State (from ERC20)
```solidity
string private _name;            // Token name
string private _symbol;          // Token symbol
uint256 private _totalSupply;    // Total token supply
mapping(address => uint256) private _balances;                      // User balances
mapping(address => mapping(address => uint256)) private _allowances; // Spending allowances
```

### Inherited State (from ERC20Permit)
```solidity
mapping(address => uint256) private _nonces;  // Permit nonces for each address
bytes32 private _CACHED_DOMAIN_SEPARATOR;     // Cached domain separator
uint256 private _CACHED_CHAIN_ID;             // Cached chain ID
bytes32 private _HASHED_NAME;                 // Hashed token name
bytes32 private _HASHED_VERSION;              // Hashed version
bytes32 private _TYPE_HASH;                   // EIP-712 type hash
```

## 4. Custom Errors

### RenounceOwnershipDisabled()

**Description**: Error thrown when attempting to renounce ownership

**Purpose**: GenericUnit intentionally disables ownership renunciation to ensure the contract always has an owner for mint/burn access control

**When Thrown**: Called when `renounceOwnership()` is invoked

## 5. Functions Specification

### Constructor

```solidity
constructor(address controller, string memory name, string memory symbol)
```

**Description**: Initializes the GenericUnit token with metadata and sets the controller as owner

**Parameters**:
- `controller`: Address to be set as the owner (typically the Controller contract)
- `name`: Token name
- `symbol`: Token symbol

**Implementation Details**:
- Calls `ERC20Mintable(controller, name, symbol)` constructor
- ERC20Mintable constructor internally calls:
  - `Ownable(controller)` to set initial owner
  - `ERC20(name, symbol)` to set token metadata
  - `ERC20Permit(name)` to initialize permit functionality
- Sets decimals to 18 (ERC20 default)

**State Changes**:
- Sets `_owner` to `controller` address
- Sets token metadata (`_name`, `_symbol`)
- Initializes ERC20 mappings
- Initializes permit-related state variables

**Access Control**: Constructor (one-time execution)

---

### mint(address to, uint256 amount)

**Description**: Mints new GenericUnit tokens to the specified address, increasing total supply

**Access Control**: External, only callable by owner (`onlyOwner` modifier)

**Implementation**: Inherited from `ERC20Mintable`

**Parameters**:
- `to`: Address to receive the newly minted tokens
- `amount`: Amount of tokens to mint

**Requirements**:
- Caller must be the owner
- `to` cannot be the zero address (enforced by ERC20 `_mint`)

**Implementation Flow**:
1. Validates caller is owner (via `onlyOwner`)
2. Calls internal `_mint(to, amount)` from ERC20
3. Emits custom `Mint(to, amount)` event

**State Changes**:
- Increases `_totalSupply` by `amount`
- Increases `_balances[to]` by `amount`

**Events Emitted**:
- `Mint(to, amount)` - Custom event for minting transparency
- `Transfer(address(0), to, amount)` - Standard ERC20 transfer event

**Security Notes**:
- Owner-only access prevents unauthorized inflation
- Uses OpenZeppelin's battle-tested `_mint` implementation

---

### burn(address from, address spender, uint256 amount)

**Description**: Burns tokens from the specified address, decreasing total supply

**Access Control**: External, only callable by owner (`onlyOwner` modifier)

**Implementation**: Inherited from `ERC20Mintable`

**Parameters**:
- `from`: Address to burn tokens from
- `spender`: Address initiating the burn (for allowance checks if different from `from`)
- `amount`: Amount of tokens to burn

**Requirements**:
- Caller must be the owner
- `from` cannot be the zero address (enforced by ERC20 `_burn`)
- `from` must have sufficient balance (enforced by ERC20 `_burn`)
- If `from` is different from `spender`, `spender` must have allowance for `from`'s tokens

**Implementation Flow**:
1. Validates caller is owner (via `onlyOwner`)
2. Calls internal `_burn(from, amount)` from ERC20
3. If `from != spender`, calls `_spendAllowance(from, spender, amount)` to check and decrease allowance
4. Emits custom `Burn(from, amount)` event

**State Changes**:
- Decreases `_totalSupply` by `amount`
- Decreases `_balances[from]` by `amount`
- If `from != spender`, decreases `_allowances[from][spender]` by `amount`

**Events Emitted**:
- `Burn(from, amount)` - Custom event for burning transparency
- `Transfer(from, address(0), amount)` - Standard ERC20 transfer event

**Reverts**:
- `OwnableUnauthorizedAccount(address account)` - When caller is not owner
- `ERC20InsufficientBalance(address from, uint256 balance, uint256 needed)` - When insufficient balance
- `ERC20InvalidSender(address sender)` - When `from` is zero address
- `ERC20InsufficientAllowance(address spender, uint256 allowance, uint256 needed)` - When insufficient allowance

**Security Notes**:
- Owner-only access prevents unauthorized deflation
- Uses OpenZeppelin's battle-tested `_burn` and `_spendAllowance` implementations
- Allowance checks ensure proper authorization when burning on behalf of another address

---

### renounceOwnership()

**Description**: Intentionally disabled function that always reverts

**Access Control**: Public pure function (overrides Ownable2Step)

**Behavior**: Always reverts with `RenounceOwnershipDisabled()`

**Purpose**:
- Ensures the contract always has an owner for mint/burn access control
- Prevents accidental or malicious loss of administrative control
- Maintains protocol security by requiring an active owner

**Implementation**: Inherited from `ERC20Mintable`
```solidity
function renounceOwnership() public pure override {
    revert RenounceOwnershipDisabled();
}
```

---

### vault(address asset) → address

**Description**: Returns the vault address for a given asset by querying the controller

**Access Control**: External view function

**Parameters**:
- `asset`: Address of the asset to query

**Returns**: Address of the vault managing this asset

**Implementation**:
```solidity
function vault(address asset) external view returns (address) {
    return IController(owner()).vaultFor(asset);
}
```
- Delegates vault discovery to the controller

**Usage**:
- Enables vault discovery in the ERC7575 system
- Allows users and integrators to find the appropriate vault for an asset

**Notes**:
- Vault changes do not emit VaultChange event as this is handled by the Controller
- Returns the controller's current vault mapping for the asset

---

### supportsInterface(bytes4 interfaceId) → bool

**Description**: Checks if the contract supports a specific interface (ERC165 compliance)

**Access Control**: External pure function

**Parameters**:
- `interfaceId`: The interface identifier to check

**Returns**: True if the interface is supported, false otherwise

**Supported Interfaces**:
- `IERC165` - Interface detection (0x01ffc9a7)
- `IERC20` - Standard token interface (0x36372b07)
- `IERC7575Share` - Multi-asset share interface (0xf815c03d)

**Implementation**:
```solidity
function supportsInterface(bytes4 interfaceId) external pure returns (bool) {
    return interfaceId == type(IERC165).interfaceId
        || interfaceId == type(IERC20).interfaceId
        || interfaceId == type(IERC7575Share).interfaceId;
}
```

## 6. Inherited Functions

### From Ownable2Step

**owner() → address**:
- Returns the current owner address
- Used for access control validation

**pendingOwner() → address**:
- Returns the pending owner address during two-step transfer
- Returns zero address if no transfer is pending

**transferOwnership(address newOwner)**:
- Initiates two-step ownership transfer
- Sets `_pendingOwner` to `newOwner`
- Emits `OwnershipTransferStarted` event

**acceptOwnership()**:
- Completes two-step ownership transfer
- Must be called by pending owner
- Updates `_owner` and clears `_pendingOwner`
- Emits `OwnershipTransferred` event

### From ERC20

**Standard Token Functions**:
- `totalSupply()` - Returns total token supply
- `balanceOf(address account)` - Returns account balance
- `transfer(address to, uint256 amount)` - Transfers tokens
- `allowance(address owner, address spender)` - Returns spending allowance
- `approve(address spender, uint256 amount)` - Approves spending
- `transferFrom(address from, address to, uint256 amount)` - Transfers on behalf

**Metadata Functions**:
- `name()` - Returns token name
- `symbol()` - Returns token symbol
- `decimals()` - Returns 18 (default)

### From ERC20Permit

**Permit Functions**:
- `permit(address owner, address spender, uint256 value, uint256 deadline, uint8 v, bytes32 r, bytes32 s)` - Approves spender via signature
- `nonces(address owner)` - Returns current nonce for permit
- `DOMAIN_SEPARATOR()` - Returns EIP-712 domain separator

## 7. Events

### Custom Events

**Mint(address indexed to, uint256 amount)**:
- Emitted when tokens are minted
- Provides transparency for supply increases

**Burn(address indexed from, uint256 amount)**:
- Emitted when tokens are burned
- Provides transparency for supply decreases

### Inherited Events

**From ERC20**:
- `Transfer(address indexed from, address indexed to, uint256 value)`
- `Approval(address indexed owner, address indexed spender, uint256 value)`

**From Ownable2Step**:
- `OwnershipTransferStarted(address indexed previousOwner, address indexed newOwner)`
- `OwnershipTransferred(address indexed previousOwner, address indexed newOwner)`

## 8. Security Considerations

### Access Control Matrix

**mint()**:
- Owner: ✅
- User: ❌
- External Contract: ❌

**burn()**:
- Owner: ✅
- User: ❌
- External Contract: ❌

**Note**: The burn function includes allowance checks when `from` != `spender`, allowing authorized burning of tokens on behalf of another address.

**Ownership Management**:
- Owner: ✅ (two-step transfer only)
- renounceOwnership: ❌ (always reverts)

**ERC20 Operations**:
- All users: ✅

### Security Features

**Two-Step Ownership Transfer**:
- Prevents accidental ownership loss
- Requires explicit acceptance by new owner
- Reduces risk of typos in ownership transfer

**Disabled Ownership Renunciation**:
- Ensures contract always has an owner
- Maintains protocol control capabilities
- Prevents loss of mint/burn functionality

**Owner-Only Minting/Burning**:
- Prevents unauthorized token creation/destruction
- Ensures proper asset backing through controller
- Maintains token economic model

**Battle-Tested Base Contracts**:
- Uses OpenZeppelin's audited ERC20 implementation
- Inherits from proven Ownable2Step contract
- Includes ERC20Permit for gasless approvals (EIP-2612)
- Leverages community-validated security patterns
- ERC20Mintable provides controlled supply management

## 9. Integration Patterns

### Controller Integration

The GenericUnit token is designed to work with a Controller contract:

```solidity
// Controller manages vaults and mints/burns GenericUnit tokens
contract Controller {
    GenericUnit public unitToken;

    function deposit(address asset, uint256 amount) external {
        // Handle asset deposit to appropriate vault
        // Mint GenericUnit tokens to user
        unitToken.mint(user, shares);
    }

    function redeem(uint256 shares) external {
        // Burn GenericUnit tokens from user
        unitToken.burn(user, user, shares);
        // Withdraw assets from vaults to user
    }
}
```

### Multi-Asset Vault System

GenericUnit integrates with ERC7575 vaults:

```solidity
// Users query vault addresses for specific assets
address usdcVault = unitToken.vault(USDC_ADDRESS);
address usdtVault = unitToken.vault(USDT_ADDRESS);

// Vault addresses are managed by the controller
// GenericUnit delegates vault discovery to controller
```

### User Interaction Patterns

**Standard Token Operations**:
```solidity
// Users can transfer GenericUnit tokens normally
unitToken.transfer(recipient, amount);
unitToken.approve(spender, amount);

// Check balances and allowances
uint256 balance = unitToken.balanceOf(user);
uint256 allowance = unitToken.allowance(owner, spender);
```

**Gasless Approvals (EIP-2612)**:
```solidity
// Users can approve spending via signature without gas
unitToken.permit(owner, spender, amount, deadline, v, r, s);

// Check current nonce for permit
uint256 nonce = unitToken.nonces(owner);
```

**Vault Discovery**:
```solidity
// Find which vault manages a specific asset
address vault = unitToken.vault(assetAddress);
```

## 10. Use Cases

### Synthetic Stablecoin

GenericUnit serves as:
- A unified token backed by multiple stablecoin vaults (USDC, USDT, USDS)
- A synthetic asset representing diversified stablecoin exposure
- A mechanism for users to gain exposure to multiple assets through a single token

### Protocol Token

In the Generic protocol:
- Users receive GenericUnit tokens when depositing assets
- GenericUnit tokens can be redeemed for underlying vault assets
- The controller manages the relationship between deposits/withdrawals and token supply

### Yield-Bearing Asset

Through vault integration:
- Underlying assets generate yield in various strategies
- GenericUnit token value may appreciate based on vault performance
- Users maintain exposure to yield while holding a single token

### Cross-Asset Rebalancing

The controller can:
- Rebalance assets across vaults without affecting user GenericUnit balances
- Optimize yield strategies while maintaining token backing
- Respond to market conditions through automated rebalancing