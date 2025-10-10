// SPDX-License-Identifier: UNLICENSED
pragma solidity 0.8.29;

import { Test } from "forge-std/Test.sol";
import { IAccessControl } from "@openzeppelin/contracts/access/IAccessControl.sol";

import { ShareBridgeCoordinator } from "../../../src/bridge/ShareBridgeCoordinator.sol";
import { IBridgeAdapter } from "../../../src/interfaces/IBridgeAdapter.sol";

import { MockERC20 } from "../../helper/MockERC20.sol";

contract MockBridgeAdapter is IBridgeAdapter {
    address private _coordinator;
    uint256 public quotedFee;
    bool public shouldRevert;

    constructor(address coordinator_, uint256 fee) {
        _coordinator = coordinator_;
        quotedFee = fee;
    }

    function updateBridgeCoordinator(address coordinator_) external {
        _coordinator = coordinator_;
    }

    function setQuotedFee(uint256 fee) external {
        quotedFee = fee;
    }

    function setShouldRevert(bool flag) external {
        shouldRevert = flag;
    }

    function bridge(
        uint256 destChainId,
        address recipient,
        uint256 amount,
        bytes calldata adapterParams
    )
        external
        payable
        override
        returns (bytes32 messageId)
    {
        if (shouldRevert) revert("MockBridgeAdapter: revert");
        messageId = keccak256(abi.encode(destChainId, recipient, amount, adapterParams, block.number));
    }

    function estimateBridgeFee(
        uint256 destChainId,
        uint256 amount,
        bytes calldata adapterParams
    )
        external
        view
        override
        returns (uint256 nativeFee)
    {
        destChainId;
        amount;
        adapterParams;
        return quotedFee;
    }

    function adapterType() external pure override returns (string memory) {
        return "MOCK";
    }

    function bridgeCoordinator() external view override returns (address) {
        return _coordinator;
    }
}

interface IForceClaimCoordinator {
    function forceClaimQueued(uint256 srcChainId, address adapter, uint64 index) external;
}

abstract contract ShareBridgeCoordinatorTest is Test {
    ShareBridgeCoordinator hub;
    MockERC20 share;
    MockBridgeAdapter defaultAdapter;
    MockBridgeAdapter secondaryAdapter;
    address hubAdmin;

    address user = makeAddr("user");
    address recipient = makeAddr("recipient");
    uint256 constant ARBITRUM_CHAIN_ID = 42_161;

    function setUp() public virtual {
        share = new MockERC20(6);
        defaultAdapter = new MockBridgeAdapter(address(0), 0.01 ether);
        secondaryAdapter = new MockBridgeAdapter(address(0), 0.02 ether);

        hubAdmin = makeAddr("hubAdmin");
        hub = new ShareBridgeCoordinator(address(share), defaultAdapter, hubAdmin);

        defaultAdapter.updateBridgeCoordinator(address(hub));
        secondaryAdapter.updateBridgeCoordinator(address(hub));

        deal(address(share), user, 1000e6);
        vm.deal(user, 10 ether);
        vm.prank(user);
        share.approve(address(hub), type(uint256).max);
    }
}

contract ShareBridgeCoordinator_LaneConfiguration_Test is ShareBridgeCoordinatorTest {
    function _getLimiter(bytes32 laneId)
        internal
        view
        returns (uint128 capacity, uint128 refill, uint128 available, ShareBridgeCoordinator.LaneMode mode)
    {
        (capacity, refill, available, , mode) = hub.laneLimiters(laneId);
    }

    function _laneId(uint256 chainId, address adapter) internal pure returns (bytes32 lane) {
        assembly {
            mstore(0x00, chainId)
            mstore(0x20, shl(96, adapter))
            lane := keccak256(0x00, 0x40)
        }
    }

    function test_configureLane_shouldIsolatePerLane() public {
        uint128 capacityA = 500e6;
        uint128 refillA = 5e6;
        uint128 capacityB = 800e6;
        uint128 refillB = 8e6;

        vm.prank(hubAdmin);
        hub.configureLane(
            ARBITRUM_CHAIN_ID,
            address(defaultAdapter),
            capacityA,
            refillA,
            ShareBridgeCoordinator.LaneMode.Active
        );

        bytes32 laneA = _laneId(ARBITRUM_CHAIN_ID, address(defaultAdapter));
        bytes32 laneB = _laneId(ARBITRUM_CHAIN_ID, address(secondaryAdapter));

        (uint128 capacityRead, uint128 refillRead, uint128 availableRead, ShareBridgeCoordinator.LaneMode modeRead) =
            _getLimiter(laneA);
        assertEq(capacityRead, capacityA);
        assertEq(refillRead, refillA);
        assertEq(availableRead, capacityA);
        assertEq(uint8(modeRead), uint8(ShareBridgeCoordinator.LaneMode.Active));

        (capacityRead, refillRead, availableRead, modeRead) = _getLimiter(laneB);
        assertEq(capacityRead, 0);
        assertEq(refillRead, 0);
        assertEq(availableRead, 0);
        assertEq(uint8(modeRead), uint8(ShareBridgeCoordinator.LaneMode.Active));

        vm.prank(hubAdmin);
        hub.configureLane(
            ARBITRUM_CHAIN_ID,
            address(secondaryAdapter),
            capacityB,
            refillB,
            ShareBridgeCoordinator.LaneMode.QueueOnly
        );

        (capacityRead, refillRead, availableRead, modeRead) = _getLimiter(laneA);
        assertEq(capacityRead, capacityA);
        assertEq(refillRead, refillA);
        assertEq(availableRead, capacityA);
        assertEq(uint8(modeRead), uint8(ShareBridgeCoordinator.LaneMode.Active));

        (capacityRead, refillRead, availableRead, modeRead) = _getLimiter(laneB);
        assertEq(capacityRead, capacityB);
        assertEq(refillRead, refillB);
        assertEq(availableRead, capacityB);
        assertEq(uint8(modeRead), uint8(ShareBridgeCoordinator.LaneMode.QueueOnly));
    }

    function test_configureLane_shouldClampAvailabilityOnReconfigure() public {
        uint128 initialCapacity = 1_000e6;
        uint128 refill = 10e6;
        bytes32 lane = _laneId(ARBITRUM_CHAIN_ID, address(defaultAdapter));

        vm.prank(hubAdmin);
        hub.setSupportedChain(ARBITRUM_CHAIN_ID, true);
        vm.prank(hubAdmin);
        hub.configureLane(ARBITRUM_CHAIN_ID, address(defaultAdapter), initialCapacity, refill, ShareBridgeCoordinator.LaneMode.Active);

        deal(address(share), address(hub), 600e6);

        // consume part of the lane capacity
        vm.prank(address(defaultAdapter));
        hub.settleInboundBridge(ARBITRUM_CHAIN_ID, recipient, 400e6, bytes32("consume"));

        (, , uint128 availableBefore, ) = _getLimiter(lane);
        assertLt(availableBefore, initialCapacity);

        uint128 newCapacity = 300e6;
        vm.prank(hubAdmin);
        hub.configureLane(ARBITRUM_CHAIN_ID, address(defaultAdapter), newCapacity, refill, ShareBridgeCoordinator.LaneMode.Active);

        (uint128 capacityRead, uint128 refillRead, uint128 availableRead, ShareBridgeCoordinator.LaneMode modeRead) =
            _getLimiter(lane);
        assertEq(capacityRead, newCapacity);
        assertEq(refillRead, refill);
        assertEq(availableRead, newCapacity);
        assertEq(uint8(modeRead), uint8(ShareBridgeCoordinator.LaneMode.Active));
    }

    function test_configureLane_shouldRevertWhenCallerMissingRole() public {
        vm.expectRevert(
            abi.encodeWithSelector(
                IAccessControl.AccessControlUnauthorizedAccount.selector, user, hub.QUEUE_MANAGER_ROLE()
            )
        );
        vm.prank(user);
        hub.configureLane(
            ARBITRUM_CHAIN_ID,
            address(defaultAdapter),
            500e6,
            5e6,
            ShareBridgeCoordinator.LaneMode.Active
        );
    }

    function test_configureLane_shouldRevertOnZeroInputs() public {
        vm.expectRevert(ShareBridgeCoordinator.ZeroNotValidInput.selector);
        vm.prank(hubAdmin);
        hub.configureLane(0, address(defaultAdapter), 1, 1, ShareBridgeCoordinator.LaneMode.Active);

        vm.expectRevert(ShareBridgeCoordinator.ZeroNotValidInput.selector);
        vm.prank(hubAdmin);
        hub.configureLane(ARBITRUM_CHAIN_ID, address(0), 1, 1, ShareBridgeCoordinator.LaneMode.Active);
    }
}

