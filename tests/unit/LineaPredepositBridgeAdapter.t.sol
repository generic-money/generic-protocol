// SPDX-License-Identifier: UNLICENSED
pragma solidity 0.8.29;

import { Test, Vm } from "forge-std/Test.sol";

import { LineaPredepositBridgeAdapter } from "../../src/bridge/adapters/LineaPredepositBridgeAdapter.sol";
import { IBridgeCoordinator } from "../../src/interfaces/IBridgeCoordinator.sol";
import { IMessageService } from "../../src/interfaces/bridges/linea/IMessageService.sol";
import { Bytes32AddressLib } from "../../src/utils/Bytes32AddressLib.sol";

contract MockBridgeCoordinator is IBridgeCoordinator {
    struct BridgeCall {
        uint16 bridgeType;
        uint256 chainId;
        bytes32 remoteRecipient;
        uint256 amount;
        bytes bridgeParams;
        uint256 value;
    }

    struct InboundCall {
        uint16 bridgeType;
        uint256 chainId;
        bytes32 remoteSender;
        bytes message;
        bytes32 messageId;
    }

    BridgeCall public lastBridgeCall;
    InboundCall public lastInboundCall;

    uint256 public bridgeCallCount;
    uint256 public settleInboundCallCount;

    bytes32 internal nextMessageId;
    bool internal hasCustomMessageId;

    mapping(uint16 bridgeType => mapping(uint256 chainId => bytes32 remoteAdapter)) public remoteBridgeAdapters;

    function bridge(
        uint16 bridgeType,
        uint256 chainId,
        bytes32 remoteRecipient,
        uint256 amount,
        bytes calldata bridgeParams
    )
        external
        payable
        override
        returns (bytes32 messageId)
    {
        lastBridgeCall = BridgeCall({
            bridgeType: bridgeType,
            chainId: chainId,
            remoteRecipient: remoteRecipient,
            amount: amount,
            bridgeParams: bridgeParams,
            value: msg.value
        });

        bridgeCallCount++;

        if (hasCustomMessageId) {
            messageId = nextMessageId;
            hasCustomMessageId = false;
        } else {
            messageId = keccak256(
                abi.encodePacked(chainId, remoteRecipient, amount, bridgeCallCount, block.timestamp)
            );
        }
    }

    function settleInboundBridge(
        uint16 bridgeType,
        uint256 chainId,
        bytes32 remoteSender,
        bytes calldata message,
        bytes32 messageId
    )
        external
        override
    {
        lastInboundCall = InboundCall({
            bridgeType: bridgeType,
            chainId: chainId,
            remoteSender: remoteSender,
            message: message,
            messageId: messageId
        });

        settleInboundCallCount++;

        bytes32 expectedRemoteAdapter = remoteBridgeAdapters[bridgeType][chainId];
        if (expectedRemoteAdapter != bytes32(0)) {
            require(remoteSender == expectedRemoteAdapter, "Mock: remote adapter mismatch");
        }
    }

    function setNextMessageId(bytes32 messageId) external {
        nextMessageId = messageId;
        hasCustomMessageId = true;
    }

    function reset() external {
        delete lastBridgeCall;
        delete lastInboundCall;
        bridgeCallCount = 0;
        settleInboundCallCount = 0;
        hasCustomMessageId = false;
        nextMessageId = bytes32(0);
    }

    function setRemoteBridgeAdapter(uint16 bridgeType, uint256 chainId, bytes32 adapter) external {
        remoteBridgeAdapters[bridgeType][chainId] = adapter;
    }
}

contract MockMessageService is IMessageService {
    struct SentMessage {
        address to;
        uint256 fee;
        bytes data;
        uint256 value;
    }

    SentMessage public lastSentMessage;
    uint256 public sendCount;

    address public senderValue;

    bool public revertOnSend;
    string public revertReason;

    function claimMessage(
        address,
        address,
        uint256,
        uint256,
        address payable,
        bytes calldata,
        uint256
    )
        external
        pure
        override
    {
        revert("claimMessage: not implemented");
    }

    function sendMessage(address _to, uint256 _fee, bytes calldata _calldata) external payable override {
        if (revertOnSend) {
            revert(bytes(revertReason).length != 0 ? revertReason : "sendMessage: forced revert");
        }

        lastSentMessage = SentMessage({ to: _to, fee: _fee, data: _calldata, value: msg.value });
        sendCount++;
    }

    function sender() external view override returns (address) {
        return senderValue;
    }

    function setSender(address newSender) external {
        senderValue = newSender;
    }

    function setRevertBehavior(bool shouldRevert, string calldata reason) external {
        revertOnSend = shouldRevert;
        revertReason = reason;
    }

    function reset() external {
        delete lastSentMessage;
        sendCount = 0;
        senderValue = address(0);
        revertOnSend = false;
        revertReason = "";
    }

    function getLastSentMessage() external view returns (SentMessage memory) {
        return lastSentMessage;
    }
}

