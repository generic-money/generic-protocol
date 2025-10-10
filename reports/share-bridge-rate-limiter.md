# ShareBridgeCoordinator Rate Limiter Design Notes

**Date:** 2025-10-08  
**Participants:** protocol research async (Codex assistant + Juarez)

## Context
- Coordinator currently honours any inbound adapter call that passes basic chain checks, letting a compromised bridge mint unlimited canonical shares on L1.
- Goal: contain blast radius when adding more rollups/bridges without freezing healthy lanes.
- Constraints gathered from discussion:
  - Legitimate outflows can spike before, during, and after an incident.
  - When caps are reached, users should be able to self-serve release of pending transfers; a keeper is optional.
  - On attack detection we can halt new redemptions from the offending chain.
  - Must avoid “no-man’s-land” funds when an adapter is removed—need a way to manually release or cancel specific queued messages.

## Threat Model & Guard-Rails
- **Attack surface:** L2 adapter compromise, message relay hijack, or governance error causing bogus unlock requests.
- **Blast radius target:** limit unlocked supply per lane to a predefined burst (capacity) and drip rate, ensuring ops has intervention time.
- **Isolation principle:** cap by `(srcChainId, adapter)` lane so lower-trust bridges cannot drain limits of higher-trust routes; optionally add a global aggregate limiter as final circuit breaker.

## Lane Bucket Model
- Lane struct holds `capacity`, `refillRate` (tokens/sec), `available`, `lastRefill`, `mode`, and `autoUnlock` flag.
- `_consume(lane, amount)` first refills:  
  `available = min(capacity, available + (block.timestamp - lastRefill) * refillRate)`.
- Modes:
  - `Active`: immediate release if `available ≥ amount`, else enqueue.
  - `QueueOnly`: used once an incident is confirmed; all messages enqueue even if headroom exists.
  - `Paused`: rejects new settlements entirely.
- Optional protocol-wide limiter sharing the same token-bucket maths for defence-in-depth.

## Queue Semantics
- FIFO per lane implemented as bounded ring buffer storing `(messageId, recipient, amount, adapter, srcChainId, enqueueTimestamp, deadline, status)`.
- `settleInboundBridge`:
  1. Recomputes lane availability.
  2. If enough headroom, unlocks immediately.
  3. Otherwise pushes entry to queue and emits `QueueEnqueued` with the pending recipient and FIFO index.
- `claimQueued(laneId, maxToProcess)` is permissionless; caller refills lane, then processes head entries while `available` allows, emitting `QueueReleased`.
- `forceClaim(laneId, messageId)` gated by governance bypasses the limiter for vetted entries (logged for reconciliation).
- `cancelQueued(laneId, messageId, recipient)` returns funds to a reimbursement vault or flags them dispensed elsewhere; callable by governance when an adapter is sunset.
- Deadlines prevent stale buildup; entries exceeding `deadline` require manual action before funds move again.

## Governance & Roles
- Retain `Ownable2Step` for ultimate control.
- Introduce:
  - `rateLimitSetter`: can adjust `capacity`, `refillRate`, and toggle `autoUnlock` within bounded deltas and cooldowns.
  - `queueManager`: can pause/queue lanes, prune or dispute entries, and execute `forceClaim`/`cancelQueued`.
- Events for observability:
  - `LaneParamsUpdated(laneId, capacity, refillRate, mode)`
  - `RateLimitConsumed(laneId, amount, availableAfter)`
  - `QueueEnqueued(laneId, messageId, recipient, amount, queueIndex)`
  - `QueueReleased(laneId, messageId, recipient, amount, caller)`
  - `QueueBypassed(laneId, messageId, amount, reason)`
  - `QueueCancelled(laneId, messageId, reason)`
- Read-only getter `getLaneState(laneId)` should expose `available`, `capacity`, `mode`, `queueLength`, and projected refill ETA for dashboards.

## Handling Adapter Sunset / Disputes
- On compromise, governance switches lane to `QueueOnly` or `Paused`.
- Legitimate users already in flight:
  - Keep entries in queue; `forceClaim` once messages verified safe.
  - If infeasible, `cancelQueued` and refund via off-chain process.
  - Record `disputeHash` (off-chain evidence) for each manual decision to aid audits.
- Ensure coordinator retains custody of escrowed shares until explicit release/cancel action occurs—no ambiguous state where assets disappear.

## Operational Runbook (Draft)
- **Monitoring:** track `RateLimitConsumed` and queue metrics; alert when `available/capacity < X%`.
- **Incident response:**
  1. Set lane to `QueueOnly`.
  2. Increase monitoring cadence; verify queued messages as they arrive.
  3. For clean messages, instruct users to call `claimQueued`; for disputed ones, decide on `forceClaim` vs `cancelQueued`.
  4. Once chain healthy, revert lane to `Active` and optionally adjust parameters.
- **Documentation/UI:** publish remaining capacity, queue depth, and ETA to reassure users during throttles.

## Next Steps
1. Formalize structs and interfaces (`LaneLimiter`, `QueuedMessage`) in `ShareBridgeCoordinator`.
2. Prototype bucket maths and queue functions with thorough unit tests (burst traffic, draining, pausing, force/cancel flows).
3. Define default parameters per lane (capacity, refill rate, deadlines) in collaboration with ops.
4. Extend monitoring/telemetry requirements and draft public comms explaining throttling behavior.
5. Prepare migration plan for existing adapters, including how to seed initial `available` and handle outstanding in-flight messages.
