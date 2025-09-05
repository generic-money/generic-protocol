# Interface Specification: IUSDM

## 1. Overview

### Purpose
The IUSDM interface defines the external API for the USDM stablecoin token, which is an ERC20-compliant share token with controlled minting and burning capabilities. This interface extends the standard ERC20 functionality and implements the ERC7575Share standard for multi-asset vault systems, along with administrative functions for token supply management with proper access control.

### Key Features
- ERC20 compliance for standard token operations
- ERC7575Share compliance for multi-asset vault integration
- Controlled minting functionality with access control
- Controlled burning functionality with access control
- Share token representing proportional claims on multiple underlying assets

## 2. Architecture

### Inheritance Tree
- `IERC20` - Standard token operations (transfer, approve, allowance)
- `IERC7575Share` - Share token functionality for multi-asset vault systems
- `IOwnable2Step` - Two-step ownership transfer for secure administrative control

## 3. Interface Definition

```solidity
interface IUSDM is IOwnable2Step, IERC20, IERC7575Share {
    // Events
    event Mint(address indexed to, uint256 amount);
    event Burn(address indexed from, uint256 amount);

    // Minting Functions
    function mint(address to, uint256 amount) external;

    // Burning Functions
    function burn(address from, uint256 amount) external;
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

---

### Burn(address indexed from, uint256 amount)

**Description**: Emitted when tokens are burned from an address.

**Parameters**:
- `from`: Address whose tokens are burned
- `amount`: Number of tokens burned

**When Emitted**:
- After successful execution of the `burn` function


## 5. Functions Specification

### mint(address to, uint256 amount)

**Description**: Mints new tokens to the specified address, increasing total supply

**Access Control**: Only owner

**Parameters**:
- `to`: Address to receive the newly minted tokens
- `amount`: Amount of tokens to mint

**Preconditions**:
- Caller must be the owner
- `to` address must not be zero
- `amount` must be greater than 0

**Events**:
- `Mint(to, amount)`
- `Transfer(address(0), to, amount)`

---

### burn(address from, uint256 amount)

**Description**: Burns tokens from the specific address, decreasing total supply

**Access Control**: Only owner

**Parameters**:
- `from`: Address to burn tokens from
- `amount`: Amount of tokens to burn

**Preconditions**:
- Caller must be the owner
- `from` address must not be zero
- `amount` must be greater than 0
- `from` must have sufficient balance

**Events**:
- `Burn(from, amount)`
- `Transfer(from, address(0), amount)`

## 6. Security Considerations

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
