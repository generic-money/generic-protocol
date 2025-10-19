// SPDX-License-Identifier: UNLICENSED
pragma solidity 0.8.29;

import {
    BridgeCoordinator,
    RollbackMessageCoordinator,
    IBridgeAdapter,
    IERC20
} from "../../src/bridge/BridgeCoordinator.sol";

import { BridgeCoordinatorTest, BridgeCoordinator_SettleInboundBridge_Test } from "./BridgeCoordinator.t.sol";

abstract contract BridgeCoordinator_RollbackMessage_Test is BridgeCoordinatorTest { }

contract BridgeCoordinator_RollbackMessage_Rollback_Test is BridgeCoordinator_RollbackMessage_Test {
    bytes32 originalRemoteSender = keccak256("originalRemoteSender");
    bytes32 originalOmnichainRecipient = keccak256("originalOmnichainRecipient");
    uint256 originalAmount = 1000 ether;
    bytes32 originalMessageId = keccak256("originalMessageId");
    bytes32 failedMessagesHash;
    bytes originalMessageData;

    function setUp() public override {
        super.setUp();

        originalMessageData =
            coordinator.encodeBridgeMessage(originalRemoteSender, originalOmnichainRecipient, originalAmount);
        failedMessagesHash = keccak256(abi.encode(remoteChainId, originalMessageData));
        coordinator.workaround_setFailedMessageExecution(originalMessageId, failedMessagesHash);
    }

    function test_shouldRevert_whenNoLocalAdapter() public {
        coordinator.workaround_setOutboundLocalBridgeAdapter(bridgeType, address(0)); // remove local adapter

        vm.expectRevert(BridgeCoordinator.NoLocalBridgeAdapter.selector);
        coordinator.rollback(bridgeType, remoteChainId, originalMessageData, originalMessageId, "");
    }

    function test_shouldRevert_whenNoRemoteAdapter() public {
        // remove remote adapter
        coordinator.workaround_setOutboundRemoteBridgeAdapter(bridgeType, remoteChainId, bytes32(0));

        vm.expectRevert(BridgeCoordinator.NoRemoteBridgeAdapter.selector);
        coordinator.rollback(bridgeType, remoteChainId, originalMessageData, originalMessageId, "");
    }

    function test_shouldRevert_whenOnlyInboundLocalAdapter() public {
        coordinator.workaround_setOutboundLocalBridgeAdapter(bridgeType, address(0)); // remove local adapter
        coordinator.workaround_setIsInboundOnlyLocalBridgeAdapter(bridgeType, localAdapter, true);

        vm.expectRevert(BridgeCoordinator.NoLocalBridgeAdapter.selector);
        coordinator.rollback(bridgeType, remoteChainId, originalMessageData, originalMessageId, "");
    }

    function test_shouldRevert_whenOnlyInboundRemoteAdapter() public {
        // remove remote adapter
        coordinator.workaround_setOutboundRemoteBridgeAdapter(bridgeType, remoteChainId, bytes32(0));
        coordinator.workaround_setIsInboundOnlyRemoteBridgeAdapter(bridgeType, remoteChainId, remoteAdapter, true);

        vm.expectRevert(BridgeCoordinator.NoRemoteBridgeAdapter.selector);
        coordinator.rollback(bridgeType, remoteChainId, originalMessageData, originalMessageId, "");
    }

    function test_shouldRevert_whenNoFailedMessageExecution() public {
        bytes32 badMessageId = keccak256("badMessageId");

        vm.expectRevert(RollbackMessageCoordinator.RollbackMessage_NoFailedMessageExecution.selector);
        coordinator.rollback(bridgeType, remoteChainId, originalMessageData, badMessageId, "");
    }

    function test_shouldRevert_whenIncorrectFailedMessageData() public {
        // Register remote adapter for different chain ID so that the rollback does not revert on missing adapter
        coordinator.workaround_setOutboundRemoteBridgeAdapter(bridgeType, remoteChainId + 1, remoteAdapter);

        vm.expectRevert(RollbackMessageCoordinator.RollbackMessage_InvalidFailedMessageData.selector);
        coordinator.rollback(bridgeType, remoteChainId + 1, originalMessageData, originalMessageId, "");

        originalMessageData =
            coordinator.encodeBridgeMessage(originalRemoteSender << 1, originalOmnichainRecipient, originalAmount);
        vm.expectRevert(RollbackMessageCoordinator.RollbackMessage_InvalidFailedMessageData.selector);
        coordinator.rollback(bridgeType, remoteChainId, originalMessageData, originalMessageId, "");
    }

    function test_shouldDeleteFailedMessageHash() public {
        assertEq(coordinator.failedMessageExecutions(originalMessageId), failedMessagesHash);

        coordinator.rollback(bridgeType, remoteChainId, originalMessageData, originalMessageId, "");

        assertEq(coordinator.failedMessageExecutions(originalMessageId), bytes32(0));
    }

    function test_shouldRevert_whenFailedMessageNotBridgeType() public {
        // Encode original message as a rollback message instead of bridge message
        originalMessageData =
            coordinator.encodeRollbackMessage(originalMessageId, originalOmnichainRecipient, originalAmount);
        failedMessagesHash = keccak256(abi.encode(remoteChainId, originalMessageData));
        coordinator.workaround_setFailedMessageExecution(originalMessageId, failedMessagesHash);

        vm.expectRevert(RollbackMessageCoordinator.RollbackMessage_InvalidMessageType.selector);
        coordinator.rollback(bridgeType, remoteChainId, originalMessageData, originalMessageId, "");
    }

    function testFuzz_shouldBridgeRollbackMessage(
        bytes32 msgId,
        address sender,
        uint256 amount,
        uint256 fee,
        bytes memory bridgeParams
    )
        public
    {
        vm.assume(msgId != bytes32(0));
        fee = bound(fee, 0, 10 ether);
        deal(address(this), fee);

        originalMessageId = msgId;
        originalRemoteSender = coordinator.encodeOmnichainAddress(sender); // can be zero address
        originalAmount = amount; // can be 0

        originalMessageData = coordinator.encodeBridgeMessage(originalRemoteSender, remoteRecipient, originalAmount);
        failedMessagesHash = keccak256(abi.encode(remoteChainId, originalMessageData));
        coordinator.workaround_setFailedMessageExecution(originalMessageId, failedMessagesHash);

        bytes memory rollbackMessageData =
            coordinator.encodeRollbackMessage(originalMessageId, originalRemoteSender, originalAmount);

        vm.expectCall(
            localAdapter,
            fee,
            abi.encodeWithSelector(
                IBridgeAdapter.bridge.selector, remoteChainId, remoteAdapter, rollbackMessageData, bridgeParams
            )
        );

        coordinator.rollback{
            value: fee
        }(bridgeType, remoteChainId, originalMessageData, originalMessageId, bridgeParams);
    }

    function test_shouldEmit_MessageOut() public {
        bytes memory rollbackMessageData =
            coordinator.encodeRollbackMessage(originalMessageId, originalRemoteSender, originalAmount);

        vm.expectEmit();
        emit BridgeCoordinator.MessageOut(bridgeType, remoteChainId, messageId, rollbackMessageData);

        coordinator.rollback(bridgeType, remoteChainId, originalMessageData, originalMessageId, "");
    }

    function test_shouldEmit_RollbackedOut() public {
        vm.expectEmit();
        emit RollbackMessageCoordinator.RollbackedOut(
            originalRemoteSender, originalAmount, originalMessageId, messageId
        );

        coordinator.rollback(bridgeType, remoteChainId, originalMessageData, originalMessageId, "");
    }

    function test_shouldReturnMessageId() public {
        bytes32 returnedMessageId =
            coordinator.rollback(bridgeType, remoteChainId, originalMessageData, originalMessageId, "");

        assertEq(returnedMessageId, messageId);
    }
}

