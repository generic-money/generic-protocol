# Contract Specification: USDM

## 1. Overview

### Purpose
USDM is a synthetic asset backed by multiple stablecoin vaults, serving as the Share contract in the ERC7575 Multi-asset vault standard. It implements the IUSDM interface to provide controlled minting and burning capabilities with owner-based access control. The contract acts as a central share token that represents proportional claims against a diversified basket of stablecoin assets managed by various ERC7575Vault strategies.

### Key Features
- [x] ERC20 compliance for standard token operations
- [x] ERC7575Share compliance for multi-asset vault integration
- [x] Controlled minting functionality with owner access control
- [x] Controlled burning functionality with owner access control
- [x] Two-step ownership transfer for secure administrative control
- [x] Immutable implementation (no upgradeability)

## 2. Architecture

### Contract Hierarchy
```
Implements Interfaces:
├── IUSDM
├── IERC7575Share
└── IERC20

Inherits From:
├── Ownable2Step
└── ERC20
```

### External Dependencies
- **IUSDM**: Custom interface defining owner-based access control and ERC7575Share compliance
- **IERC7575Share**: Share token interface for multi-asset vault systems
- **Ownable2Step**: Two-step ownership transfer mechanism from OpenZeppelin
- **ERC20**: Standard ERC20 token interface from OpenZeppelin


## 3. State Variables

### Storage Layout
```solidity
address private _owner;                  // Current owner
address private _pendingOwner;           // Pending owner for two-step transfer

string private _name;                    // ERC20 token name
string private _symbol;                  // ERC20 token symbol
uint8 private _decimals;                 // ERC20 decimals (18)

uint256 private _totalSupply;            // Current total supply

mapping(address => uint256) private _balances;

mapping(address => mapping(address => uint256)) private _allowances;
```

## 4. Functions Specification

### Constructor

```solidity
constructor(string memory name_, string memory symbol_, address owner_)
```

**Description**: Initializes the USDM token with metadata and initial owner

**Parameters**:
- `name_`: Token name (e.g., "USDM Stablecoin")
- `symbol_`: Token symbol (e.g., "USDM")
- `owner_`: Initial owner address

---

### mint(address to, uint256 amount)

**Description**: Mints new USDM tokens to the specified address, increasing total supply

**Access Control**: External, only callable by owner

**Parameters**:
- `to`: Address to receive the newly minted tokens
- `amount`: Amount of tokens to mint

**Preconditions**:
- Caller must be the owner
- `to != address(0)`
- `amount > 0`

**State Changes**:
1. Increases `_totalSupply` by `amount`
2. Increases `_balances[to]` by `amount`

**Postconditions**:
- Total supply increased by exact amount
- Recipient balance increased by exact amount

**Events**:
- `Mint(to, amount)`
- `Transfer(address(0), to, amount)`

**Reverts**:
- `OwnableUnauthorizedAccount(address account)` - When caller is not the owner
- `ZeroAddress()` - When `to` is zero address
- `ZeroAmount()` - When `amount` is zero

**CEI Pattern**: ✅ [Checks → Effects → No interactions]

**Security Notes**:
- Owner-only access prevents unauthorized inflation
- Zero address check prevents token loss

---

### burn(address from, uint256 amount)

**Description**: Burns tokens from the specified address, decreasing total supply

**Access Control**: External, only callable by owner

**Parameters**:
- `from`: Address to burn tokens from
- `amount`: Amount of tokens to burn

**Preconditions**:
- Caller must be the owner
- `from != address(0)`
- `amount > 0`
- `_balances[from] >= amount`

**State Changes**:
1. Decreases `_totalSupply` by `amount`
2. Decreases `_balances[from]` by `amount`

**Postconditions**:
- Total supply decreased by exact amount
- Target balance decreased by exact amount

**Events**:
- `Burn(from, amount)`
- `Transfer(from, address(0), amount)`

**Reverts**:
- `OwnableUnauthorizedAccount(address account)` - When caller is not the owner
- `ZeroAddress()` - When `from` is zero address
- `ZeroAmount()` - When `amount` is zero
- `InsufficientBalance()` - When `from` has insufficient balance

**CEI Pattern**: ✅ [Checks → Effects → No interactions]

**Security Notes**:
- Owner-only access prevents unauthorized deflation
- Balance check prevents underflow
- Proper event emission for transparency

---

### transferOwnership(address newOwner)

