# Contract Specification: GenericShareL2

## 1. Overview

### Purpose
GenericShareL2 is a Layer 2 mirror of the GenericShare token with minting capabilities and interface support detection. It extends ERC20Mintable to provide a mintable ERC20 token that serves as a cross-chain representation of the GenericShare token deployed on Mainnet. The coordinator address receives mint/burn privileges upon deployment, enabling controlled token operations for bridging and coordination with the main protocol.

### Key Features
- [x] ERC20 compliance for standard token operations
- [x] Controlled minting & burning functionality with coordinator access control
- [x] Interface detection support (IERC165, IERC20)
- [x] Two-step ownership transfer for secure administrative control
- [x] Disabled ownership renunciation to maintain protocol control
- [x] EIP-2612 permit functionality for gasless approvals
- [x] Simplified L2 implementation without ERC7575Share complexity

## 2. Architecture

### Contract Hierarchy
```
Ownable2Step, ERC20, ERC20Permit
    ↑ inherits
ERC20Mintable
    ↑ inherits
IERC20Mintable, IERC165
    ↑ implements
GenericShareL2
```

### External Dependencies
- **ERC20Mintable**: Base implementation with controlled minting and burning capabilities
- **Ownable2Step**: Two-step ownership transfer mechanism from OpenZeppelin
- **ERC20**: Standard ERC20 token implementation from OpenZeppelin
- **ERC20Permit**: EIP-2612 permit functionality for gasless approvals
- **IERC20Mintable**: Interface for controlled minting/burning functionality
- **IERC165**: Interface detection support from OpenZeppelin
- **IERC20**: Standard ERC20 interface from OpenZeppelin

### Inheritance Tree
- `ERC20Mintable` - Controlled minting/burning with ownership and permit functionality
  - `Ownable2Step` - Secure two-step ownership transfer with access control
  - `ERC20` - Standard fungible token implementation
  - `ERC20Permit` - EIP-2612 permit functionality for gasless approvals

## 3. Interface Definition

```solidity
interface IGenericShareL2 {
    // Events (inherited from ERC20Mintable/IERC20Mintable)
    event Mint(address indexed to, uint256 amount);
    event Burn(address indexed from, uint256 amount);

    // Custom Errors (inherited from ERC20Mintable)
    error RenounceOwnershipDisabled();

    // Core Functions
    function mint(address to, uint256 amount) external;
    function burn(address from, address spender, uint256 amount) external;
    function supportsInterface(bytes4 interfaceId) external pure returns (bool);

    // Inherited ERC20 Functions
    function transfer(address to, uint256 amount) external returns (bool);
    function approve(address spender, uint256 amount) external returns (bool);
    function transferFrom(address from, address to, uint256 amount) external returns (bool);
    function balanceOf(address account) external view returns (uint256);
    function totalSupply() external view returns (uint256);
    function allowance(address owner, address spender) external view returns (uint256);

    // Metadata Functions
    function name() external view returns (string memory);
    function symbol() external view returns (string memory);
    function decimals() external view returns (uint8);

    // Ownership Functions
    function owner() external view returns (address);
    function pendingOwner() external view returns (address);
    function transferOwnership(address newOwner) external;
    function acceptOwnership() external;
    function renounceOwnership() external pure;

    // Permit Functions (EIP-2612)
    function permit(address owner, address spender, uint256 value, uint256 deadline, uint8 v, bytes32 r, bytes32 s) external;
    function nonces(address owner) external view returns (uint256);
    function DOMAIN_SEPARATOR() external view returns (bytes32);
}
```

## 4. State Variables

### Storage Layout (Inherited from Base Contracts)

```solidity
// From Ownable2Step
address private _owner;                  // Current owner address
address private _pendingOwner;           // Pending owner for two-step transfer

// From ERC20
string private _name;                    // Token name
string private _symbol;                  // Token symbol
uint256 private _totalSupply;            // Total token supply
mapping(address => uint256) private _balances;                      // User balances
mapping(address => mapping(address => uint256)) private _allowances; // Spending allowances

// From ERC20Permit
mapping(address => uint256) private _nonces;     // Permit nonces for each address
bytes32 private _HASHED_NAME;                    // Cached domain separator components
bytes32 private _HASHED_VERSION;
uint256 private _CACHED_CHAIN_ID;
address private _CACHED_THIS;
bytes32 private _CACHED_DOMAIN_SEPARATOR;
```

### Constants
```solidity
// Interface IDs for supportsInterface
bytes4 private constant INTERFACE_ID_ERC165 = 0x01ffc9a7;
bytes4 private constant INTERFACE_ID_ERC20 = 0x36372b07;
```

## 5. Functions Specification

### Constructor

```solidity
constructor(address coordinator, string memory name, string memory symbol)
```

**Description**: Initializes the GenericShareL2 token with metadata and sets the coordinator as owner

**Parameters**:
- `coordinator`: Address to be set as the owner (typically a cross-chain coordinator contract)
- `name`: Token name (e.g., "Meta Share L2")
- `symbol`: Token symbol (e.g., "META")

