# Contract Specification: ShareBridgeCoordinator

## 1. Purpose & Context
ShareBridgeCoordinator escrows the canonical ERC-7575 share token on Ethereum mainnet and orchestrates message dispatch to rollup-specific adapters (e.g., LayerZero). It never burns; it only locks and unlocks the share token, keeping total supply consistent with the mainnet vault system described in `specs/whitepaper-0.4.md`.

## 2. Contract Surface
- `shareToken (IERC20)`: Immutable pointer to the canonical share token held in escrow.
- `defaultAdapter (IBridgeAdapter)`: Immutable adapter used when no per-chain override exists.
- `chainConfigs (mapping(uint256 chainId => ChainConfig))`: Consolidated per-chain storage that packs whitelist state and optional adapter overrides into a single slot.
- `struct ChainConfig { bool supported; IBridgeAdapter preferredAdapter; }`: `supported` toggles bridging to the chain, `preferredAdapter` overrides the default adapter when non-zero.
- `BRIDGE_CONFIG_ROLE (bytes32)`: AccessControl role gating configuration changes (`setSupportedChain`, `setPreferredAdapter`).
- `QUEUE_MANAGER_ROLE (bytes32)`: AccessControl role allowed to tune per-lane rate limiter parameters (`configureLane`).
- `QUEUE_BYPASS_ROLE (bytes32)`: Governance role authorised to bypass the limiter and manually release vetted queued entries.

### Custom Errors
- `ZeroNotValidInput()`: Thrown when mandatory parameters (e.g., amount, recipient, adapter) are zero.
- `ChainNotSupported(uint256 chainId)`: Thrown when attempting to bridge or estimate fees for an unsupported chain.
- `InvalidAdapter()`: Thrown when configured adapter address is zero or does not conform to `IBridgeAdapter` expectations.
- `InsufficientFee()`: Thrown when `msg.value` is below the adapter-provided fee quote.
- `QueueEntryNotPending(bytes32 laneId, uint64 index)`: Thrown when a queue slot targeted for force release is not pending.

### Events
- `BridgeInitiated(destChainId, recipient, amount, adapter, messageId)`
- `BridgeReceived(srcChainId, recipient, amount, messageId)` (emitted only when a settlement is released immediately)
- `ChainSupportUpdated(chainId, supported)`
- `PreferredAdapterSet(chainId, adapter)`
- `QueueEnqueued(laneId, messageId, recipient, amount, queueIndex)` (emitted when a settlement overflows lane headroom)
- `QueueReleased(laneId, messageId, recipient, amount, caller)` (emitted when a queued settlement is drained)

## 3. Function Specifications
- `constructor(address _shareToken, IBridgeAdapter _defaultAdapter, address _admin)`
  - Sets immutable references for the share token and the bridge adapter. Both arguments must be non-zero contracts.
  - Grants `_admin` both `DEFAULT_ADMIN_ROLE` and `BRIDGE_CONFIG_ROLE`, establishing the timelock (or other governance actor) as the sole permissioned party for configuration.
- `bridge(uint256 chainId, address recipient, uint256 amount, bytes params) external payable returns (bytes32 messageId)`
  - Preconditions: `amount > 0`, recipient not zero, `chainConfigs[chainId].supported == true`.
  - Quotes `adapter.estimateBridgeFee(chainId, amount, params)` and requires `msg.value >= quote`.
  - Locks `amount` of share tokens in the coordinator via `safeTransferFrom` and forwards `msg.value` when calling `adapter.bridge{value: msg.value}` with the provided params.
  - Emits `BridgeInitiated`. Reverts with `ZeroNotValidInput`, `ChainNotSupported`, `InvalidAdapter`, or `InsufficientFee`.
- `estimateBridgeFee(uint256 chainId, uint256 amount, bytes params) external view returns (uint256 fee)`
  - Forwards `params` to the adapter, enabling callers to quote with the same payload they will pass to `bridge`. Reverts with `ChainNotSupported` if route is unavailable.
- `supportedChains(uint256 chainId) public view returns (bool supported)`
  - Read accessor for UIs and monitoring; returns the `supported` flag from `chainConfigs` without exposing the struct.
- `preferredAdapter(uint256 chainId) public view returns (IBridgeAdapter adapter)`
  - Read accessor that surfaces the per-chain adapter override; returns `address(0)` when no override is stored.
- `isChainSupported(uint256 chainId) external view returns (bool)`
  - Pure whitelist check that front-ends can poll.