contract BridgeCoordinator_SettleInboundBridge_RollbackMessage_Test is
    BridgeCoordinator_RollbackMessage_Test,
    BridgeCoordinator_SettleInboundBridge_Test
{
    bytes32 originalMessageId = keccak256("originalMessageId");

    function setUp() public override {
        super.setUp();

        messageData =
            coordinator.encodeRollbackMessage(originalMessageId, coordinator.encodeOmnichainAddress(recipient), 500);
    }

    function test_shouldStoreFailedMessage_whenRecipientIsZero() public {
        messageData = coordinator.encodeRollbackMessage(originalMessageId, bytes32(0), 500);

        vm.expectEmit();
        emit BridgeCoordinator.MessageExecutionFailed(messageId);

        vm.prank(localAdapter);
        coordinator.settleInboundMessage(bridgeType, remoteChainId, remoteAdapter, messageData, messageId);

        bytes32 failedMessageHash = keccak256(abi.encode(remoteChainId, messageData));
        assertEq(coordinator.failedMessageExecutions(messageId), failedMessageHash);
    }

    function test_shouldStoreFailedMessage_whenAmountIsZero() public {
        messageData = coordinator.encodeRollbackMessage(originalMessageId, remoteRecipient, 0);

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

        messageData = coordinator.encodeRollbackMessage(
            originalMessageId, coordinator.encodeOmnichainAddress(_recipient), amount
        );

        vm.expectCall(share, abi.encodeWithSelector(IERC20.transfer.selector, _recipient, amount));

        vm.prank(localAdapter);
        coordinator.settleInboundMessage(bridgeType, remoteChainId, remoteAdapter, messageData, messageId);
    }

    function test_shouldEmit_RollbackedIn() public {
        vm.expectEmit();
        emit RollbackMessageCoordinator.RollbackedIn(recipient, 500, originalMessageId, messageId);

        vm.prank(localAdapter);
        coordinator.settleInboundMessage(bridgeType, remoteChainId, remoteAdapter, messageData, messageId);
    }
}