**Description**: Initiates the two-step ownership transfer process

**Access Control**: External, only callable by current owner

**Parameters**:
- `newOwner`: Address to transfer ownership to

**Preconditions**:
- Caller must be current owner
- `newOwner != address(0)`

**State Changes**:
1. Sets `_pendingOwner = newOwner`

**Events**:
- `OwnershipTransferStarted(owner(), newOwner)`

**Reverts**:
- `OwnableUnauthorizedAccount(address account)` - When caller is not owner
- `OwnableInvalidOwner(address owner)` - When newOwner is zero address

**CEI Pattern**: ✅ [Checks → Effects → No interactions]

---

### acceptOwnership()

**Description**: Completes the two-step ownership transfer process

**Access Control**: External, only callable by pending owner

**Parameters**: None

**Preconditions**:
- Caller must be the pending owner
- Pending owner must be set

**State Changes**:
1. Sets `_owner = _pendingOwner`
2. Sets `_pendingOwner = address(0)`

**Events**:
- `OwnershipTransferred(previousOwner, newOwner)`

**Reverts**:
- `OwnableUnauthorizedAccount(address account)` - When caller is not pending owner

**CEI Pattern**: ✅ [Checks → Effects → No interactions]

---

### renounceOwnership()

**Description**: This function is intentionally disabled. USDM cannot be without an owner.

**Access Control**: External, only callable by current owner

**Parameters**: None

**Behavior**:
- Always reverts with `RenounceOwnershipDisabled()`

**Reverts**:
- `RenounceOwnershipDisabled()` - Renouncing ownership is not allowed for USDM

**Security Notes**:
- Ensures the contract always has an owner for mint/burn access control
- Prevents accidental or malicious loss of administrative control

---

### vault(address asset) → address

**Description**: Returns the vault address for a given asset, enabling vault discovery in the ERC7575 system

**Access Control**: External view function

**Parameters**:
- `asset`: Address of the asset to query

**Returns**: Address of the vault managing this asset, or address(0) if not registered

**Implementation**: Should return the appropriate ERC7575Vault address for the given asset

**Usage**: Allows users and integrators to discover which vault to interact with for a specific asset

**Security Notes**:
- Returns address(0) for unsupported assets
- Used for vault discovery in multi-asset systems

---

### supportsInterface(bytes4 interfaceId) → bool

**Description**: ERC165 interface detection for IERC7575Share compliance

**Access Control**: External view function

**Parameters**:
- `interfaceId`: Interface identifier to check

**Returns**: True if the interface is supported

**Supported Interfaces**:
- `IERC7575Share`
- `IERC165`

---

### Standard ERC20 Functions

The contract implements all standard ERC20 functions:
- `transfer(address to, uint256 amount)`
- `transferFrom(address from, address to, uint256 amount)`
- `approve(address spender, uint256 amount)`
- `balanceOf(address account)`
- `totalSupply()`
- `allowance(address owner, address spender)`

These follow standard ERC20 behavior.

## 5. Security Considerations

### Access Control Matrix

**mint()**:
- Owner: ✅
- User: ❌
- External Contract: ❌

**burn()**:
- Owner: ✅
- User: ❌
- External Contract: ❌

**Ownership Management**:
- Owner: ✅ (two-step transfer)
- User: ❌
- External Contract: ❌

**ERC20 Operations**:
- Owner: ✅
- User: ✅
- External Contract: ✅

### Known Risks & Mitigations

**Ownership Transfer Risk** (Medium):
- Risk: Incorrect ownership transfer could lock contract
- Mitigation: Two-step ownership transfer prevents accidental transfers

### Invariants (Must Always Hold)

1. **Balance Conservation**: `sum(balanceOf[i]) == totalSupply` for all addresses i
2. **Ownership Consistency**: Only the owner can call restricted functions

### Audit Checklist

- [x] No use of `delegatecall` to untrusted contracts
- [x] No use of `tx.origin` for authorization
- [x] All external calls happen after state changes
- [x] Critical functions have reentrancy protection (not needed - no external calls)
- [x] Integer operations checked for overflow/underflow (Solidity 0.8+)
- [x] No unbounded loops over user-supplied data
- [x] Events emitted for all state-changing operations
- [x] Access control on all admin functions
- [x] Pause mechanism tested and working
- [ ] Storage gaps for upgradeability (not applicable - immutable)