contract ShareBridgeCoordinator_SettleInbound_LimiterActive_Test is ShareBridgeCoordinatorTest {
    uint256 constant FIRST_BRIDGE_AMOUNT = 300e6;
    uint256 constant SECOND_BRIDGE_AMOUNT = 80e6;
    uint128 constant LANE_CAPACITY = 300e6;
    uint128 constant LANE_REFILL_RATE = 20e6;
    bytes32 internal laneId;

    function setUp() public override {
        super.setUp();
        vm.prank(hubAdmin);
        hub.setSupportedChain(ARBITRUM_CHAIN_ID, true);
        vm.prank(hubAdmin);
        hub.configureLane(
            ARBITRUM_CHAIN_ID,
            address(defaultAdapter),
            LANE_CAPACITY,
            LANE_REFILL_RATE,
            ShareBridgeCoordinator.LaneMode.Active
        );
        laneId = _laneId(ARBITRUM_CHAIN_ID, address(defaultAdapter));
        deal(address(share), address(hub), FIRST_BRIDGE_AMOUNT + SECOND_BRIDGE_AMOUNT);
    }

    function _laneId(uint256 chainId, address adapter) internal pure returns (bytes32 lane) {
        assembly {
            mstore(0x00, chainId)
            mstore(0x20, shl(96, adapter))
            lane := keccak256(0x00, 0x40)
        }
    }

    function test_settleInbound_shouldReleaseWhenHeadroomSufficient() public {
        (uint128 capacityBefore, uint128 refillBefore, uint128 availableBefore, , ShareBridgeCoordinator.LaneMode modeBefore) =
            hub.laneLimiters(laneId);
        assertEq(capacityBefore, LANE_CAPACITY);
        assertEq(refillBefore, LANE_REFILL_RATE);
        assertEq(uint8(modeBefore), uint8(ShareBridgeCoordinator.LaneMode.Active));

        bytes32 messageIdOne =
            keccak256(abi.encode(address(defaultAdapter), ARBITRUM_CHAIN_ID, recipient, FIRST_BRIDGE_AMOUNT, uint256(123)));

        vm.expectEmit();
        emit ShareBridgeCoordinator.BridgeReceived(ARBITRUM_CHAIN_ID, recipient, FIRST_BRIDGE_AMOUNT, messageIdOne);

        vm.prank(address(defaultAdapter));
        hub.settleInboundBridge(ARBITRUM_CHAIN_ID, recipient, FIRST_BRIDGE_AMOUNT, messageIdOne);

        assertEq(share.balanceOf(recipient), FIRST_BRIDGE_AMOUNT);
        assertEq(share.balanceOf(address(hub)), SECOND_BRIDGE_AMOUNT);

        (uint128 capacityAfterFirst, uint128 refillAfterFirst, uint128 availableAfterFirst, uint64 lastRefillAfterFirst, ShareBridgeCoordinator.LaneMode modeAfterFirst) =
            hub.laneLimiters(laneId);
        assertEq(capacityAfterFirst, LANE_CAPACITY);
        assertEq(refillAfterFirst, LANE_REFILL_RATE);
        assertEq(availableAfterFirst, availableBefore - uint128(FIRST_BRIDGE_AMOUNT));
        assertEq(availableAfterFirst, 0);
        assertEq(uint8(modeAfterFirst), uint8(ShareBridgeCoordinator.LaneMode.Active));
        assertGt(lastRefillAfterFirst, 0);

        // Allow the lane to refill before settling another message.
        vm.warp(block.timestamp + (SECOND_BRIDGE_AMOUNT / LANE_REFILL_RATE));

        bytes32 messageIdTwo =
            keccak256(abi.encode(address(defaultAdapter), ARBITRUM_CHAIN_ID, recipient, SECOND_BRIDGE_AMOUNT, uint256(321)));

        vm.expectEmit();
        emit ShareBridgeCoordinator.BridgeReceived(ARBITRUM_CHAIN_ID, recipient, SECOND_BRIDGE_AMOUNT, messageIdTwo);

        vm.prank(address(defaultAdapter));
        hub.settleInboundBridge(ARBITRUM_CHAIN_ID, recipient, SECOND_BRIDGE_AMOUNT, messageIdTwo);

        assertEq(share.balanceOf(recipient), FIRST_BRIDGE_AMOUNT + SECOND_BRIDGE_AMOUNT);
        assertEq(share.balanceOf(address(hub)), 0);

        (, , uint128 availableAfterSecond, uint64 lastRefillAfterSecond, ) = hub.laneLimiters(laneId);
        assertEq(availableAfterSecond, 0);
        assertGt(lastRefillAfterSecond, lastRefillAfterFirst);
    }
}

