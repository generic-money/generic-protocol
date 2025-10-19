// SPDX-License-Identifier: UNLICENSED
pragma solidity 0.8.29;

import {
    BridgeCoordinator,
    BridgeMessageCoordinator,
    IBridgeAdapter,
    IERC20
} from "../../src/bridge/BridgeCoordinator.sol";

import { BridgeCoordinatorTest, BridgeCoordinator_SettleInboundBridge_Test } from "./BridgeCoordinator.t.sol";

abstract contract BridgeCoordinator_BridgeMessage_Test is BridgeCoordinatorTest { }

contract BridgeCoordinator_BridgeMessage_Bridge_Test is BridgeCoordinator_BridgeMessage_Test {
    function test_shouldRevert_whenNoLocalAdapter() public {
        coordinator.workaround_setOutboundLocalBridgeAdapter(bridgeType, address(0)); // remove local adapter

        vm.expectRevert(BridgeCoordinator.NoLocalBridgeAdapter.selector);
        coordinator.bridge(bridgeType, remoteChainId, remoteRecipient, 1, "");
    }

    function test_shouldRevert_whenNoRemoteAdapter() public {
        // remove remote adapter
        coordinator.workaround_setOutboundRemoteBridgeAdapter(bridgeType, remoteChainId, bytes32(0));

        vm.expectRevert(BridgeCoordinator.NoRemoteBridgeAdapter.selector);
        coordinator.bridge(bridgeType, remoteChainId, remoteRecipient, 1, "");
    }

    function test_shouldRevert_whenOnlyInboundLocalAdapter() public {
        coordinator.workaround_setOutboundLocalBridgeAdapter(bridgeType, address(0)); // remove local adapter
        coordinator.workaround_setIsInboundOnlyLocalBridgeAdapter(bridgeType, localAdapter, true);

        vm.expectRevert(BridgeCoordinator.NoLocalBridgeAdapter.selector);
        coordinator.bridge(bridgeType, remoteChainId, remoteRecipient, 1, "");
    }

    function test_shouldRevert_whenOnlyInboundRemoteAdapter() public {
        // remove remote adapter
        coordinator.workaround_setOutboundRemoteBridgeAdapter(bridgeType, remoteChainId, bytes32(0));
        coordinator.workaround_setIsInboundOnlyRemoteBridgeAdapter(bridgeType, remoteChainId, remoteAdapter, true);

        vm.expectRevert(BridgeCoordinator.NoRemoteBridgeAdapter.selector);
        coordinator.bridge(bridgeType, remoteChainId, remoteRecipient, 1, "");
    }

    function test_shouldRevert_whenRemoteRecipientIsZero() public {
        vm.expectRevert(BridgeMessageCoordinator.BridgeMessage_InvalidRemoteRecipient.selector);
        coordinator.bridge(bridgeType, remoteChainId, bytes32(0), 1, "");
    }

    function test_shouldRevert_whenAmountIsZero() public {
        vm.expectRevert(BridgeMessageCoordinator.BridgeMessage_InvalidAmount.selector);
        coordinator.bridge(bridgeType, remoteChainId, remoteRecipient, 0, "");
    }

    function testFuzz_shouldCallBridgeOnLocalAdapter(
        uint256 fee,
        uint256 amount,
        bytes calldata bridgeParams
    )
        public
    {
        vm.assume(amount > 0);
        fee = bound(fee, 1 ether, 10 ether);

        deal(sender, fee);

        vm.expectCall(
            localAdapter,
            fee,
            abi.encodeWithSelector(
                IBridgeAdapter.bridge.selector,
                remoteChainId,
                remoteAdapter,
                coordinator.encodeBridgeMessage(coordinator.encodeOmnichainAddress(sender), remoteRecipient, amount),
                bridgeParams
            )
        );

        vm.prank(sender);
        coordinator.bridge{ value: fee }(bridgeType, remoteChainId, remoteRecipient, amount, bridgeParams);
    }

    function testFuzz_shouldLockTokens(uint256 amount) public {
        vm.assume(amount > 0);

        vm.expectCall(share, abi.encodeWithSelector(IERC20.transferFrom.selector, sender, address(coordinator), amount));

        vm.prank(sender);
        coordinator.bridge(bridgeType, remoteChainId, remoteRecipient, amount, "");
    }

    function test_shouldReturnMessageId() public {
        bytes32 returnedMessageId = coordinator.bridge(bridgeType, remoteChainId, remoteRecipient, 1, "");

        assertEq(returnedMessageId, messageId);
    }

    function test_shouldEmit_MessageOut() public {
        bytes memory bridgeMessageData =
            coordinator.encodeBridgeMessage(coordinator.encodeOmnichainAddress(sender), remoteRecipient, 1);

        vm.expectEmit();
        emit BridgeCoordinator.MessageOut(bridgeType, remoteChainId, messageId, bridgeMessageData);

        vm.prank(sender);
        coordinator.bridge(bridgeType, remoteChainId, remoteRecipient, 1, "");
    }

    function testFuzz_shouldEmit_BridgedOut(uint256 amount) public {
        vm.assume(amount > 0);

        vm.expectEmit();
        emit BridgeMessageCoordinator.BridgedOut(sender, remoteRecipient, amount, messageId);

        vm.prank(sender);
        coordinator.bridge(bridgeType, remoteChainId, remoteRecipient, amount, "");
    }
}