contract LineaPredepositBridgeAdapterTest is Test {
    MockBridgeCoordinator internal coordinator;
    MockMessageService internal messageService;
    LineaPredepositBridgeAdapter internal adapter;

    address internal admin = makeAddr("admin");
    uint256 internal constant L2_CHAIN_ID = 110;
    bytes32 internal constant REMOTE_ADAPTER = bytes32(uint256(0xBEEF));

    function setUp() public {
        coordinator = new MockBridgeCoordinator();
        messageService = new MockMessageService();
        adapter = new LineaPredepositBridgeAdapter(IBridgeCoordinator(address(coordinator)), admin);
        coordinator.setRemoteBridgeAdapter(adapter.bridgeType(), L2_CHAIN_ID, REMOTE_ADAPTER);
    }

    function _queueIntent(bool sameChainWithdrawalEnabled)
        internal
        returns (
            bytes32 messageId,
            IBridgeCoordinator.Message memory payload,
            bytes memory encodedMessage,
            bytes memory bridgeParams
        )
    {
        vm.prank(admin);
        adapter.setChainConfig(L2_CHAIN_ID, true, false, sameChainWithdrawalEnabled);

        payload = IBridgeCoordinator.Message({
            omnichainSender: bytes32(uint256(uint160(makeAddr("intent-sender")))),
            omnichainRecipient: bytes32(uint256(uint160(makeAddr("intent-recipient")))),
            amount: 1_000_000
        });
        encodedMessage = abi.encode(payload);
        bridgeParams = bytes("queued-bridge-params");

        messageId = adapter.getMessageId(L2_CHAIN_ID);

        vm.prank(address(coordinator));
        bytes32 returnedMessageId = adapter.bridge(L2_CHAIN_ID, REMOTE_ADAPTER, encodedMessage, bridgeParams);

        assertEq(returnedMessageId, messageId, "unexpected message id when queueing intent");
    }

    function test_setChainConfig_updatesFlags() public {
        vm.recordLogs();

        vm.prank(admin);
        adapter.setChainConfig(L2_CHAIN_ID, true, false, true);

        Vm.Log[] memory logs = vm.getRecordedLogs();
        assertEq(logs.length, 1, "expected single ChainConfigUpdated log");

        bytes32 expectedSig = keccak256("ChainConfigUpdated(uint256,bool,bool,bool)");
        assertEq(logs[0].topics[0], expectedSig, "event signature mismatch");
        assertEq(uint256(logs[0].topics[1]), L2_CHAIN_ID, "chain id topic mismatch");

        (bool logDepositEnabled, bool logDispatchEnabled, bool logSameChainEnabled) =
            abi.decode(logs[0].data, (bool, bool, bool));
        assertTrue(logDepositEnabled, "log deposit flag incorrect");
        assertFalse(logDispatchEnabled, "log dispatch flag incorrect");
        assertTrue(logSameChainEnabled, "log same chain flag incorrect");

        (bool depositEnabled, bool dispatchEnabled, bool sameChainWithdrawalEnabled) = adapter.chainConfig(L2_CHAIN_ID);

        assertTrue(depositEnabled, "deposit flag not set");
        assertFalse(dispatchEnabled, "dispatch flag not updated");
        assertTrue(sameChainWithdrawalEnabled, "same-chain withdrawal flag not set");
    }

    function test_setChainConfig_revertsOnInvalidConfig() public {
        vm.prank(admin);
        vm.expectRevert(
            abi.encodeWithSelector(LineaPredepositBridgeAdapter.InvalidChainConfig.selector, L2_CHAIN_ID)
        );
        adapter.setChainConfig(L2_CHAIN_ID, false, true, false);
    }

    function test_setChainConfig_noopWhenUnchanged() public {
        vm.prank(admin);
        adapter.setChainConfig(L2_CHAIN_ID, true, true, false);

        vm.recordLogs();

        vm.prank(admin);
        adapter.setChainConfig(L2_CHAIN_ID, true, true, false);

        Vm.Log[] memory logs = vm.getRecordedLogs();
        assertEq(logs.length, 0, "expected no event when config unchanged");

        (bool depositEnabled, bool dispatchEnabled, bool sameChainWithdrawalEnabled) = adapter.chainConfig(L2_CHAIN_ID);

        assertTrue(depositEnabled, "deposit flag mutated");
        assertTrue(dispatchEnabled, "dispatch flag mutated");
        assertFalse(sameChainWithdrawalEnabled, "same-chain flag mutated");
    }

    function test_dispatchBridge_revertsWhenDepositsDisabled() public {
        vm.expectRevert(
            abi.encodeWithSelector(LineaPredepositBridgeAdapter.DepositsDisabled.selector, L2_CHAIN_ID)
        );
        vm.prank(address(coordinator));
        adapter.bridge(L2_CHAIN_ID, REMOTE_ADAPTER, abi.encode("msg"), bytes("params"));
    }

    function test_dispatchBridge_queuesIntentWhenDispatchDisabled() public {
        vm.prank(admin);
        adapter.setChainConfig(L2_CHAIN_ID, true, false, false);

        bytes memory message = abi.encode("payload");
        bytes memory bridgeParams = bytes("params");

        bytes32 expectedMessageId = adapter.getMessageId(L2_CHAIN_ID);

        vm.recordLogs();
        vm.prank(address(coordinator));
        bytes32 returnedMessageId = adapter.bridge(L2_CHAIN_ID, REMOTE_ADAPTER, message, bridgeParams);

        assertEq(returnedMessageId, expectedMessageId, "unexpected message id");

        Vm.Log[] memory logs = vm.getRecordedLogs();
        assertEq(logs.length, 1, "expected single BridgingIntentQueued log");

        bytes32 expectedSig = keccak256("BridgingIntentQueued(bytes32,uint256,bytes32)");
        assertEq(logs[0].topics[0], expectedSig, "event signature mismatch");
        assertEq(logs[0].topics[1], returnedMessageId, "message id topic mismatch");
        assertEq(uint256(logs[0].topics[2]), L2_CHAIN_ID, "chain id topic mismatch");
        assertEq(logs[0].topics[3], REMOTE_ADAPTER, "remote adapter topic mismatch");

        (uint256 chainId, bytes32 remoteAdapter, bytes memory storedMessage, bytes memory storedParams) =
            adapter.bridgingIntents(returnedMessageId);

        assertEq(chainId, L2_CHAIN_ID, "chain id mismatch");
        assertEq(remoteAdapter, REMOTE_ADAPTER, "remote adapter mismatch");
        assertEq(storedMessage, message, "message mismatch");
        assertEq(storedParams, bridgeParams, "params mismatch");
    }

    function test_dispatchBridge_dispatchesWhenEnabled() public {
        vm.prank(admin);
        adapter.setChainConfig(L2_CHAIN_ID, true, true, false);

        vm.prank(admin);
        adapter.setMessageService(address(messageService), L2_CHAIN_ID);

        bytes memory message = abi.encode(IBridgeCoordinator.Message(bytes32(uint256(1)), bytes32(uint256(2)), 3));
        bytes memory bridgeParams = bytes("params");

        bytes32 expectedMessageId = adapter.getMessageId(L2_CHAIN_ID);

        vm.prank(address(coordinator));
        bytes32 messageId = adapter.bridge{ value: 0 }(L2_CHAIN_ID, REMOTE_ADAPTER, message, bridgeParams);

        assertEq(messageId, expectedMessageId, "unexpected message id");

        MockMessageService.SentMessage memory sent = messageService.getLastSentMessage();
        assertEq(sent.to, address(uint160(uint256(REMOTE_ADAPTER))), "remote adapter target mismatch");
        assertEq(sent.fee, 0, "fee mismatch");
        assertEq(sent.value, 0, "value mismatch");
        assertEq(sent.data, abi.encodeCall(adapter.settleInboundBridge, (message, messageId)), "calldata mismatch");
        assertEq(messageService.sendCount(), 1, "send count mismatch");
    }

    function test_requestSameChainIntentWithdrawal_revertsWhenIntentMissing() public {
        bytes32 missingMessageId = keccak256("missing-intent");

        vm.expectRevert(
            abi.encodeWithSelector(LineaPredepositBridgeAdapter.BridgingIntentNotFound.selector, missingMessageId)
        );
        adapter.requestSameChainIntentWithdrawal(missingMessageId, msg.sender);
    }

    function test_requestSameChainIntentWithdrawal_revertsWhenSameChainWithdrawalsDisabled() public {
        (bytes32 messageId,,,) = _queueIntent(false);

        vm.expectRevert(
            abi.encodeWithSelector(LineaPredepositBridgeAdapter.SameChainWithdrawalsDisabled.selector, L2_CHAIN_ID)
        );
        adapter.requestSameChainIntentWithdrawal(messageId, msg.sender);
    }

    function test_requestSameChainIntentWithdrawal_settlesWhenEnabled() public {
        (bytes32 messageId, IBridgeCoordinator.Message memory payload, bytes memory encodedMessage,) =
            _queueIntent(true);
        encodedMessage;

        address intentSender = address(uint160(uint256(payload.omnichainSender)));
        address receiver = makeAddr("same-chain-receiver");

        vm.prank(intentSender);
        adapter.requestSameChainIntentWithdrawal(messageId, receiver);

        (uint256 storedChainId,, bytes memory storedMessage,) = adapter.bridgingIntents(messageId);
        assertEq(storedChainId, 0, "intent not cleared");
        assertEq(storedMessage.length, 0, "message not cleared");

        assertEq(coordinator.settleInboundCallCount(), 1, "coordinator not invoked");

        (
            uint16 recordedBridgeType,
            uint256 recordedChainId,
            bytes32 recordedRemoteSender,
            bytes memory recordedMessage,
            bytes32 recordedMessageId
        ) = coordinator.lastInboundCall();

        assertEq(recordedBridgeType, adapter.bridgeType(), "bridge type mismatch");
        assertEq(recordedChainId, L2_CHAIN_ID, "chain id mismatch");
        assertEq(recordedRemoteSender, REMOTE_ADAPTER, "remote sender mismatch");
        bytes memory expectedMessage = abi.encode(
            IBridgeCoordinator.Message({
                omnichainSender: payload.omnichainSender,
                omnichainRecipient: Bytes32AddressLib.toBytes32WithLowAddress(receiver),
                amount: payload.amount
            })
        );

        assertEq(keccak256(recordedMessage), keccak256(expectedMessage), "message payload mismatch");
        assertEq(recordedMessageId, messageId, "message id mismatch");
    }

    function test_dispatchBridgingIntent_revertsWhenIntentMissing() public {
        bytes32 missingMessageId = keccak256("missing-dispatch-intent");

        vm.expectRevert(
            abi.encodeWithSelector(LineaPredepositBridgeAdapter.BridgingIntentNotFound.selector, missingMessageId)
        );
        adapter.dispatchBridgingIntent(missingMessageId);
    }

    function test_dispatchBridgingIntent_revertsWhenDepositsDisabled() public {
        (bytes32 messageId,,,) = _queueIntent(false);

        vm.prank(admin);
        adapter.setChainConfig(L2_CHAIN_ID, false, false, false);

        vm.expectRevert(
            abi.encodeWithSelector(LineaPredepositBridgeAdapter.DepositsDisabled.selector, L2_CHAIN_ID)
        );
        adapter.dispatchBridgingIntent(messageId);
    }

    function test_dispatchBridgingIntent_revertsWhenDispatchDisabled() public {
        (bytes32 messageId,,,) = _queueIntent(false);

        vm.expectRevert(
            abi.encodeWithSelector(LineaPredepositBridgeAdapter.BridgingDisabled.selector, L2_CHAIN_ID)
        );
        adapter.dispatchBridgingIntent(messageId);
    }

    function test_dispatchBridgingIntent_dispatchesAndClearsIntent() public {
        (bytes32 messageId,, bytes memory encodedMessage,) = _queueIntent(false);

        vm.prank(admin);
        adapter.setMessageService(address(messageService), L2_CHAIN_ID);

        vm.prank(admin);
        adapter.setChainConfig(L2_CHAIN_ID, true, true, false);

        vm.recordLogs();
        adapter.dispatchBridgingIntent(messageId);

        Vm.Log[] memory logs = vm.getRecordedLogs();
        assertEq(logs.length, 1, "expected single BridgingIntentDispatched log");

        bytes32 expectedSig = keccak256("BridgingIntentDispatched(bytes32,uint256,bytes32)");
        assertEq(logs[0].topics[0], expectedSig, "event signature mismatch");
        assertEq(logs[0].topics[1], messageId, "message id topic mismatch");
        assertEq(uint256(logs[0].topics[2]), L2_CHAIN_ID, "chain id topic mismatch");
        assertEq(logs[0].topics[3], REMOTE_ADAPTER, "remote adapter topic mismatch");

        (uint256 storedChainId,, bytes memory storedMessage,) = adapter.bridgingIntents(messageId);
        assertEq(storedChainId, 0, "intent not cleared after dispatch");
        assertEq(storedMessage.length, 0, "stored message not cleared after dispatch");

        MockMessageService.SentMessage memory sent = messageService.getLastSentMessage();
        assertEq(sent.to, address(uint160(uint256(REMOTE_ADAPTER))), "remote adapter target mismatch");
        assertEq(sent.fee, 0, "fee mismatch");
        assertEq(sent.value, 0, "value mismatch");
        assertEq(sent.data, abi.encodeCall(adapter.settleInboundBridge, (encodedMessage, messageId)), "calldata mismatch");
        assertEq(messageService.sendCount(), 1, "send count mismatch");
    }
}