**Validation**:
- `coordinator` cannot be the zero address (enforced by Ownable constructor)

**State Changes**:
- Sets `_owner` to `coordinator` address
- Sets token metadata (`_name`, `_symbol`)
- Initializes ERC20 mappings and permit domain separator
- Sets decimals to 18 (ERC20 default)

**Access Control**: Constructor (one-time execution)

---

### mint(address to, uint256 amount)

**Description**: Mints new GenericShareL2 tokens to the specified address, increasing total supply

**Access Control**: External, only callable by owner (`onlyOwner` modifier)

**Parameters**:
- `to`: Address to receive the newly minted tokens
- `amount`: Amount of tokens to mint

**Preconditions**:
- Caller must be the owner
- `to` cannot be the zero address (enforced by ERC20 `_mint`)

**State Changes**:
1. Increases `_totalSupply` by `amount`
2. Increases `_balances[to]` by `amount`

**Postconditions**:
- Total supply increased by `amount`
- Recipient balance increased by `amount`

**Events**:
- `Mint(to, amount)` - Custom event for minting transparency
- `Transfer(address(0), to, amount)` - Standard ERC20 transfer event

**Reverts**:
- `OwnableUnauthorizedAccount(address account)` - When caller is not owner
- `ERC20InvalidReceiver(address receiver)` - When `to` is zero address

**CEI Pattern**: ✅ [Checks → Effects → Interactions]
**Security Notes**:
- Owner-only access prevents unauthorized inflation
- Uses OpenZeppelin's battle-tested `_mint` implementation

---

### burn(address from, address spender, uint256 amount)

**Description**: Burns tokens from the specified address, decreasing total supply, with allowance checks when burning on behalf of another address

**Access Control**: External, only callable by owner (`onlyOwner` modifier)

**Parameters**:
- `from`: Address to burn tokens from
- `spender`: Address initiating the burn (for allowance checks if different from `from`)
- `amount`: Amount of tokens to burn

**Preconditions**:
- Caller must be the owner
- `from` cannot be the zero address (enforced by ERC20 `_burn`)
- `from` must have sufficient balance
- If `from != spender`, `spender` must have allowance for `from`'s tokens

**State Changes**:
1. Decreases `_totalSupply` by `amount`
2. Decreases `_balances[from]` by `amount`
3. If `from != spender`, decreases `_allowances[from][spender]` by `amount`

**Postconditions**:
- Total supply decreased by `amount`
- Source balance decreased by `amount`
- Allowance adjusted if burning on behalf of another

**Events**:
- `Burn(from, amount)` - Custom event for burning transparency
- `Transfer(from, address(0), amount)` - Standard ERC20 transfer event

**Reverts**:
- `OwnableUnauthorizedAccount(address account)` - When caller is not owner
- `ERC20InsufficientBalance(address from, uint256 balance, uint256 needed)` - When insufficient balance
- `ERC20InvalidSender(address sender)` - When `from` is zero address
- `ERC20InsufficientAllowance(address spender, uint256 allowance, uint256 needed)` - When insufficient allowance

**CEI Pattern**: ✅ [Checks → Effects → Interactions]
**Security Notes**:
- Owner-only access prevents unauthorized deflation
- Allowance checks ensure proper authorization when burning on behalf of another address

---

### supportsInterface(bytes4 interfaceId) → bool

**Description**: Checks if the contract supports a specific interface for interface detection

**Access Control**: External pure function

**Parameters**:
- `interfaceId`: The interface identifier to check

**Implementation Logic**:
- Returns `true` for IERC165 interface ID (`0x01ffc9a7`)
- Returns `true` for IERC20 interface ID (`0x36372b07`)
- Returns `false` for all other interface IDs

**Return Value**:
- `bool`: True if the interface is supported, false otherwise

**Security Notes**:
- Pure function with no state modifications
- Enables proper interface detection for cross-chain bridges and integrations

---

### renounceOwnership()

**Description**: Intentionally disabled function that always reverts

**Access Control**: Public pure function (overrides Ownable2Step)

**Behavior**: Always reverts with `RenounceOwnershipDisabled()`

**Purpose**:
- Ensures the contract always has an owner for mint/burn access control
- Prevents accidental or malicious loss of administrative control
- Maintains protocol security by requiring an active coordinator