contract BridgeCoordinator_SettleInboundBridge_BridgeMessage_Test is
    BridgeCoordinator_BridgeMessage_Test,
    BridgeCoordinator_SettleInboundBridge_Test
{
    function setUp() public override {
        super.setUp();

        messageData = coordinator.encodeBridgeMessage(remoteSender, bytes32(uint256(uint160(recipient))), 500);
    }

    function test_shouldStoreFailedMessage_whenRecipientIsZero() public {
        messageData = coordinator.encodeBridgeMessage(remoteSender, bytes32(0), 500);

        vm.expectEmit();
        emit BridgeCoordinator.MessageExecutionFailed(messageId);

        vm.prank(localAdapter);
        coordinator.settleInboundMessage(bridgeType, remoteChainId, remoteAdapter, messageData, messageId);

        bytes32 failedMessageHash = keccak256(abi.encode(remoteChainId, messageData));
        assertEq(coordinator.failedMessageExecutions(messageId), failedMessageHash);
    }

    function test_shouldStoreFailedMessage_whenAmountIsZero() public {
        messageData = coordinator.encodeBridgeMessage(remoteSender, remoteRecipient, 0);

        vm.expectEmit();
        emit BridgeCoordinator.MessageExecutionFailed(messageId);

        vm.prank(localAdapter);
        coordinator.settleInboundMessage(bridgeType, remoteChainId, remoteAdapter, messageData, messageId);

        bytes32 failedMessageHash = keccak256(abi.encode(remoteChainId, messageData));
        assertEq(coordinator.failedMessageExecutions(messageId), failedMessageHash);
    }

    function testFuzz_shouldUnlockTokens(address _recipient, uint256 amount) public {
        vm.assume(_recipient != address(0));
        vm.assume(amount > 0);

        messageData =
            coordinator.encodeBridgeMessage(remoteSender, coordinator.encodeOmnichainAddress(_recipient), amount);

        vm.expectCall(share, abi.encodeWithSelector(IERC20.transfer.selector, _recipient, amount));

        vm.prank(localAdapter);
        coordinator.settleInboundMessage(bridgeType, remoteChainId, remoteAdapter, messageData, messageId);
    }

    function test_shouldEmit_BridgedIn() public {
        vm.expectEmit();
        emit BridgeMessageCoordinator.BridgedIn(remoteSender, recipient, 500, messageId);

        vm.prank(localAdapter);
        coordinator.settleInboundMessage(bridgeType, remoteChainId, remoteAdapter, messageData, messageId);
    }
}