contract ShareBridgeCoordinator_SettleInbound_Queue_Test is ShareBridgeCoordinatorTest {
    uint128 constant LANE_CAPACITY = 100e6;
    uint128 constant LANE_REFILL_RATE = 10e6;
    bytes32 internal laneId;

    function setUp() public override {
        super.setUp();
        vm.prank(hubAdmin);
        hub.setSupportedChain(ARBITRUM_CHAIN_ID, true);
        vm.prank(hubAdmin);
        hub.configureLane(
            ARBITRUM_CHAIN_ID,
            address(defaultAdapter),
            LANE_CAPACITY,
            LANE_REFILL_RATE,
            ShareBridgeCoordinator.LaneMode.Active
        );
        laneId = _laneId(ARBITRUM_CHAIN_ID, address(defaultAdapter));
    }

    function _laneId(uint256 chainId, address adapter) internal pure returns (bytes32 lane) {
        assembly {
            mstore(0x00, chainId)
            mstore(0x20, shl(96, adapter))
            lane := keccak256(0x00, 0x40)
        }
    }

    function _assertLanePointers(bytes32 id, uint64 expectedHead, uint64 expectedTail) internal view {
        (uint64 head, uint64 tail) = hub.lanePointers(id);
        assertEq(head, expectedHead);
        assertEq(tail, expectedTail);
    }

    function _assertQueuedMessage(
        bytes32 id,
        uint256 index,
        bytes32 expectedMessage,
        address expectedRecipient,
        address expectedAdapter,
        uint128 expectedAmount,
        ShareBridgeCoordinator.QueueStatus expectedStatus
    ) internal view {
        (bytes32 messageId, address recipient_, address adapter_, uint128 amount_, , ShareBridgeCoordinator.QueueStatus status_) = hub.laneQueue(id, index);
        assertEq(messageId, expectedMessage);
        assertEq(recipient_, expectedRecipient);
        assertEq(adapter_, expectedAdapter);
        assertEq(amount_, expectedAmount);
        assertEq(uint8(status_), uint8(expectedStatus));
    }

    function test_settleInbound_shouldQueueWhenCapacityInsufficient() public {
        uint128 firstRelease = 80e6;
        uint128 queuedAmount = 50e6;
        deal(address(share), address(hub), firstRelease + queuedAmount);

        bytes32 firstId = keccak256(abi.encode(address(defaultAdapter), ARBITRUM_CHAIN_ID, recipient, firstRelease, uint256(1)));
        vm.expectEmit();
        emit ShareBridgeCoordinator.BridgeReceived(ARBITRUM_CHAIN_ID, recipient, firstRelease, firstId);
        vm.prank(address(defaultAdapter));
        hub.settleInboundBridge(ARBITRUM_CHAIN_ID, recipient, firstRelease, firstId);

        (uint128 capacityAfterFirst, uint128 refillAfterFirst, uint128 availableAfterFirst, , ) = hub.laneLimiters(laneId);
        assertEq(capacityAfterFirst, LANE_CAPACITY);
        assertEq(refillAfterFirst, LANE_REFILL_RATE);
        assertEq(availableAfterFirst, LANE_CAPACITY - firstRelease);
        assertEq(share.balanceOf(recipient), uint256(firstRelease));
        assertEq(share.balanceOf(address(hub)), uint256(queuedAmount));

        bytes32 queuedId = keccak256(abi.encode(address(defaultAdapter), ARBITRUM_CHAIN_ID, recipient, queuedAmount, uint256(2)));
        vm.expectEmit(true, true, true, true, address(hub));
        emit ShareBridgeCoordinator.QueueEnqueued(laneId, queuedId, recipient, uint128(queuedAmount), 0);
        vm.prank(address(defaultAdapter));
        hub.settleInboundBridge(ARBITRUM_CHAIN_ID, recipient, queuedAmount, queuedId);

        _assertLanePointers(laneId, 0, 1);
        _assertQueuedMessage(
            laneId,
            0,
            queuedId,
            recipient,
            address(defaultAdapter),
            queuedAmount,
            ShareBridgeCoordinator.QueueStatus.Pending
        );

        (,, availableAfterFirst, , ) = hub.laneLimiters(laneId);
        assertEq(availableAfterFirst, LANE_CAPACITY - firstRelease);
        assertEq(share.balanceOf(recipient), uint256(firstRelease));
        assertEq(share.balanceOf(address(hub)), queuedAmount);

        uint256 processed;
        processed = hub.claimQueued(ARBITRUM_CHAIN_ID, address(defaultAdapter), 0);
        assertEq(processed, 0);
        assertEq(share.balanceOf(recipient), firstRelease);

        uint256 deficit = uint256(queuedAmount) - (uint256(LANE_CAPACITY) - uint256(firstRelease));
        uint256 secondsNeeded = (deficit + LANE_REFILL_RATE - 1) / LANE_REFILL_RATE;
        vm.warp(block.timestamp + secondsNeeded);

        vm.expectEmit(true, true, true, true, address(hub));
        emit ShareBridgeCoordinator.QueueReleased(laneId, queuedId, recipient, uint128(queuedAmount), address(this));
        processed = hub.claimQueued(ARBITRUM_CHAIN_ID, address(defaultAdapter), 0);
        assertEq(processed, 1);
        assertEq(share.balanceOf(recipient), uint256(firstRelease) + uint256(queuedAmount));
        assertEq(share.balanceOf(address(hub)), 0);

        (,, uint128 availableAfterDrain, , ) = hub.laneLimiters(laneId);
        assertEq(availableAfterDrain, 0);
        _assertLanePointers(laneId, 1, 1);
    }

    function test_settleInbound_shouldQueueInQueueOnlyMode() public {
        vm.prank(hubAdmin);
        hub.configureLane(
            ARBITRUM_CHAIN_ID,
            address(defaultAdapter),
            LANE_CAPACITY,
            LANE_REFILL_RATE,
            ShareBridgeCoordinator.LaneMode.QueueOnly
        );

        uint256 queuedAmount = 40e6;
        deal(address(share), address(hub), queuedAmount);

        bytes32 queuedId = keccak256(abi.encode(address(defaultAdapter), ARBITRUM_CHAIN_ID, recipient, queuedAmount, uint256(11)));
        vm.expectEmit(true, true, true, true, address(hub));
        emit ShareBridgeCoordinator.QueueEnqueued(laneId, queuedId, recipient, uint128(queuedAmount), 0);
        vm.prank(address(defaultAdapter));
        hub.settleInboundBridge(ARBITRUM_CHAIN_ID, recipient, queuedAmount, queuedId);

        assertEq(share.balanceOf(recipient), 0);
        assertEq(share.balanceOf(address(hub)), queuedAmount);

        vm.expectEmit(true, true, true, true, address(hub));
        emit ShareBridgeCoordinator.QueueReleased(laneId, queuedId, recipient, uint128(queuedAmount), address(this));
        uint256 processed = hub.claimQueued(ARBITRUM_CHAIN_ID, address(defaultAdapter), 0);
        assertEq(processed, 1);
        assertEq(share.balanceOf(recipient), queuedAmount);
        assertEq(share.balanceOf(address(hub)), 0);
    }

    function test_claimQueued_shouldDrainQueueEvenWhenMaxSpecified() public {
        uint256 firstRelease = 60e6;
        uint256 firstQueued = 30e6;
        uint256 secondQueued = 35e6;
        deal(address(share), address(hub), firstRelease + firstQueued + secondQueued);

        bytes32 firstId = keccak256(abi.encode(address(defaultAdapter), ARBITRUM_CHAIN_ID, recipient, firstRelease, uint256(21)));
        vm.expectEmit();
        emit ShareBridgeCoordinator.BridgeReceived(ARBITRUM_CHAIN_ID, recipient, firstRelease, firstId);
        vm.prank(address(defaultAdapter));
        hub.settleInboundBridge(ARBITRUM_CHAIN_ID, recipient, firstRelease, firstId);

        bytes32 queuedIdOne =
            keccak256(abi.encode(address(defaultAdapter), ARBITRUM_CHAIN_ID, recipient, firstQueued, uint256(22)));
        vm.expectEmit(true, true, true, true, address(hub));
        emit ShareBridgeCoordinator.BridgeReceived(ARBITRUM_CHAIN_ID, recipient, firstQueued, queuedIdOne);
        vm.prank(address(defaultAdapter));
        hub.settleInboundBridge(ARBITRUM_CHAIN_ID, recipient, firstQueued, queuedIdOne);

        bytes32 queuedIdTwo =
            keccak256(abi.encode(address(defaultAdapter), ARBITRUM_CHAIN_ID, recipient, secondQueued, uint256(23)));
        vm.expectEmit(true, true, true, true, address(hub));
        emit ShareBridgeCoordinator.QueueEnqueued(laneId, queuedIdTwo, recipient, uint128(secondQueued), 0);
        vm.prank(address(defaultAdapter));
        hub.settleInboundBridge(ARBITRUM_CHAIN_ID, recipient, secondQueued, queuedIdTwo);

        // Refill fully.
        vm.warp(block.timestamp + 10);

        vm.expectEmit(true, true, true, true, address(hub));
        emit ShareBridgeCoordinator.QueueReleased(laneId, queuedIdTwo, recipient, uint128(secondQueued), address(this));
        uint256 processed = hub.claimQueued(ARBITRUM_CHAIN_ID, address(defaultAdapter), 1);
        assertEq(processed, 1);
        assertEq(share.balanceOf(recipient), firstRelease + firstQueued + secondQueued);
        assertEq(share.balanceOf(address(hub)), 0);
    }

    function test_settleInbound_shouldRevertWhenLanePaused() public {
        vm.prank(hubAdmin);
        hub.configureLane(
            ARBITRUM_CHAIN_ID,
            address(defaultAdapter),
            LANE_CAPACITY,
            LANE_REFILL_RATE,
            ShareBridgeCoordinator.LaneMode.Paused
        );

        deal(address(share), address(hub), 1);
        vm.prank(address(defaultAdapter));
        vm.expectRevert(abi.encodeWithSelector(ShareBridgeCoordinator.LaneNotAvailable.selector, laneId));
        hub.settleInboundBridge(ARBITRUM_CHAIN_ID, recipient, 1, bytes32("paused"));
    }

    function test_claimQueued_shouldRevertWhenLanePaused() public {
        vm.prank(hubAdmin);
        hub.configureLane(
            ARBITRUM_CHAIN_ID,
            address(defaultAdapter),
            LANE_CAPACITY,
            LANE_REFILL_RATE,
            ShareBridgeCoordinator.LaneMode.Paused
        );

        vm.expectRevert(abi.encodeWithSelector(ShareBridgeCoordinator.LaneNotAvailable.selector, laneId));
        hub.claimQueued(ARBITRUM_CHAIN_ID, address(defaultAdapter), 0);
    }

    function test_claimQueued_shouldAllowPermissionlessCaller() public {
        uint256 firstRelease = 80e6;
        uint256 queuedAmount = 40e6;
        deal(address(share), address(hub), firstRelease + queuedAmount);

        bytes32 firstId = keccak256(abi.encode(address(defaultAdapter), ARBITRUM_CHAIN_ID, recipient, firstRelease, uint256(31)));
        vm.expectEmit();
        emit ShareBridgeCoordinator.BridgeReceived(ARBITRUM_CHAIN_ID, recipient, firstRelease, firstId);
        vm.prank(address(defaultAdapter));
        hub.settleInboundBridge(ARBITRUM_CHAIN_ID, recipient, firstRelease, firstId);

        bytes32 queuedId = keccak256(abi.encode(address(defaultAdapter), ARBITRUM_CHAIN_ID, recipient, queuedAmount, uint256(32)));
        vm.expectEmit(true, true, true, true, address(hub));
        emit ShareBridgeCoordinator.QueueEnqueued(laneId, queuedId, recipient, uint128(queuedAmount), 0);
        vm.prank(address(defaultAdapter));
        hub.settleInboundBridge(ARBITRUM_CHAIN_ID, recipient, queuedAmount, queuedId);

        vm.warp(block.timestamp + 10);

        vm.expectEmit(true, true, true, true, address(hub));
        emit ShareBridgeCoordinator.QueueReleased(laneId, queuedId, recipient, uint128(queuedAmount), user);
        vm.prank(user);
        uint256 processed = hub.claimQueued(ARBITRUM_CHAIN_ID, address(defaultAdapter), 0);
        assertEq(processed, 1);
        assertEq(share.balanceOf(recipient), firstRelease + queuedAmount);
        assertEq(share.balanceOf(address(hub)), 0);
    }

    function test_claimQueued_shouldProcessPartiallyAsCapacityRefills() public {
        uint256 firstRelease = LANE_CAPACITY;
        uint256 queuedOne = 40e6;
        uint256 queuedTwo = 35e6;
        uint256 queuedThree = 25e6;
        uint256 totalAmount = firstRelease + queuedOne + queuedTwo + queuedThree;

        deal(address(share), address(hub), totalAmount);

        bytes32 idRelease =
            keccak256(abi.encode(address(defaultAdapter), ARBITRUM_CHAIN_ID, recipient, firstRelease, uint256(41)));
        vm.expectEmit();
        emit ShareBridgeCoordinator.BridgeReceived(ARBITRUM_CHAIN_ID, recipient, firstRelease, idRelease);
        vm.prank(address(defaultAdapter));
        hub.settleInboundBridge(ARBITRUM_CHAIN_ID, recipient, firstRelease, idRelease);

        bytes32 idQueuedOne =
            keccak256(abi.encode(address(defaultAdapter), ARBITRUM_CHAIN_ID, recipient, queuedOne, uint256(42)));
        vm.expectEmit(true, true, true, true, address(hub));
        emit ShareBridgeCoordinator.QueueEnqueued(laneId, idQueuedOne, recipient, uint128(queuedOne), 0);
        vm.prank(address(defaultAdapter));
        hub.settleInboundBridge(ARBITRUM_CHAIN_ID, recipient, queuedOne, idQueuedOne);

        bytes32 idQueuedTwo =
            keccak256(abi.encode(address(defaultAdapter), ARBITRUM_CHAIN_ID, recipient, queuedTwo, uint256(43)));
        vm.expectEmit(true, true, true, true, address(hub));
        emit ShareBridgeCoordinator.QueueEnqueued(laneId, idQueuedTwo, recipient, uint128(queuedTwo), 1);
        vm.prank(address(defaultAdapter));
        hub.settleInboundBridge(ARBITRUM_CHAIN_ID, recipient, queuedTwo, idQueuedTwo);

        bytes32 idQueuedThree =
            keccak256(abi.encode(address(defaultAdapter), ARBITRUM_CHAIN_ID, recipient, queuedThree, uint256(44)));
        vm.expectEmit(true, true, true, true, address(hub));
        emit ShareBridgeCoordinator.QueueEnqueued(laneId, idQueuedThree, recipient, uint128(queuedThree), 2);
        vm.prank(address(defaultAdapter));
        hub.settleInboundBridge(ARBITRUM_CHAIN_ID, recipient, queuedThree, idQueuedThree);

        assertEq(share.balanceOf(recipient), firstRelease);

        uint256 secondsForFirst = (queuedOne + LANE_REFILL_RATE - 1) / LANE_REFILL_RATE;
        vm.warp(block.timestamp + secondsForFirst);

        vm.expectEmit(true, true, true, true, address(hub));
        emit ShareBridgeCoordinator.QueueReleased(laneId, idQueuedOne, recipient, uint128(queuedOne), address(this));
        uint256 processed = hub.claimQueued(ARBITRUM_CHAIN_ID, address(defaultAdapter), 0);
        assertEq(processed, 1);
        assertEq(share.balanceOf(recipient), firstRelease + queuedOne);
        assertEq(share.balanceOf(address(hub)), queuedTwo + queuedThree);

        uint256 secondsForSecond = (queuedTwo + LANE_REFILL_RATE - 1) / LANE_REFILL_RATE;
        vm.warp(block.timestamp + secondsForSecond);

        vm.expectEmit(true, true, true, true, address(hub));
        emit ShareBridgeCoordinator.QueueReleased(laneId, idQueuedTwo, recipient, uint128(queuedTwo), address(this));
        processed = hub.claimQueued(ARBITRUM_CHAIN_ID, address(defaultAdapter), 0);
        assertEq(processed, 1);
        assertEq(share.balanceOf(recipient), firstRelease + queuedOne + queuedTwo);
        assertEq(share.balanceOf(address(hub)), queuedThree);

        uint256 secondsForThird = (queuedThree + LANE_REFILL_RATE - 1) / LANE_REFILL_RATE;
        vm.warp(block.timestamp + secondsForThird);

        vm.expectEmit(true, true, true, true, address(hub));
        emit ShareBridgeCoordinator.QueueReleased(laneId, idQueuedThree, recipient, uint128(queuedThree), address(this));
        processed = hub.claimQueued(ARBITRUM_CHAIN_ID, address(defaultAdapter), 0);
        assertEq(processed, 1);
        assertEq(share.balanceOf(recipient), totalAmount);
        assertEq(share.balanceOf(address(hub)), 0);
    }
}