- `settleInboundBridge(uint256 srcChainId, address recipient, uint256 amount, bytes32 messageId) external`
  - Callable only when `chainConfigs[srcChainId].supported` is true, and by either the `defaultAdapter` or a configured `preferredAdapter(srcChainId)` (both are accepted when an override exists).
  - Reverts with `ChainNotSupported` if the chain is disabled, with `ZeroNotValidInput` when `recipient` or `amount` is zero, and with `InvalidAdapter` when `msg.sender` is neither the default nor the preferred adapter for the chain.
  - Transfers `amount` of share tokens from the coordinator to `recipient`. When the lane has sufficient capacity the transfer happens immediately and emits `BridgeReceived`; otherwise the message is enqueued, the queue tail advances, and `QueueEnqueued` is emitted.
- `claimQueued(uint256 srcChainId, address adapter, uint256 maxToProcess) external returns (uint256 processed)`
  - Permissionless queue drain that refills rate-limit headroom, walks the lane FIFO, and releases up to `maxToProcess` pending entries (or all if `maxToProcess == 0`).
  - Each successful dequeue reduces the available bucket, transfers funds to the queued recipient, and emits `QueueReleased` including the caller that initiated the drain.
  - Reverts with `LaneNotAvailable` when the lane is paused or unconfigured and with `ZeroNotValidInput` when `adapter` is zero.
- `lanePointers(bytes32 laneId) external view returns (uint64 head, uint64 tail)`
  - Auto-generated accessor exposing the active ring-buffer window for a `(srcChainId, adapter)` lane so monitoring can enumerate unresolved entries.
- `laneQueue(bytes32 laneId, uint256 index) external view returns (QueuedMessage)`
  - Public getter for per-index queue metadata, including `messageId`, `recipient`, `amount`, `enqueueTimestamp`, and current status; downstream services can iterate `[head, tail)` using the values from `lanePointers`.
- `forceClaimQueued(uint256 srcChainId, address adapter, uint64 index) external`
  - `onlyRole(QUEUE_BYPASS_ROLE)`. Bypasses the rate limiter for a vetted queue entry, transferring escrowed shares immediately while leaving the lane otherwise throttled.
  - Reverts with `ZeroNotValidInput` when `adapter` is zero and `QueueEntryNotPending` when the targeted slot is not pending or sits outside the active `[head, tail)` window (including the case where the lane has never queued messages).
  - Emits `QueueReleased` with the governance caller recorded as `caller` and marks the queue slot as `Released`; when releasing the head entry the FIFO head pointer advances past any contiguous non-pending slots.
- `setSupportedChain(uint256 chainId, bool supported) external`
  - `onlyRole(BRIDGE_CONFIG_ROLE)` mutation toggling whitelist; reverts with `ZeroNotValidInput` when `chainId == 0`, updates `chainConfigs[chainId].supported`, and emits `ChainSupportUpdated`.
  - When `supported` is set to `false`, the coordinator rejects both new outbound bridges and inbound settlements from that chain; governance must rely on lane modes for throttling without freezing existing queues.
- `setPreferredAdapter(uint256 chainId, address adapter) external`
  - `onlyRole(BRIDGE_CONFIG_ROLE)`. Passing `address(0)` clears any override and reverts subsequent traffic to the immutable `defaultAdapter`.
  - Non-zero adapters must report this coordinator via `bridgeCoordinator()`; otherwise the call reverts with `InvalidAdapter`.
  - Emits `PreferredAdapterSet` with the newly configured adapter address (which may be zero).
- `getAdapter(uint256 chainId) public view returns (address)`
  - Returns `preferredAdapter(chainId)` when non-zero; otherwise falls back to `address(defaultAdapter)`. Reverts with `ChainNotSupported` when `chainConfigs[chainId].supported` is false.

## 4. Behavioural Notes
- All adapter calls are non-reentrant because the hub inherits `ReentrancyGuard`.
- Share token balances held by the coordinator must always match the sum of outstanding cross-chain liabilities; adapters must emit/propagate `messageId` for reconciliation. Observability should watch `BridgeReceived`, `QueueEnqueued`, and `QueueReleased` to track lock/unlock flows.
- Governance actions (chain support, adapter overrides) should be executed through the project’s timelock to retain on-chain auditability.
- Bridge fee accounting uses `msg.value`; the coordinator forwards the full amount to the adapter and does not rebate excess ETH. Callers are expected to supply the adapter’s quoted fee exactly.

## 5. Integration Checklist
- Adapters MUST implement `bridge()` and `estimateBridgeFee()` to accept params forwarded by the hub.
- Downstream rollups must burn/mint share representations consistent with the canonical supply; `receiveMessage` should be wired into adapter callbacks that already validate proofs (LayerZero, etc.).
- Monitoring should track `BridgeInitiated`, `BridgeReceived`, `QueueEnqueued`, and `QueueReleased` to ensure 1:1 lock/unlock behaviour and detect stuck or throttled messages.