**Implementation**:
```solidity
function renounceOwnership() public pure override {
    revert RenounceOwnershipDisabled();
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

**permit(address owner, address spender, uint256 value, uint256 deadline, uint8 v, bytes32 r, bytes32 s)**:
- Gasless approval using EIP-2612 signatures
- Allows approval without requiring a transaction from token holder

**nonces(address owner) → uint256**:
- Returns the current nonce for permit signatures
- Prevents replay attacks

**DOMAIN_SEPARATOR() → bytes32**:
- Returns the domain separator for permit signatures
- Used in EIP-712 structured data hashing

## 7. Events

### Custom Events

```solidity
event Mint(address indexed to, uint256 amount);
```
**Description**: Emitted when tokens are minted
**Parameters**:
- `to`: Address receiving the minted tokens
- `amount`: Amount of tokens minted

```solidity
event Burn(address indexed from, uint256 amount);
```
**Description**: Emitted when tokens are burned
**Parameters**:
- `from`: Address whose tokens are burned
- `amount`: Amount of tokens burned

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
- Owner/Coordinator: ✅
- User: ❌
- External Contract: ❌

**burn()**:
- Owner/Coordinator: ✅
- User: ❌
- External Contract: ❌

**Ownership Management**:
- Owner: ✅ (two-step transfer only)
- renounceOwnership: ❌ (always reverts)

**ERC20 Operations**:
- All users: ✅

**supportsInterface()**:
- All users: ✅ (pure function)

### Known Risks & Mitigations

**Centralization Risk** (Medium):
- **Risk**: Single coordinator controls minting/burning
- **Mitigation**: Two-step ownership transfer reduces risk of accidental transfers; disabled renunciation ensures control is never lost

**Cross-Chain Coordination Risk** (Medium):
- **Risk**: Desynchronization between L1 and L2 token supplies
- **Mitigation**: Coordinator must implement proper cross-chain communication and validation mechanisms

**Interface Detection Risk** (Low):
- **Risk**: Hardcoded interface IDs could become outdated
- **Mitigation**: Using standard interface IDs from OpenZeppelin; pure function prevents state corruption

### Invariants (Must Always Hold)

1. **Supply Conservation**: Total L2 supply should correspond to bridged/minted amounts from L1
2. **Owner Existence**: Contract must always have a non-zero owner address
3. **Interface Consistency**: `supportsInterface` must return consistent results for IERC165 and IERC20
4. **Balance Conservation**: Sum of all balances equals total supply

### Audit Checklist

- [x] No use of `delegatecall` to untrusted contracts
- [x] No use of `tx.origin` for authorization
- [x] All external calls happen after state changes (CEI pattern)
- [x] Critical functions have access control (onlyOwner)
- [x] Integer operations checked for overflow/underflow (Solidity 0.8.29)
- [ ] No unbounded loops over user-supplied data (N/A - no loops)
- [x] Events emitted for all state-changing operations
- [x] Access control on all admin functions
- [ ] Pause mechanism tested and working (N/A - no pause functionality)
- [ ] Storage gaps for upgradeability (N/A - not upgradeable)

## 9. Gas Optimization Notes

### Storage Packing
- Inherits optimized storage layout from OpenZeppelin contracts
- No additional storage variables beyond inherited contracts

### Function Optimizations
- `supportsInterface` uses pure function to avoid state reads
- Minimal computational overhead in mint/burn operations
- Leverages battle-tested OpenZeppelin implementations

## 10. Deployment & Verification

### Deployment Checklist
- [x] Correct compiler version (0.8.29)
- [x] Optimization enabled (200 runs recommended)
- [x] Constructor parameters validated (coordinator address, name, symbol)
- [x] Initial state verified (zero supply, correct metadata)
- [x] Ownership transferred to coordinator
- [x] Interface detection verified

### Initialization Sequence
1. Deploy with coordinator address, token name, and symbol
2. Verify coordinator has owner privileges
3. Test mint/burn functionality
4. Verify interface detection works correctly
5. Integrate with cross-chain coordinator system

## 11. External Integrations

### Expected Callers
- Cross-chain coordinator contracts for minting/burning operations
- Standard ERC20 integrations for transfers and approvals
- Bridge contracts for cross-chain token movements
- DeFi protocols requiring ERC20 compatibility

### Integration Requirements
- Coordinator must implement proper cross-chain validation
- Bridge contracts should verify interface support
- Integration should handle two-step ownership transfer pattern

### ABI Stability
Critical functions that must not change:
- `function mint(address to, uint256 amount) external`
- `function burn(address from, address spender, uint256 amount) external`
- `function supportsInterface(bytes4 interfaceId) external pure returns (bool)`
- Standard ERC20 functions

## 12. Cross-Chain Considerations

### L1-L2 Coordination
- Coordinator must maintain accurate accounting of cross-chain supplies
- Minting on L2 should correspond to locked tokens on L1
- Burning on L2 should enable withdrawal on L1

### Bridge Integration
- Contract supports standard ERC20 bridge patterns
- Interface detection enables proper bridge configuration
- Controlled minting prevents unauthorized token creation

### Security Model
- Trust is placed in the coordinator for proper cross-chain coordination
- Two-step ownership transfer reduces coordinator key compromise risk
- Disabled renunciation ensures protocol can always respond to issues

## 13. Monitoring & Maintenance

### Events to Monitor
- `Mint` events for supply increases
- `Burn` events for supply decreases
- `OwnershipTransferStarted` for ownership changes
- Unusual transfer patterns that might indicate bridge issues

### Key Metrics
- Total supply compared to expected cross-chain amounts
- Mint/burn frequency and amounts
- Ownership transfer attempts
- Bridge coordination success rates

### Emergency Contacts
- Coordinator contract owner
- Bridge operator
- Protocol governance (for major issues)