contract ShareBridgeCoordinator_ForceClaimQueued_Test is ShareBridgeCoordinatorTest {
    bytes32 internal constant QUEUE_BYPASS_ROLE = keccak256("QUEUE_BYPASS_ROLE");
    bytes4 internal constant QUEUE_ENTRY_NOT_PENDING_SELECTOR = bytes4(keccak256("QueueEntryNotPending(bytes32,uint64)"));

    uint128 constant LANE_CAPACITY = 100e6;
    uint128 constant LANE_REFILL_RATE = 10e6;
    bytes32 internal laneId;

    function setUp() public override {
        super.setUp();
        vm.prank(hubAdmin);
        hub.setSupportedChain(ARBITRUM_CHAIN_ID, true);
        vm.prank(hubAdmin);
        hub.configureLane(
            ARBITRUM_CHAIN_ID,
            address(defaultAdapter),
            LANE_CAPACITY,
            LANE_REFILL_RATE,
            ShareBridgeCoordinator.LaneMode.QueueOnly
        );
        laneId = _laneId(ARBITRUM_CHAIN_ID, address(defaultAdapter));
    }

    function _laneId(uint256 chainId, address adapter) internal pure returns (bytes32 lane) {
        assembly {
            mstore(0x00, chainId)
            mstore(0x20, shl(96, adapter))
            lane := keccak256(0x00, 0x40)
        }
    }

    function _forceClaim(uint64 index) internal {
        IForceClaimCoordinator(address(hub)).forceClaimQueued(ARBITRUM_CHAIN_ID, address(defaultAdapter), index);
    }

    function _assertQueueEntry(
        uint64 index,
        bytes32 expectedMessageId,
        address expectedRecipient,
        ShareBridgeCoordinator.QueueStatus expectedStatus,
        uint128 expectedAmount
    ) internal view {
        (bytes32 messageId, address recipient_, address adapter_, uint128 amount_, , ShareBridgeCoordinator.QueueStatus status_) =
            hub.laneQueue(laneId, index);

        assertEq(messageId, expectedMessageId, "messageId mismatch");
        assertEq(recipient_, expectedRecipient, "recipient mismatch");
        assertEq(adapter_, address(defaultAdapter), "adapter mismatch");
        assertEq(amount_, expectedAmount, "amount mismatch");
        assertEq(uint8(status_), uint8(expectedStatus), "status mismatch");
    }

    function test_forceClaimQueued_shouldReleaseHeadAndAdvance() public {
        uint128 queuedAmount = 40e6;
        deal(address(share), address(hub), queuedAmount);

        bytes32 queuedId = keccak256(abi.encode(address(defaultAdapter), ARBITRUM_CHAIN_ID, recipient, queuedAmount, uint256(1001)));

        vm.prank(address(defaultAdapter));
        hub.settleInboundBridge(ARBITRUM_CHAIN_ID, recipient, queuedAmount, queuedId);

        (uint64 headBefore, uint64 tailBefore) = hub.lanePointers(laneId);
        assertEq(headBefore, 0);
        assertEq(tailBefore, 1);

        vm.expectEmit(true, true, true, true, address(hub));
        emit ShareBridgeCoordinator.QueueReleased(laneId, queuedId, recipient, queuedAmount, hubAdmin);

        vm.prank(hubAdmin);
        _forceClaim(0);

        (uint64 headAfter, uint64 tailAfter) = hub.lanePointers(laneId);
        assertEq(headAfter, 1, "head not advanced");
        assertEq(tailAfter, 1, "tail mutated unexpectedly");

        _assertQueueEntry(0, queuedId, recipient, ShareBridgeCoordinator.QueueStatus.Released, queuedAmount);

        assertEq(share.balanceOf(recipient), queuedAmount, "recipient did not receive shares");
        assertEq(share.balanceOf(address(hub)), 0, "hub balance not drained");

        uint256 processed = hub.claimQueued(ARBITRUM_CHAIN_ID, address(defaultAdapter), 0);
        assertEq(processed, 0, "claimQueued should not process released entry");
    }

    function test_forceClaimQueued_shouldReleaseNonHeadWithoutAdvancingHead() public {
        uint128 firstAmount = 30e6;
        uint128 secondAmount = 45e6;
        deal(address(share), address(hub), firstAmount + secondAmount);

        bytes32 firstId = keccak256(abi.encode(address(defaultAdapter), ARBITRUM_CHAIN_ID, recipient, firstAmount, uint256(2001)));
        bytes32 secondId = keccak256(abi.encode(address(defaultAdapter), ARBITRUM_CHAIN_ID, recipient, secondAmount, uint256(2002)));

        vm.prank(address(defaultAdapter));
        hub.settleInboundBridge(ARBITRUM_CHAIN_ID, recipient, firstAmount, firstId);
        vm.prank(address(defaultAdapter));
        hub.settleInboundBridge(ARBITRUM_CHAIN_ID, recipient, secondAmount, secondId);

        (uint64 headBefore, uint64 tailBefore) = hub.lanePointers(laneId);
        assertEq(headBefore, 0);
        assertEq(tailBefore, 2);

        vm.expectEmit(true, true, true, true, address(hub));
        emit ShareBridgeCoordinator.QueueReleased(laneId, secondId, recipient, secondAmount, hubAdmin);

        vm.prank(hubAdmin);
        _forceClaim(1);

        (uint64 headMid, uint64 tailMid) = hub.lanePointers(laneId);
        assertEq(headMid, 0, "head should remain when releasing non-head entry");
        assertEq(tailMid, 2, "tail should remain unchanged");

        _assertQueueEntry(0, firstId, recipient, ShareBridgeCoordinator.QueueStatus.Pending, firstAmount);
        _assertQueueEntry(1, secondId, recipient, ShareBridgeCoordinator.QueueStatus.Released, secondAmount);

        assertEq(share.balanceOf(recipient), secondAmount, "recipient balance unexpected after force claim");
        assertEq(share.balanceOf(address(hub)), firstAmount, "hub balance unexpected after force claim");

        vm.prank(hubAdmin);
        hub.configureLane(
            ARBITRUM_CHAIN_ID,
            address(defaultAdapter),
            LANE_CAPACITY,
            LANE_REFILL_RATE,
            ShareBridgeCoordinator.LaneMode.Active
        );

        vm.expectEmit(true, true, true, true, address(hub));
        emit ShareBridgeCoordinator.QueueReleased(laneId, firstId, recipient, firstAmount, address(this));

        uint256 processed = hub.claimQueued(ARBITRUM_CHAIN_ID, address(defaultAdapter), 0);
        assertEq(processed, 1, "claimQueued should process remaining pending entry");
        assertEq(share.balanceOf(recipient), firstAmount + secondAmount, "recipient total mismatch after draining queue");
        assertEq(share.balanceOf(address(hub)), 0, "hub should be empty after draining queue");
    }

    function test_forceClaimQueued_shouldRevertWhenCallerMissingRole() public {
        uint128 queuedAmount = 25e6;
        deal(address(share), address(hub), queuedAmount);

        bytes32 queuedId = keccak256(abi.encode(address(defaultAdapter), ARBITRUM_CHAIN_ID, recipient, queuedAmount, uint256(3001)));

        vm.prank(address(defaultAdapter));
        hub.settleInboundBridge(ARBITRUM_CHAIN_ID, recipient, queuedAmount, queuedId);

        vm.expectRevert(abi.encodeWithSelector(IAccessControl.AccessControlUnauthorizedAccount.selector, user, QUEUE_BYPASS_ROLE));
        vm.prank(user);
        _forceClaim(0);
    }

    function test_forceClaimQueued_shouldRevertWhenEntryNotPending() public {
        uint128 queuedAmount = 55e6;
        deal(address(share), address(hub), queuedAmount);

        bytes32 queuedId = keccak256(abi.encode(address(defaultAdapter), ARBITRUM_CHAIN_ID, recipient, queuedAmount, uint256(4001)));

        vm.prank(address(defaultAdapter));
        hub.settleInboundBridge(ARBITRUM_CHAIN_ID, recipient, queuedAmount, queuedId);

        vm.prank(hubAdmin);
        _forceClaim(0);

        vm.expectRevert(abi.encodeWithSelector(QUEUE_ENTRY_NOT_PENDING_SELECTOR, laneId, uint64(0)));
        vm.prank(hubAdmin);
        _forceClaim(0);
    }
}

