# Contract Specification: BridgeCoordinator

## 1. Purpose & Context
BridgeCoordinator escrows the canonical ERC-7575 share token on Ethereum mainnet and orchestrates message dispatch to rollup-specific adapters (e.g., LayerZero). It never burns; it only locks and unlocks the share token, keeping total supply consistent with the mainnet vault system described in `specs/whitepaper-v1.0.md`.

## 2. Contract Surface
- `shareToken (address)`: The address of the share token that this coordinator manages.
- `localBridgeAdapters (mapping(uint16 bridgeType => IBridgeAdapter))`: Mapping from bridge type to local bridge adapter implementation.
- `remoteBridgeAdapters (mapping(uint16 bridgeType => mapping(uint256 chainId => bytes32)))`: Mapping from bridge type and chain ID to remote bridge adapter address.
- `struct Message`: Cross-chain bridge message containing `omnichainSender`, `omnichainRecipient`, and `amount`.
- Inherits from `Ownable2StepUpgradeable` and `ReentrancyGuardTransientUpgradeable` for access control and reentrancy protection.

### Custom Errors
- `ZeroShareToken()`: Thrown when share token address is zero during initialization.
- `ZeroOwner()`: Thrown when owner address is zero during initialization.
- `NoLocalBridgeAdapter()`: Thrown when no local bridge adapter is configured for the specified bridge type.
- `NoRemoteBridgeAdapter()`: Thrown when no remote bridge adapter is configured for the bridge type and chain ID.
- `InvalidRecipient()`: Thrown when the decoded recipient address is zero.
- `InvalidRemoteRecipient()`: Thrown when the remote recipient parameter is zero.
- `InvalidAmount()`: Thrown when the bridge amount is zero.
- `InsufficientFee()`: Thrown when the provided fee is insufficient for the bridge operation.
- `OnlyLocalAdapter()`: Thrown when caller is not the expected local bridge adapter.
- `OnlyRemoteAdapter()`: Thrown when remote sender is not the expected remote bridge adapter.
- `CoordinatorMismatch()`: Thrown when bridge adapter's coordinator doesn't match this contract.
- `BridgeTypeMismatch()`: Thrown when bridge adapter's type doesn't match the expected type.

### Events
- `BridgedOut(uint16 bridgeType, uint256 destChainId, address sender, bytes32 remoteRecipient, uint256 amount, bytes32 messageId)`: Emitted when shares are bridged out to another chain.
- `BridgedIn(uint16 bridgeType, uint256 srcChainId, bytes32 remoteSender, address recipient, uint256 amount, bytes32 messageId)`: Emitted when shares are bridged in from another chain.

## 3. Function Specifications
- `constructor()`
  - Disables initializers for the implementation contract to prevent direct initialization.
- `initialize(address _shareToken, address _owner) external initializer`
  - Initializes the coordinator with share token and owner addresses. Both must be non-zero.
  - Sets the share token address and transfers ownership to the specified owner.
- `bridge(uint16 bridgeType, uint256 chainId, bytes32 remoteRecipient, uint256 amount, bytes calldata bridgeParams) external payable returns (bytes32 messageId)`
  - Preconditions: Local and remote adapters must be configured for the bridge type and chain, `amount > 0`, `remoteRecipient != bytes32(0)`.
  - Estimates bridge fee and requires `msg.value >= estimatedFee`.
  - Restricts tokens via `_restrictTokens` (transfers to coordinator in base implementation, burns in L2).
  - Calls the bridge adapter to send the cross-chain message.
  - Emits `BridgedOut`. Reverts with various errors for invalid inputs or insufficient fees.
- `settleInboundBridge(uint16 bridgeType, uint256 chainId, bytes32 remoteSender, bytes calldata messageData, bytes32 messageId) external`
  - Callable only by the configured local bridge adapter for the specified bridge type.
  - Validates that the remote sender matches the expected remote bridge adapter.
  - Decodes the message data to extract recipient and amount information.
  - Releases tokens via `_releaseTokens` (transfers from coordinator in base implementation, mints in L2).
  - Emits `BridgedIn`. Reverts with various errors for unauthorized callers or invalid data.
- `setLocalBridgeAdapter(uint16 bridgeType, IBridgeAdapter adapter) external onlyOwner`
  - Sets or updates the local bridge adapter for a specific bridge type.
  - Validates that the adapter's coordinator and bridge type match if non-zero address is provided.
  - Can be set to zero address to remove an adapter.
- `setRemoteBridgeAdapter(uint16 bridgeType, uint256 chainId, bytes32 adapter) external onlyOwner`
  - Sets the remote bridge adapter address for a specific bridge type and chain combination.
  - Used to configure cross-chain routing information.
- `supportsBridgeTypeFor(uint16 bridgeType, uint256 chainId) external view returns (bool)`
  - Returns true if both local and remote adapters are configured for the bridge type and chain.
- `encodeOmnichainAddress(address addr) public pure returns (bytes32)`
  - Utility function to encode an EVM address to bytes32 for cross-chain compatibility.
- `decodeOmnichainAddress(bytes32 oAddr) public pure returns (address)`
  - Utility function to decode a bytes32 value back to an EVM address.
- `_restrictTokens(address owner, uint256 amount) internal virtual`
  - Virtual function for token restriction during outbound bridging.
  - Base implementation: transfers tokens from owner to coordinator.
  - L2 implementation: burns tokens from owner.
- `_releaseTokens(address receiver, uint256 amount) internal virtual`
  - Virtual function for token release during inbound bridging.
  - Base implementation: transfers tokens from coordinator to receiver.
  - L2 implementation: mints tokens to receiver.

## 4. Behavioural Notes
- All adapter calls are non-reentrant because the hub inherits `ReentrancyGuard`.
- Share token balances held by the coordinator must always match the sum of outstanding cross-chain liabilities; adapters must emit/propagate `messageId` for reconciliation.
- Governance actions (chain support, adapter overrides) should be executed through the project’s timelock to retain on-chain auditability.
- Bridge fee accounting uses `msg.value`; the coordinator forwards the full amount to the adapter and does not rebate excess ETH. Callers are expected to supply the adapter’s quoted fee exactly.

## 5. Integration Checklist
- Bridge adapters MUST implement the `IBridgeAdapter` interface with `bridge()`, `estimateBridgeFee()`, `bridgeType()`, and `bridgeCoordinator()` functions.
- Adapters MUST accept calls only from their designated coordinator and forward cross-chain messages only to/from other coordinators to maintain the trust boundary.
- Adapters must be configured on both local and remote chains with matching bridge types.
- For L2 deployments, use `BridgeCoordinatorL2` which overrides token handling to burn/mint instead of transfer.
- Share tokens must implement `IERC20Mintable` interface for L2 coordinator burn/mint operations.
- Monitoring should track `BridgedOut` and `BridgedIn` events to ensure proper cross-chain token accounting.
- Governance should manage adapter configurations through the owner role, preferably via timelock for security.
