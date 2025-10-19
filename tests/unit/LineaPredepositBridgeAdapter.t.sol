// SPDX-License-Identifier: UNLICENSED
pragma solidity 0.8.29;

import { Test, Vm } from "forge-std/Test.sol";

import { LineaPredepositBridgeAdapter } from "../../src/bridge/adapters/LineaPredepositBridgeAdapter.sol";
import { BaseAdapter } from "../../src/bridge/adapters/BaseAdapter.sol";
import { IBridgeCoordinator } from "../../src/interfaces/IBridgeCoordinator.sol";
import { BaseBridgeCoordinator } from "../../src/bridge/coordinator/BaseBridgeCoordinator.sol";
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

    receive() external payable { }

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
            messageId = keccak256(abi.encodePacked(chainId, remoteRecipient, amount, bridgeCallCount, block.timestamp));
        }
    }

    function settleInboundMessage(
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
            bridgeType: bridgeType, chainId: chainId, remoteSender: remoteSender, message: message, messageId: messageId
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
    uint256 internal constant PLACEHOLDER_CHAIN_ID = 6969;
    bytes32 internal constant PLACEHOLDER_REMOTE_ADAPTER = bytes32(uint256(0xB00B2));
    bytes32 internal constant ALT_REMOTE_ADAPTER = bytes32(uint256(0xF00D));
    LineaPredepositBridgeAdapter.ChainState internal constant INVALID_CHAIN_STATE =
        LineaPredepositBridgeAdapter.ChainState(uint8(type(uint8).max));

    function setUp() public {
        coordinator = new MockBridgeCoordinator();
        messageService = new MockMessageService();
        adapter = new LineaPredepositBridgeAdapter(IBridgeCoordinator(address(coordinator)), admin);
        coordinator.setRemoteBridgeAdapter(adapter.bridgeType(), L2_CHAIN_ID, REMOTE_ADAPTER);
    }

    function _queueIntent(
        uint256 chainId,
        bytes32 remoteAdapter,
        bool sameChainWithdrawalEnabled
    )
        internal
        returns (
            bytes32 messageId,
            BaseBridgeCoordinator.Message memory payload,
            bytes memory encodedMessage,
            bytes memory bridgeParams
        )
    {
        vm.prank(admin);
        adapter.enableDeposits(chainId, remoteAdapter);

        payload = BaseBridgeCoordinator.Message({
            messageType: BaseBridgeCoordinator.MessageType.BRIDGE,
            data: abi.encode(
                BaseBridgeCoordinator.BridgeMessage({
                    omnichainSender: bytes32(uint256(uint160(makeAddr("intent-sender")))),
                    omnichainRecipient: bytes32(uint256(uint160(makeAddr("intent-recipient")))),
                    amount: 1_000_000
                })
            )
        });
        encodedMessage = abi.encode(payload);
        bridgeParams = bytes("queued-bridge-params");

        messageId = adapter.getMessageId(chainId);

        vm.prank(address(coordinator));
        bytes32 returnedMessageId = adapter.bridge(chainId, remoteAdapter, encodedMessage, bridgeParams);

        assertEq(returnedMessageId, messageId, "unexpected message id when queueing intent");

        if (sameChainWithdrawalEnabled) {
            vm.prank(admin);
            adapter.enableLocalWithdrawals(chainId, remoteAdapter);
        }
    }

    function test_enableDeposits_transitionsFromDisabled() public {
        vm.recordLogs();

        bytes32 chainAdapterKey = keccak256(abi.encodePacked(L2_CHAIN_ID, REMOTE_ADAPTER));

        vm.prank(admin);
        adapter.enableDeposits(L2_CHAIN_ID, REMOTE_ADAPTER);

        Vm.Log[] memory logs = vm.getRecordedLogs();
        assertEq(logs.length, 1, "expected single ChainConfigUpdated log");

        bytes32 expectedSig = keccak256("ChainConfigUpdated(uint256,uint8)");
        assertEq(logs[0].topics[0], expectedSig, "event signature mismatch");
        assertEq(uint256(logs[0].topics[1]), L2_CHAIN_ID, "chain id topic mismatch");

        uint256 loggedState = abi.decode(logs[0].data, (uint256));
        assertEq(loggedState, uint256(LineaPredepositBridgeAdapter.ChainState.Deposits), "log state incorrect");

        LineaPredepositBridgeAdapter.ChainState storedState = adapter.chainState(chainAdapterKey);
        assertEq(uint8(storedState), uint8(LineaPredepositBridgeAdapter.ChainState.Deposits), "chain state not updated");
    }

    function test_enableDeposits_revertsWhenNotDisabled() public {
        bytes32 chainAdapterKey = keccak256(abi.encodePacked(L2_CHAIN_ID, REMOTE_ADAPTER));

        vm.prank(admin);
        adapter.enableDeposits(L2_CHAIN_ID, REMOTE_ADAPTER);

        vm.prank(admin);
        vm.expectRevert(
            abi.encodeWithSelector(
                LineaPredepositBridgeAdapter.InvalidStateTransition.selector,
                chainAdapterKey,
                LineaPredepositBridgeAdapter.ChainState.Deposits,
                LineaPredepositBridgeAdapter.ChainState.Disabled
            )
        );
        adapter.enableDeposits(L2_CHAIN_ID, REMOTE_ADAPTER);
    }

    function test_enableLocalWithdrawals_transitionsFromDeposits() public {
        bytes32 chainAdapterKey = keccak256(abi.encodePacked(L2_CHAIN_ID, REMOTE_ADAPTER));

        vm.prank(admin);
        adapter.enableDeposits(L2_CHAIN_ID, REMOTE_ADAPTER);

        vm.recordLogs();
        vm.prank(admin);
        adapter.enableLocalWithdrawals(L2_CHAIN_ID, REMOTE_ADAPTER);

        Vm.Log[] memory logs = vm.getRecordedLogs();
        assertEq(logs.length, 1, "expected single ChainConfigUpdated log");

        bytes32 expectedSig = keccak256("ChainConfigUpdated(uint256,uint8)");
        assertEq(logs[0].topics[0], expectedSig, "event signature mismatch");
        assertEq(uint256(logs[0].topics[1]), L2_CHAIN_ID, "chain id topic mismatch");

        uint256 loggedState = abi.decode(logs[0].data, (uint256));
        assertEq(loggedState, uint256(LineaPredepositBridgeAdapter.ChainState.LocalWithdrawals), "log state incorrect");

        LineaPredepositBridgeAdapter.ChainState storedState = adapter.chainState(chainAdapterKey);
        assertEq(
            uint8(storedState),
            uint8(LineaPredepositBridgeAdapter.ChainState.LocalWithdrawals),
            "chain state not updated"
        );
    }

    function test_enableLocalWithdrawals_revertsWhenNotDeposits() public {
        bytes32 chainAdapterKey = keccak256(abi.encodePacked(L2_CHAIN_ID, REMOTE_ADAPTER));

        vm.prank(admin);
        adapter.enableDeposits(L2_CHAIN_ID, REMOTE_ADAPTER);

        vm.prank(admin);
        adapter.enableLocalWithdrawals(L2_CHAIN_ID, REMOTE_ADAPTER);

        vm.prank(admin);
        vm.expectRevert(
            abi.encodeWithSelector(
                LineaPredepositBridgeAdapter.InvalidStateTransition.selector,
                chainAdapterKey,
                LineaPredepositBridgeAdapter.ChainState.LocalWithdrawals,
                LineaPredepositBridgeAdapter.ChainState.Deposits
            )
        );
        adapter.enableLocalWithdrawals(L2_CHAIN_ID, REMOTE_ADAPTER);
    }

    function test_enableDispatch_transitionsFromDepositsAndSetsOverride() public {
        bytes32 chainAdapterKey = keccak256(abi.encodePacked(PLACEHOLDER_CHAIN_ID, PLACEHOLDER_REMOTE_ADAPTER));

        vm.prank(admin);
        adapter.enableDeposits(PLACEHOLDER_CHAIN_ID, PLACEHOLDER_REMOTE_ADAPTER);

        vm.recordLogs();
        vm.prank(admin);
        adapter.enableDispatch(PLACEHOLDER_CHAIN_ID, PLACEHOLDER_REMOTE_ADAPTER, L2_CHAIN_ID, REMOTE_ADAPTER);

        Vm.Log[] memory logs = vm.getRecordedLogs();
        assertEq(logs.length, 2, "expected ChainConfigUpdated and ChainOverrideConfigured logs");

        bytes32 expectedConfigSig = keccak256("ChainConfigUpdated(uint256,uint8)");
        assertEq(logs[0].topics[0], expectedConfigSig, "config event signature mismatch");
        assertEq(uint256(logs[0].topics[1]), PLACEHOLDER_CHAIN_ID, "config chain id mismatch");
        uint256 configState = abi.decode(logs[0].data, (uint256));
        assertEq(configState, uint256(LineaPredepositBridgeAdapter.ChainState.Dispatch), "state log mismatch");

        bytes32 expectedOverrideSig = keccak256("ChainOverrideConfigured(bytes32,uint256,bytes32)");
        assertEq(logs[1].topics[0], expectedOverrideSig, "override event signature mismatch");
        assertEq(logs[1].topics[1], chainAdapterKey, "override key mismatch");
        assertEq(uint256(logs[1].topics[2]), L2_CHAIN_ID, "override chain id mismatch");
        assertEq(logs[1].topics[3], REMOTE_ADAPTER, "override remote adapter mismatch");

        (uint256 storedChainId, bytes32 storedRemoteAdapter) = adapter.chainOverrides(chainAdapterKey);
        assertEq(storedChainId, L2_CHAIN_ID, "stored chain id mismatch");
        assertEq(storedRemoteAdapter, REMOTE_ADAPTER, "stored remote adapter mismatch");

        LineaPredepositBridgeAdapter.ChainState storedState = adapter.chainState(chainAdapterKey);
        assertEq(
            uint8(storedState), uint8(LineaPredepositBridgeAdapter.ChainState.Dispatch), "dispatch state not recorded"
        );
    }

    function test_enableDispatch_allowsOverrideUpdatesInDispatch() public {
        bytes32 chainAdapterKey = keccak256(abi.encodePacked(PLACEHOLDER_CHAIN_ID, PLACEHOLDER_REMOTE_ADAPTER));

        vm.prank(admin);
        adapter.enableDeposits(PLACEHOLDER_CHAIN_ID, PLACEHOLDER_REMOTE_ADAPTER);

        vm.prank(admin);
        adapter.enableDispatch(PLACEHOLDER_CHAIN_ID, PLACEHOLDER_REMOTE_ADAPTER, L2_CHAIN_ID, REMOTE_ADAPTER);

        vm.recordLogs();
        vm.prank(admin);
        adapter.enableDispatch(
            PLACEHOLDER_CHAIN_ID, PLACEHOLDER_REMOTE_ADAPTER, PLACEHOLDER_CHAIN_ID, ALT_REMOTE_ADAPTER
        );

        Vm.Log[] memory logs = vm.getRecordedLogs();
        assertEq(logs.length, 1, "expected only ChainOverrideConfigured log");

        bytes32 expectedOverrideSig = keccak256("ChainOverrideConfigured(bytes32,uint256,bytes32)");
        assertEq(logs[0].topics[0], expectedOverrideSig, "override event signature mismatch");
        assertEq(logs[0].topics[1], chainAdapterKey, "override key mismatch");
        assertEq(uint256(logs[0].topics[2]), PLACEHOLDER_CHAIN_ID, "override chain id mismatch");
        assertEq(logs[0].topics[3], ALT_REMOTE_ADAPTER, "override remote adapter mismatch");

        (uint256 storedChainId, bytes32 storedRemoteAdapter) = adapter.chainOverrides(chainAdapterKey);
        assertEq(storedChainId, PLACEHOLDER_CHAIN_ID, "stored chain id mismatch after update");
        assertEq(storedRemoteAdapter, ALT_REMOTE_ADAPTER, "stored remote adapter mismatch after update");
    }

    function test_enableDispatch_revertsWhenNotDepositsOrDispatch() public {
        bytes32 chainAdapterKey = keccak256(abi.encodePacked(PLACEHOLDER_CHAIN_ID, PLACEHOLDER_REMOTE_ADAPTER));

        vm.prank(admin);
        vm.expectRevert(
            abi.encodeWithSelector(
                LineaPredepositBridgeAdapter.InvalidStateTransition.selector,
                chainAdapterKey,
                LineaPredepositBridgeAdapter.ChainState.Disabled,
                LineaPredepositBridgeAdapter.ChainState.Deposits
            )
        );
        adapter.enableDispatch(PLACEHOLDER_CHAIN_ID, PLACEHOLDER_REMOTE_ADAPTER, L2_CHAIN_ID, REMOTE_ADAPTER);
    }

    function test_dispatchBridge_revertsWhenDepositsDisabled() public {
        vm.expectRevert(abi.encodeWithSelector(LineaPredepositBridgeAdapter.DepositsDisabled.selector, L2_CHAIN_ID));
        vm.prank(address(coordinator));
        adapter.bridge(L2_CHAIN_ID, REMOTE_ADAPTER, abi.encode("msg"), bytes("params"));
    }

    function test_dispatchBridge_revertsWhenLocalWithdrawalsOnly() public {
        vm.prank(admin);
        adapter.enableDeposits(L2_CHAIN_ID, REMOTE_ADAPTER);
        vm.prank(admin);
        adapter.enableLocalWithdrawals(L2_CHAIN_ID, REMOTE_ADAPTER);

        vm.prank(address(coordinator));
        vm.expectRevert(abi.encodeWithSelector(LineaPredepositBridgeAdapter.DepositsDisabled.selector, L2_CHAIN_ID));
        adapter.bridge(L2_CHAIN_ID, REMOTE_ADAPTER, abi.encode("msg"), bytes("params"));
    }

    function test_dispatchBridge_queuesIntentWhenDispatchDisabled() public {
        vm.prank(admin);
        adapter.enableDeposits(L2_CHAIN_ID, REMOTE_ADAPTER);

        bytes memory message = abi.encode("payload");
        bytes memory bridgeParams = bytes("params");

        bytes32 expectedMessageId = adapter.getMessageId(L2_CHAIN_ID);

        vm.recordLogs();
        vm.prank(address(coordinator));
        bytes32 returnedMessageId = adapter.bridge(L2_CHAIN_ID, REMOTE_ADAPTER, message, bridgeParams);

        assertEq(returnedMessageId, expectedMessageId, "unexpected message id");

        Vm.Log[] memory logs = vm.getRecordedLogs();
        assertEq(logs.length, 1, "expected single BridgingIntentQueued log");

        bytes32 expectedSig = keccak256("BridgingIntentQueued(bytes32,bytes32)");
        assertEq(logs[0].topics[0], expectedSig, "event signature mismatch");
        assertEq(logs[0].topics[1], returnedMessageId, "message id topic mismatch");
        assertEq(
            logs[0].topics[2], keccak256(abi.encodePacked(L2_CHAIN_ID, REMOTE_ADAPTER)), "chain adapter key mismatch"
        );

        (bytes32 chainAdapterKey, bytes memory storedMessage) = adapter.bridgingIntents(returnedMessageId);

        assertEq(
            chainAdapterKey,
            keccak256(abi.encodePacked(L2_CHAIN_ID, REMOTE_ADAPTER)),
            "Hash of chainId and adapter missmatch"
        );
        assertEq(storedMessage, message, "message mismatch");
    }

    function test_requestSameChainIntentWithdrawal_revertsWhenIntentMissing() public {
        bytes32 missingMessageId = keccak256("missing-intent");

        vm.expectRevert(
            abi.encodeWithSelector(LineaPredepositBridgeAdapter.BridgingIntentNotFound.selector, missingMessageId)
        );
        adapter.requestSameChainIntentWithdrawal(L2_CHAIN_ID, REMOTE_ADAPTER, missingMessageId, msg.sender);
    }

    function test_requestSameChainIntentWithdrawal_revertsWhenSameChainWithdrawalsDisabled() public {
        (bytes32 messageId,,,) = _queueIntent(L2_CHAIN_ID, REMOTE_ADAPTER, false);

        vm.expectRevert(
            abi.encodeWithSelector(LineaPredepositBridgeAdapter.LocalWithdrawalsDisabled.selector, L2_CHAIN_ID)
        );
        adapter.requestSameChainIntentWithdrawal(L2_CHAIN_ID, REMOTE_ADAPTER, messageId, msg.sender);
    }

    function test_requestSameChainIntentWithdrawal_settlesWhenEnabled() public {
        (bytes32 messageId, BaseBridgeCoordinator.Message memory messagePayload,,) =
            _queueIntent(L2_CHAIN_ID, REMOTE_ADAPTER, true);

        BaseBridgeCoordinator.BridgeMessage memory payload =
            abi.decode(messagePayload.data, (BaseBridgeCoordinator.BridgeMessage));

        address intentSender = address(uint160(uint256(payload.omnichainSender)));
        address receiver = makeAddr("same-chain-receiver");

        vm.prank(intentSender);
        adapter.requestSameChainIntentWithdrawal(L2_CHAIN_ID, REMOTE_ADAPTER, messageId, receiver);

        bytes memory expectedMessage = abi.encode(
            BaseBridgeCoordinator.Message({
                messageType: BaseBridgeCoordinator.MessageType.BRIDGE,
                data: abi.encode(
                    BaseBridgeCoordinator.BridgeMessage({
                        omnichainSender: bytes32(0),
                        omnichainRecipient: Bytes32AddressLib.toBytes32WithLowAddress(receiver),
                        amount: payload.amount
                    })
                )
            })
        );

        (bytes32 postWithdrawalChainAdapterKey, bytes memory postWithdrawalMessage) = adapter.bridgingIntents(messageId);
        assertEq(postWithdrawalChainAdapterKey, 0, "intent not cleared");
        assertEq(postWithdrawalMessage.length, 0, "message not cleared");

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

    function test_dispatchBridgingIntent_revertsWithoutChainOverride() public {
        (bytes32 messageId,,,) = _queueIntent(L2_CHAIN_ID, REMOTE_ADAPTER, false);

        bytes32 chainAdapterKey = keccak256(abi.encodePacked(L2_CHAIN_ID, REMOTE_ADAPTER));
        vm.expectRevert(
            abi.encodeWithSelector(LineaPredepositBridgeAdapter.InvalidChainAdapterKey.selector, chainAdapterKey)
        );
        adapter.dispatchBridgingIntent(messageId);
    }

    function test_dispatchBridgingIntent_dispatchesAfterAliasConfigured() public {
        (bytes32 messageId,, bytes memory encodedMessage,) =
            _queueIntent(PLACEHOLDER_CHAIN_ID, PLACEHOLDER_REMOTE_ADAPTER, false);

        bytes32 placeholderKey = keccak256(abi.encodePacked(PLACEHOLDER_CHAIN_ID, PLACEHOLDER_REMOTE_ADAPTER));

        vm.expectRevert(
            abi.encodeWithSelector(LineaPredepositBridgeAdapter.InvalidChainAdapterKey.selector, placeholderKey)
        );
        adapter.dispatchBridgingIntent(messageId);

        vm.prank(admin);
        adapter.setMessageService(address(messageService), L2_CHAIN_ID);

        vm.prank(admin);
        adapter.enableDispatch(PLACEHOLDER_CHAIN_ID, PLACEHOLDER_REMOTE_ADAPTER, L2_CHAIN_ID, REMOTE_ADAPTER);

        vm.recordLogs();
        adapter.dispatchBridgingIntent(messageId);

        Vm.Log[] memory logs = vm.getRecordedLogs();
        assertEq(logs.length, 1, "expected single BridgingIntentDispatched log");

        bytes32 expectedSig = keccak256("BridgingIntentDispatched(bytes32,bytes32)");
        assertEq(logs[0].topics[0], expectedSig, "event signature mismatch");
        assertEq(logs[0].topics[1], messageId, "message id topic mismatch");
        assertEq(logs[0].topics[2], placeholderKey, "chain adapter key mismatch");

        (bytes32 postDispatchChainAdapterKey, bytes memory postDispatchMessage) = adapter.bridgingIntents(messageId);
        assertEq(postDispatchChainAdapterKey, 0, "intent not cleared after dispatch");
        assertEq(postDispatchMessage.length, 0, "stored message not cleared after dispatch");

        MockMessageService.SentMessage memory sent = messageService.getLastSentMessage();
        assertEq(sent.to, address(uint160(uint256(REMOTE_ADAPTER))), "remote adapter target mismatch");
        assertEq(sent.fee, 0, "fee mismatch");
        assertEq(sent.value, 0, "value mismatch");
        assertEq(
            sent.data, abi.encodeCall(adapter.settleInboundBridge, (encodedMessage, messageId)), "calldata mismatch"
        );
        assertEq(messageService.sendCount(), 1, "send count mismatch");
    }

    function test_dispatchBridgingIntent_revertsWhenMessageServiceMissing() public {
        (bytes32 messageId,,,) = _queueIntent(L2_CHAIN_ID, REMOTE_ADAPTER, false);

        vm.prank(admin);
        adapter.enableDispatch(L2_CHAIN_ID, REMOTE_ADAPTER, L2_CHAIN_ID, REMOTE_ADAPTER);

        vm.expectRevert(abi.encodeWithSelector(BaseAdapter.InvalidZeroAddress.selector));
        adapter.dispatchBridgingIntent(messageId);
    }

    function test_dispatchBridgingIntent_dispatchesAndClearsIntent() public {
        (bytes32 messageId,, bytes memory encodedMessage,) = _queueIntent(L2_CHAIN_ID, REMOTE_ADAPTER, false);

        vm.prank(admin);
        adapter.enableDispatch(L2_CHAIN_ID, REMOTE_ADAPTER, L2_CHAIN_ID, REMOTE_ADAPTER);

        vm.prank(admin);
        adapter.setMessageService(address(messageService), L2_CHAIN_ID);

        vm.recordLogs();
        adapter.dispatchBridgingIntent(messageId);

        Vm.Log[] memory logs = vm.getRecordedLogs();
        assertEq(logs.length, 1, "expected single BridgingIntentDispatched log");

        bytes32 expectedSig = keccak256("BridgingIntentDispatched(bytes32,bytes32)");
        assertEq(logs[0].topics[0], expectedSig, "event signature mismatch");
        assertEq(logs[0].topics[1], messageId, "message id topic mismatch");
        assertEq(
            logs[0].topics[2], keccak256(abi.encodePacked(L2_CHAIN_ID, REMOTE_ADAPTER)), "chain adapter key mismatch"
        );

        (bytes32 postDispatchChainAdapterKey, bytes memory postDispatchMessage) = adapter.bridgingIntents(messageId);
        assertEq(postDispatchChainAdapterKey, 0, "intent not cleared after dispatch");
        assertEq(postDispatchMessage.length, 0, "stored message not cleared after dispatch");

        MockMessageService.SentMessage memory sent = messageService.getLastSentMessage();
        assertEq(sent.to, address(uint160(uint256(REMOTE_ADAPTER))), "remote adapter target mismatch");
        assertEq(sent.fee, 0, "fee mismatch");
        assertEq(sent.value, 0, "value mismatch");
        assertEq(
            sent.data, abi.encodeCall(adapter.settleInboundBridge, (encodedMessage, messageId)), "calldata mismatch"
        );
        assertEq(messageService.sendCount(), 1, "send count mismatch");
    }

    function test_requestSameChainIntentWithdrawal_revertsWhenChainAdapterMismatch() public {
        (bytes32 messageId, BaseBridgeCoordinator.Message memory messagePayload,,) =
            _queueIntent(L2_CHAIN_ID, REMOTE_ADAPTER, true);

        BaseBridgeCoordinator.BridgeMessage memory payload =
            abi.decode(messagePayload.data, (BaseBridgeCoordinator.BridgeMessage));

        address intentSender = address(uint160(uint256(payload.omnichainSender)));
        address receiver = makeAddr("same-chain-receiver-mismatch");

        vm.prank(intentSender);
        vm.expectRevert(
            abi.encodeWithSelector(
                LineaPredepositBridgeAdapter.InvalidChainAdapterKey.selector,
                keccak256(abi.encodePacked(L2_CHAIN_ID, ALT_REMOTE_ADAPTER))
            )
        );
        adapter.requestSameChainIntentWithdrawal(L2_CHAIN_ID, ALT_REMOTE_ADAPTER, messageId, receiver);
    }

    function test_requestSameChainIntentWithdrawal_revertsWhenCallerNotSender() public {
        (bytes32 messageId, BaseBridgeCoordinator.Message memory messagePayload,,) =
            _queueIntent(L2_CHAIN_ID, REMOTE_ADAPTER, true);

        BaseBridgeCoordinator.BridgeMessage memory payload =
            abi.decode(messagePayload.data, (BaseBridgeCoordinator.BridgeMessage));

        address nonSender = makeAddr("non-sender");
        address receiver = makeAddr("same-chain-receiver-non-sender");

        vm.prank(nonSender);
        vm.expectRevert(
            abi.encodeWithSelector(
                LineaPredepositBridgeAdapter.InvalidSender.selector, payload.omnichainSender, nonSender
            )
        );
        adapter.requestSameChainIntentWithdrawal(L2_CHAIN_ID, REMOTE_ADAPTER, messageId, receiver);
    }

    function test_requestSameChainIntentWithdrawal_revertsIfStateChanges() public {
        (bytes32 messageId, BaseBridgeCoordinator.Message memory messagePayload,,) =
            _queueIntent(L2_CHAIN_ID, REMOTE_ADAPTER, false);

        BaseBridgeCoordinator.BridgeMessage memory payload =
            abi.decode(messagePayload.data, (BaseBridgeCoordinator.BridgeMessage));

        vm.prank(admin);
        adapter.enableDispatch(L2_CHAIN_ID, REMOTE_ADAPTER, L2_CHAIN_ID, REMOTE_ADAPTER);

        address intentSender = address(uint160(uint256(payload.omnichainSender)));
        address receiver = makeAddr("same-chain-receiver-state-change");

        vm.prank(intentSender);
        vm.expectRevert(
            abi.encodeWithSelector(LineaPredepositBridgeAdapter.LocalWithdrawalsDisabled.selector, L2_CHAIN_ID)
        );
        adapter.requestSameChainIntentWithdrawal(L2_CHAIN_ID, REMOTE_ADAPTER, messageId, receiver);
    }

    function test_requestSameChainIntentWithdrawal_revertsWithCanonicalPairAfterAlias() public {
        (bytes32 messageId, BaseBridgeCoordinator.Message memory messagePayload,,) =
            _queueIntent(PLACEHOLDER_CHAIN_ID, PLACEHOLDER_REMOTE_ADAPTER, false);

        BaseBridgeCoordinator.BridgeMessage memory payload =
            abi.decode(messagePayload.data, (BaseBridgeCoordinator.BridgeMessage));

        vm.prank(admin);
        adapter.enableDispatch(PLACEHOLDER_CHAIN_ID, PLACEHOLDER_REMOTE_ADAPTER, L2_CHAIN_ID, REMOTE_ADAPTER);

        address intentSender = address(uint160(uint256(payload.omnichainSender)));
        address receiver = makeAddr("same-chain-receiver-alias");

        vm.prank(intentSender);
        vm.expectRevert(
            abi.encodeWithSelector(
                LineaPredepositBridgeAdapter.InvalidChainAdapterKey.selector,
                keccak256(abi.encodePacked(L2_CHAIN_ID, REMOTE_ADAPTER))
            )
        );
        adapter.requestSameChainIntentWithdrawal(L2_CHAIN_ID, REMOTE_ADAPTER, messageId, receiver);
    }
}