contract ShareBridgeCoordinator_SettleInbound_UnconfiguredLane_Test is ShareBridgeCoordinatorTest {
    bytes32 internal laneId;

    function setUp() public override {
        super.setUp();
        vm.prank(hubAdmin);
        hub.setSupportedChain(ARBITRUM_CHAIN_ID, true);
        laneId = _laneId(ARBITRUM_CHAIN_ID, address(defaultAdapter));
    }

    function _laneId(uint256 chainId, address adapter) internal pure returns (bytes32 lane) {
        assembly {
            mstore(0x00, chainId)
            mstore(0x20, shl(96, adapter))
            lane := keccak256(0x00, 0x40)
        }
    }

    function test_settleInbound_shouldRevertWhenLaneNotConfigured() public {
        deal(address(share), address(hub), 1);
        vm.prank(address(defaultAdapter));
        vm.expectRevert(abi.encodeWithSelector(ShareBridgeCoordinator.LaneNotAvailable.selector, laneId));
        hub.settleInboundBridge(ARBITRUM_CHAIN_ID, recipient, 1, bytes32("unconfigured"));
    }

    function test_claimQueued_shouldRevertWhenLaneNotConfigured() public {
        vm.expectRevert(abi.encodeWithSelector(ShareBridgeCoordinator.LaneNotAvailable.selector, laneId));
        hub.claimQueued(ARBITRUM_CHAIN_ID, address(defaultAdapter), 0);
    }
}

