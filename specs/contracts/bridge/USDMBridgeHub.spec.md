# Contract Specification: USDMBridgeHub

## 1. Purpose & Context
USDMBridgeHub is the canonical bridge coordinator for USDM, the fully collateralised omnichain stablecoin described in `specs/whitepaper-0.4.md`. The hub lives on Ethereum mainnet, escrows canonical USDM, and orchestrates message dispatch to rollup-specific adapters (e.g., LayerZero). It never burns; it only locks and unlocks USDM, keeping total supply consistent with the mainnet vault system.

## 2. Contract Surface
- `usdm (IERC20)`: Immutable pointer to canonical USDM token.
- `defaultAdapter (IBridgeAdapter)`: Immutable adapter used when no per-chain override exists.
- `supportedChains (mapping(uint256 => bool))`: Whitelist gate for outbound routes.
- `preferredAdapter (mapping(uint256 => IBridgeAdapter))`: Optional override adapter per destination chain; zero value falls back to `defaultAdapter` for outbound and inbound routing. When set, only that adapter may call `receiveMessage` for the chain.

### Custom Errors
- `ZeroNotValidInput()`: Thrown when mandatory parameters (e.g., amount, recipient, adapter) are zero.
- `ChainNotSupported(uint256 chainId)`: Thrown when attempting to bridge or estimate fees for an unsupported chain.
- `InvalidAdapter()`: Thrown when configured adapter address is zero or does not conform to `IBridgeAdapter` expectations.
- `InsufficientFee()`: Thrown when `msg.value` is below the adapter-provided fee quote.

### Events
- `BridgeInitiated(destChainId, recipient, amount, adapter, messageId)`
- `BridgeReceived(srcChainId, recipient, amount, messageId)`
- `ChainSupportUpdated(chainId, supported)`
- `PreferredAdapterSet(chainId, adapter)`

## 3. Function Specifications
- `constructor(address _usdm, IBridgeAdapter _defaultAdapter)`
  - Sets immutable references. Both arguments must be non-zero contracts. Deployers wire governance-controlled adapters elsewhere.
- `bridge(uint256 chainId, address recipient, uint256 amount, bytes params) external payable returns (bytes32 messageId)`
  - Preconditions: `amount > 0`, recipient not zero, `supportedChains[chainId] == true`.
  - Quotes `adapter.estimateBridgeFee(chainId, amount, params)` and requires `msg.value >= quote`.
  - Locks `amount` of USDM in the hub via `safeTransferFrom` and forwards `msg.value` when calling `adapter.bridge{value: msg.value}` with the provided params.
  - Emits `BridgeInitiated`. Reverts with `ZeroNotValidInput`, `ChainNotSupported`, `InvalidAdapter`, or `InsufficientFee`.
- `estimateBridgeFee(uint256 chainId, uint256 amount) external view returns (uint256 fee)`
  - Uses adapter returned by `getAdapter`. Reverts with `ChainNotSupported` or `InvalidAdapter` if route is unavailable. Fee route-specific parameters come from higher-level configs; `params` defaults handled off-chain until overrides exist.
- `isChainSupported(uint256 chainId) external view returns (bool)`
  - Pure whitelist check that front-ends can poll.
- `settleInboundBridge(uint256 srcChainId, address sender, address recipient, uint256 amount, uint256 nonce) external returns (bool success)`
  - Callable only when `supportedChains[srcChainId]` is true, and by either the `defaultAdapter` or a configured `preferredAdapter[srcChainId]` (both are accepted when an override exists).
  - Reverts with `ChainNotSupported` if the chain is disabled, with `ZeroNotValidInput` when `recipient` or `amount` is zero, and with `InvalidAdapter` when `msg.sender` is neither the default nor the preferred adapter for the chain.
  - Transfers `amount` of USDM from the hub to `recipient`, computes `messageId = keccak256(abi.encode(msg.sender, srcChainId, sender, recipient, amount, nonce))`, emits `BridgeReceived`, and returns `true`.
- `setSupportedChain(uint256 chainId, bool supported) external`
  - `onlyOwner` (timelock-owned) mutation toggling whitelist; reverts with `ZeroNotValidInput` when `chainId == 0`, updates the mapping, and emits `ChainSupportUpdated`.
  - Removing support should not affect in-flight messages but blocks new outbound requests.
- `setPreferredAdapter(uint256 chainId, address adapter) external`
  - `onlyOwner`. Reverts with `ZeroNotValidInput` for zero address, calls `IBridgeAdapter(adapter).bridgeHub()` to ensure the adapter is wired to this hub, and reverts with `InvalidAdapter` on mismatch or failure.
  - Stores the adapter override and emits `PreferredAdapterSet`.
- `getAdapter(uint256 chainId) public view returns (address)`
  - Returns `preferredAdapter[chainId]` if set, otherwise `address(defaultAdapter)`. Reverts with `ChainNotSupported` when no whitelist entry, or `InvalidAdapter` if resolved address is zero.

## 4. Behavioural Notes
- All adapter calls are non-reentrant because the hub inherits `ReentrancyGuard`.
- USDM balances held by the hub must always match the sum of outstanding cross-chain liabilities; adapters must emit/propagate `messageId` for reconciliation.
- Governance actions (chain support, adapter overrides) should be executed through the project’s timelock to retain on-chain auditability.
- Bridge fee accounting uses `msg.value`; any excess should be refunded to the caller at settlement time.

## 5. Integration Checklist
- Adapters MUST implement `bridge()` and `estimateBridgeFee()` to accept params forwarded by the hub.
- Downstream rollups must burn/mint USDM representations consistent with the canonical supply; `receiveMessage` should be wired into adapter callbacks that already validate proofs (LayerZero, etc.).
- Monitoring should track `BridgeInitiated` and `BridgeReceived` to ensure 1:1 lock/unlock behaviour and detect stuck messages.