contract ShareBridgeCoordinator_Bridge_RevertUnsupportedChain_Test is ShareBridgeCoordinatorTest {
    function test_bridge_shouldRevert_whenChainNotSupported() public {
        vm.startPrank(user);
        vm.expectRevert(abi.encodeWithSelector(ShareBridgeCoordinator.ChainNotSupported.selector, ARBITRUM_CHAIN_ID));
        hub.bridge(ARBITRUM_CHAIN_ID, recipient, 100e6, new bytes(0));
        vm.stopPrank();
    }

    function test_bridge_shouldRevert_whenRecipientZero() public {
        vm.startPrank(user);
        vm.expectRevert(ShareBridgeCoordinator.ZeroNotValidInput.selector);
        hub.bridge(ARBITRUM_CHAIN_ID, address(0), 100e6, new bytes(0));
        vm.stopPrank();
    }

    function test_bridge_shouldRevert_whenAmountZero() public {
        vm.startPrank(user);
        vm.expectRevert(ShareBridgeCoordinator.ZeroNotValidInput.selector);
        hub.bridge(ARBITRUM_CHAIN_ID, recipient, 0, new bytes(0));
        vm.stopPrank();
    }
}

contract ShareBridgeCoordinator_Bridge_Success_Test is ShareBridgeCoordinatorTest {
    uint256 constant BRIDGE_AMOUNT = 500e6;

    function setUp() public override {
        super.setUp();
        vm.prank(hubAdmin);
        hub.setSupportedChain(ARBITRUM_CHAIN_ID, true);
    }

    function test_bridge_shouldCallDefaultAdapter() public {
        bytes memory params = hex"c0ffee";
        uint256 currentBlock = block.number;
        uint256 feeQuote = defaultAdapter.quotedFee();

        vm.expectCall(
            address(defaultAdapter),
            abi.encodeWithSelector(IBridgeAdapter.estimateBridgeFee.selector, ARBITRUM_CHAIN_ID, BRIDGE_AMOUNT, params)
        );

        bytes32 expectedId = keccak256(abi.encode(ARBITRUM_CHAIN_ID, recipient, BRIDGE_AMOUNT, params, currentBlock));
        vm.expectCall(
            address(defaultAdapter),
            feeQuote,
            abi.encodeWithSelector(IBridgeAdapter.bridge.selector, ARBITRUM_CHAIN_ID, recipient, BRIDGE_AMOUNT, params)
        );

        vm.expectEmit(true, true, true, true, address(hub));
        emit ShareBridgeCoordinator.BridgeInitiated(
            ARBITRUM_CHAIN_ID, recipient, BRIDGE_AMOUNT, address(defaultAdapter), expectedId
        );

        vm.prank(user);
        bytes32 messageId = hub.bridge{ value: feeQuote }(ARBITRUM_CHAIN_ID, recipient, BRIDGE_AMOUNT, params);

        assertEq(messageId, expectedId);
        assertEq(share.balanceOf(address(hub)), BRIDGE_AMOUNT);
        assertEq(share.balanceOf(user), 1000e6 - BRIDGE_AMOUNT);
    }

    function test_bridge_shouldRespectPreferredAdapter() public {
        vm.prank(hubAdmin);
        hub.setPreferredAdapter(ARBITRUM_CHAIN_ID, address(secondaryAdapter));

        bytes memory params = hex"1234";
        uint256 currentBlock = block.number;
        uint256 feeQuote = secondaryAdapter.quotedFee();

        vm.expectCall(
            address(secondaryAdapter),
            abi.encodeWithSelector(IBridgeAdapter.estimateBridgeFee.selector, ARBITRUM_CHAIN_ID, BRIDGE_AMOUNT, params)
        );

        bytes32 expectedId = keccak256(abi.encode(ARBITRUM_CHAIN_ID, recipient, BRIDGE_AMOUNT, params, currentBlock));
        vm.expectCall(
            address(secondaryAdapter),
            feeQuote,
            abi.encodeWithSelector(IBridgeAdapter.bridge.selector, ARBITRUM_CHAIN_ID, recipient, BRIDGE_AMOUNT, params)
        );

        vm.expectEmit(true, true, true, true, address(hub));
        emit ShareBridgeCoordinator.BridgeInitiated(
            ARBITRUM_CHAIN_ID, recipient, BRIDGE_AMOUNT, address(secondaryAdapter), expectedId
        );

        vm.prank(user);
        bytes32 messageId = hub.bridge{ value: feeQuote }(ARBITRUM_CHAIN_ID, recipient, BRIDGE_AMOUNT, params);

        assertEq(messageId, expectedId);
        assertEq(share.balanceOf(address(hub)), BRIDGE_AMOUNT);
        assertEq(share.balanceOf(user), 1000e6 - BRIDGE_AMOUNT);
    }
}

contract ShareBridgeCoordinator_EstimateFee_RevertUnsupportedChain_Test is ShareBridgeCoordinatorTest {
    function test_estimateBridgeFee_shouldRevert_whenChainNotSupported() public {
        bytes memory params;

        vm.expectRevert(abi.encodeWithSelector(ShareBridgeCoordinator.ChainNotSupported.selector, ARBITRUM_CHAIN_ID));
        hub.estimateBridgeFee(ARBITRUM_CHAIN_ID, 100e6, params);
    }
}

contract ShareBridgeCoordinator_Bridge_RevertInsufficientFee_Test is ShareBridgeCoordinatorTest {
    uint256 constant BRIDGE_AMOUNT = 500e6;

    function setUp() public override {
        super.setUp();
        vm.prank(hubAdmin);
        hub.setSupportedChain(ARBITRUM_CHAIN_ID, true);
    }

    function test_bridge_shouldRevert_whenFeeTooLow() public {
        bytes memory params;

        vm.startPrank(user);
        vm.expectRevert(ShareBridgeCoordinator.InsufficientFee.selector);
        hub.bridge{ value: 0 }(ARBITRUM_CHAIN_ID, recipient, BRIDGE_AMOUNT, params);
        vm.stopPrank();
    }
}

contract ShareBridgeCoordinator_EstimateFee_Success_Test is ShareBridgeCoordinatorTest {
    function setUp() public override {
        super.setUp();
        vm.prank(hubAdmin);
        hub.setSupportedChain(ARBITRUM_CHAIN_ID, true);
    }

    function test_estimateBridgeFee_shouldReturnAdapterQuote() public {
        uint256 quote = 0.05 ether;
        defaultAdapter.setQuotedFee(quote);

        bytes memory params = hex"beef";

        vm.expectCall(
            address(defaultAdapter),
            abi.encodeWithSelector(IBridgeAdapter.estimateBridgeFee.selector, ARBITRUM_CHAIN_ID, 750e6, params)
        );

        uint256 fee = hub.estimateBridgeFee(ARBITRUM_CHAIN_ID, 750e6, params);
        assertEq(fee, quote);
    }
}

contract ShareBridgeCoordinator_GetAdapter_RevertUnsupportedChain_Test is ShareBridgeCoordinatorTest {
    function test_getAdapter_shouldRevert_whenChainNotSupported() public {
        vm.expectRevert(abi.encodeWithSelector(ShareBridgeCoordinator.ChainNotSupported.selector, ARBITRUM_CHAIN_ID));
        hub.getAdapter(ARBITRUM_CHAIN_ID);
    }
}

contract ShareBridgeCoordinator_GetAdapter_Success_Test is ShareBridgeCoordinatorTest {
    function setUp() public override {
        super.setUp();
        vm.prank(hubAdmin);
        hub.setSupportedChain(ARBITRUM_CHAIN_ID, true);
    }

    function test_getAdapter_shouldReturnDefault() public view {
        assertEq(address(hub.getAdapter(ARBITRUM_CHAIN_ID)), address(defaultAdapter));
    }

    function test_getAdapter_shouldReturnPreferred() public {
        vm.prank(hubAdmin);
        hub.setPreferredAdapter(ARBITRUM_CHAIN_ID, address(secondaryAdapter));

        assertEq(address(hub.getAdapter(ARBITRUM_CHAIN_ID)), address(secondaryAdapter));
    }
}

contract ShareBridgeCoordinator_SettleInbound_RevertInvalidAdapter_Test is ShareBridgeCoordinatorTest {
    function test_receiveMessage_shouldRevert_whenCallerNotAdapter() public {
        vm.prank(hubAdmin);
        hub.setSupportedChain(ARBITRUM_CHAIN_ID, true);

        vm.expectRevert(ShareBridgeCoordinator.InvalidAdapter.selector);
        hub.settleInboundBridge(ARBITRUM_CHAIN_ID, recipient, 100e6, bytes32("invalid"));
    }
}

contract ShareBridgeCoordinator_SettleInbound_RevertUnsupportedChain_Test is ShareBridgeCoordinatorTest {
    function test_receiveMessage_shouldRevert_whenChainNotSupported() public {
        vm.prank(address(defaultAdapter));
        vm.expectRevert(abi.encodeWithSelector(ShareBridgeCoordinator.ChainNotSupported.selector, ARBITRUM_CHAIN_ID));
        hub.settleInboundBridge(ARBITRUM_CHAIN_ID, recipient, 10, bytes32("unsupported"));
    }
}

contract ShareBridgeCoordinator_SetSupportedChain_Test is ShareBridgeCoordinatorTest {
    function test_setSupportedChain_shouldPersistAndEmit() public {
        vm.expectEmit();
        emit ShareBridgeCoordinator.ChainSupportUpdated(ARBITRUM_CHAIN_ID, true);

        vm.prank(hubAdmin);
        hub.setSupportedChain(ARBITRUM_CHAIN_ID, true);
        assertTrue(hub.supportedChains(ARBITRUM_CHAIN_ID));
        assertTrue(hub.isChainSupported(ARBITRUM_CHAIN_ID));

        vm.expectEmit();
        emit ShareBridgeCoordinator.ChainSupportUpdated(ARBITRUM_CHAIN_ID, false);

        vm.prank(hubAdmin);
        hub.setSupportedChain(ARBITRUM_CHAIN_ID, false);
        assertFalse(hub.supportedChains(ARBITRUM_CHAIN_ID));
        assertFalse(hub.isChainSupported(ARBITRUM_CHAIN_ID));
    }

    function test_setSupportedChain_shouldRevert_whenChainIdZero() public {
        vm.expectRevert(ShareBridgeCoordinator.ZeroNotValidInput.selector);
        vm.prank(hubAdmin);
        hub.setSupportedChain(0, true);
    }

    function test_setSupportedChain_shouldRevert_whenCallerMissingRole() public {
        vm.expectRevert(
            abi.encodeWithSelector(
                IAccessControl.AccessControlUnauthorizedAccount.selector, user, hub.BRIDGE_CONFIG_ROLE()
            )
        );
        vm.prank(user);
        hub.setSupportedChain(ARBITRUM_CHAIN_ID, true);
    }
}

contract ShareBridgeCoordinator_SetPreferredAdapter_RevertInvalidAdapter_Test is ShareBridgeCoordinatorTest {
    function test_setPreferredAdapter_shouldClear_whenAdapterZero() public {
        vm.prank(hubAdmin);
        hub.setPreferredAdapter(ARBITRUM_CHAIN_ID, address(secondaryAdapter));

        vm.expectEmit();
        emit ShareBridgeCoordinator.PreferredAdapterSet(ARBITRUM_CHAIN_ID, address(0));

        vm.prank(hubAdmin);
        hub.setPreferredAdapter(ARBITRUM_CHAIN_ID, address(0));

        assertEq(address(hub.preferredAdapter(ARBITRUM_CHAIN_ID)), address(0));
    }
}

contract ShareBridgeCoordinator_SetPreferredAdapter_Test is ShareBridgeCoordinatorTest {
    function test_setPreferredAdapter_shouldStoreAndEmit() public {
        assertEq(address(hub.preferredAdapter(ARBITRUM_CHAIN_ID)), address(0));

        vm.expectEmit();
        emit ShareBridgeCoordinator.PreferredAdapterSet(ARBITRUM_CHAIN_ID, address(secondaryAdapter));

        vm.prank(hubAdmin);
        hub.setPreferredAdapter(ARBITRUM_CHAIN_ID, address(secondaryAdapter));

        assertEq(address(hub.preferredAdapter(ARBITRUM_CHAIN_ID)), address(secondaryAdapter));
    }

    function test_setPreferredAdapter_shouldRevert_whenAdapterHubMismatch() public {
        address fakeCoordinator = makeAddr("fakeCoordinator");
        secondaryAdapter.updateBridgeCoordinator(fakeCoordinator);

        vm.expectRevert(ShareBridgeCoordinator.InvalidAdapter.selector);
        vm.prank(hubAdmin);
        hub.setPreferredAdapter(ARBITRUM_CHAIN_ID, address(secondaryAdapter));
    }

    function test_setPreferredAdapter_shouldRevert_whenCallerMissingRole() public {
        vm.expectRevert(
            abi.encodeWithSelector(
                IAccessControl.AccessControlUnauthorizedAccount.selector, user, hub.BRIDGE_CONFIG_ROLE()
            )
        );
        vm.prank(user);
        hub.setPreferredAdapter(ARBITRUM_CHAIN_ID, address(secondaryAdapter));
    }
}

contract ShareBridgeCoordinator_SettleInbound_RevertZeroInputs_Test is ShareBridgeCoordinatorTest {
    function setUp() public override {
        super.setUp();
        vm.prank(hubAdmin);
        hub.setSupportedChain(ARBITRUM_CHAIN_ID, true);
    }

    function test_receiveMessage_shouldRevert_whenRecipientZero() public {
        vm.prank(address(defaultAdapter));
        vm.expectRevert(ShareBridgeCoordinator.ZeroNotValidInput.selector);
        hub.settleInboundBridge(ARBITRUM_CHAIN_ID, address(0), 1, bytes32("zero-recipient"));
    }

    function test_receiveMessage_shouldRevert_whenAmountZero() public {
        vm.prank(address(defaultAdapter));
        vm.expectRevert(ShareBridgeCoordinator.ZeroNotValidInput.selector);
        hub.settleInboundBridge(ARBITRUM_CHAIN_ID, recipient, 0, bytes32("zero-amount"));
    }
}

contract ShareBridgeCoordinator_SettleInbound_Success_Test is ShareBridgeCoordinatorTest {
    uint256 constant BRIDGE_AMOUNT = 250e6;

    function setUp() public override {
        super.setUp();
        vm.prank(hubAdmin);
        hub.setSupportedChain(ARBITRUM_CHAIN_ID, true);
        vm.prank(hubAdmin);
        hub.configureLane(
            ARBITRUM_CHAIN_ID,
            address(defaultAdapter),
            uint128(1_000_000e6),
            uint128(10_000e6),
            ShareBridgeCoordinator.LaneMode.Active
        );
        deal(address(share), address(hub), BRIDGE_AMOUNT);
    }

    function test_receiveMessage_shouldUnlockFunds() public {
        bytes32 messageId = keccak256(
            abi.encode(address(defaultAdapter), ARBITRUM_CHAIN_ID, address(this), recipient, BRIDGE_AMOUNT, uint256(1))
        );

        vm.expectEmit();
        emit ShareBridgeCoordinator.BridgeReceived(ARBITRUM_CHAIN_ID, recipient, BRIDGE_AMOUNT, messageId);

        vm.prank(address(defaultAdapter));
        hub.settleInboundBridge(ARBITRUM_CHAIN_ID, recipient, BRIDGE_AMOUNT, messageId);
        assertEq(share.balanceOf(recipient), BRIDGE_AMOUNT);
        assertEq(share.balanceOf(address(hub)), 0);
    }
}

contract ShareBridgeCoordinator_SettleInbound_PreferredAdapter_Test is ShareBridgeCoordinatorTest {
    uint256 constant BRIDGE_AMOUNT = 150e6;

    function setUp() public override {
        super.setUp();
        vm.prank(hubAdmin);
        hub.setSupportedChain(ARBITRUM_CHAIN_ID, true);
        vm.prank(hubAdmin);
        hub.setPreferredAdapter(ARBITRUM_CHAIN_ID, address(secondaryAdapter));
        vm.prank(hubAdmin);
        hub.configureLane(
            ARBITRUM_CHAIN_ID,
            address(defaultAdapter),
            uint128(1_000_000e6),
            uint128(10_000e6),
            ShareBridgeCoordinator.LaneMode.Active
        );
        vm.prank(hubAdmin);
        hub.configureLane(
            ARBITRUM_CHAIN_ID,
            address(secondaryAdapter),
            uint128(1_000_000e6),
            uint128(10_000e6),
            ShareBridgeCoordinator.LaneMode.Active
        );
        deal(address(share), address(hub), BRIDGE_AMOUNT);
    }

    function test_receiveMessage_shouldAllowPreferredAdapter() public {
        bytes32 messageId = keccak256(
            abi.encode(
                address(secondaryAdapter), ARBITRUM_CHAIN_ID, address(this), recipient, BRIDGE_AMOUNT, uint256(7)
            )
        );

        vm.expectEmit();
        emit ShareBridgeCoordinator.BridgeReceived(ARBITRUM_CHAIN_ID, recipient, BRIDGE_AMOUNT, messageId);

        vm.prank(address(secondaryAdapter));
        hub.settleInboundBridge(ARBITRUM_CHAIN_ID, recipient, BRIDGE_AMOUNT, messageId);
        assertEq(share.balanceOf(recipient), BRIDGE_AMOUNT);
        assertEq(share.balanceOf(address(hub)), 0);
    }

    function test_receiveMessage_shouldAllowDefaultAfterOverride() public {
        deal(address(share), address(hub), BRIDGE_AMOUNT);

        bytes32 messageId = keccak256(
            abi.encode(address(defaultAdapter), ARBITRUM_CHAIN_ID, address(this), recipient, BRIDGE_AMOUNT, uint256(8))
        );

        vm.expectEmit();
        emit ShareBridgeCoordinator.BridgeReceived(ARBITRUM_CHAIN_ID, recipient, BRIDGE_AMOUNT, messageId);

        vm.prank(address(defaultAdapter));
        hub.settleInboundBridge(ARBITRUM_CHAIN_ID, recipient, BRIDGE_AMOUNT, messageId);
        assertEq(share.balanceOf(recipient), BRIDGE_AMOUNT);
        assertEq(share.balanceOf(address(hub)), 0);
    }
}
