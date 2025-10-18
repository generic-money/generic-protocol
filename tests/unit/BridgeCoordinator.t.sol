// SPDX-License-Identifier: UNLICENSED
pragma solidity 0.8.29;

import { Test } from "forge-std/Test.sol";

import { Initializable } from "@openzeppelin/contracts-upgradeable/proxy/utils/Initializable.sol";
import { IAccessControl } from "@openzeppelin/contracts/access/IAccessControl.sol";

import { BridgeCoordinator, IBridgeAdapter, IERC20 } from "../../src/bridge/BridgeCoordinator.sol";

import { BridgeCoordinatorHarness } from "../harness/BridgeCoordinatorHarness.sol";

abstract contract BridgeCoordinatorTest is Test {
    BridgeCoordinatorHarness coordinator;

    address share = makeAddr("share");
    address admin = makeAddr("admin");
    address manager = makeAddr("manager");
    bytes32 managerRole;
    address emergency = makeAddr("emergency");
    bytes32 emergencyRole;
    address sender = makeAddr("sender");
    bytes32 remoteSender = bytes32(uint256(uint160(makeAddr("remoteSender"))));
    address recipient = makeAddr("recipient");
    bytes32 remoteRecipient = bytes32(uint256(uint160(makeAddr("remoteRecipient"))));
    bytes32 messageId = keccak256("messageId");

    uint16 bridgeType = 7;
    uint256 remoteChainId = 42;
    address localAdapter = makeAddr("localAdapter");
    bytes32 remoteAdapter = bytes32(uint256(uint160(makeAddr("remoteAdapter"))));

    function _resetInitializableStorageSlot() internal {
        // reset the Initializable storage slot to allow usage of deployed instance in tests
        vm.store(address(coordinator), coordinator.exposed_initializableStorageSlot(), bytes32(0));
    }

    function setUp() public virtual {
        coordinator = new BridgeCoordinatorHarness();
        _resetInitializableStorageSlot();
        coordinator.initialize(share, admin);

        managerRole = coordinator.MANAGER_ROLE();
        vm.prank(admin);
        coordinator.grantRole(managerRole, manager);

        emergencyRole = coordinator.EMERGENCY_ROLE();
        vm.prank(admin);
        coordinator.grantRole(emergencyRole, emergency);

        vm.mockCall(
            localAdapter,
            abi.encodeWithSelector(IBridgeAdapter.bridgeCoordinator.selector),
            abi.encode(address(coordinator))
        );
        vm.mockCall(localAdapter, abi.encodeWithSelector(IBridgeAdapter.bridgeType.selector), abi.encode(bridgeType));
        vm.mockCall(localAdapter, abi.encodeWithSelector(IBridgeAdapter.estimateBridgeFee.selector), abi.encode(0));
        vm.mockCall(localAdapter, abi.encodeWithSelector(IBridgeAdapter.bridge.selector), abi.encode(messageId));

        vm.mockCall(share, abi.encodeWithSelector(IERC20.transfer.selector), abi.encode(true));
        vm.mockCall(share, abi.encodeWithSelector(IERC20.transferFrom.selector), abi.encode(true));

        coordinator.workaround_setOutboundLocalBridgeAdapter(bridgeType, localAdapter);
        coordinator.workaround_setOutboundRemoteBridgeAdapter(bridgeType, remoteChainId, remoteAdapter);
    }
}

contract BridgeCoordinator_Constructor_Test is BridgeCoordinatorTest {
    function test_shouldDisableInitializers() public {
        coordinator = new BridgeCoordinatorHarness();
        bytes32 initializableSlotValue = vm.load(address(coordinator), coordinator.exposed_initializableStorageSlot());
        assertEq(uint64(uint256(initializableSlotValue)), type(uint64).max);
    }
}

contract BridgeCoordinator_Initialize_Test is BridgeCoordinatorTest {
    function setUp() public override {
        coordinator = new BridgeCoordinatorHarness();
        _resetInitializableStorageSlot();
    }

    function testFuzz_shouldSetShareTokenAndAdmin(address _share, address _admin) public {
        vm.assume(_share != address(0));
        vm.assume(_admin != address(0));

        coordinator.initialize(_share, _admin);

        assertEq(coordinator.shareToken(), _share);
        assertTrue(coordinator.hasRole(coordinator.DEFAULT_ADMIN_ROLE(), _admin));
    }

    function test_shouldRevertIfZeroShareToken() public {
        vm.expectRevert(BridgeCoordinator.ZeroShareToken.selector);
        coordinator.initialize(address(0), admin);
    }

    function test_shouldRevertIfZeroAdmin() public {
        vm.expectRevert(BridgeCoordinator.ZeroAdmin.selector);
        coordinator.initialize(share, address(0));
    }

    function test_shouldRevertIfAlreadyInitialized() public {
        coordinator.initialize(share, admin);

        vm.expectRevert(Initializable.InvalidInitialization.selector);
        coordinator.initialize(share, admin);
    }
}

contract BridgeCoordinator_Bridge_Test is BridgeCoordinatorTest {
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
        vm.expectRevert(BridgeCoordinator.InvalidRemoteRecipient.selector);
        coordinator.bridge(bridgeType, remoteChainId, bytes32(0), 1, "");
    }

    function test_shouldRevert_whenAmountIsZero() public {
        vm.expectRevert(BridgeCoordinator.InvalidAmount.selector);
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

        vm.mockCall(
            localAdapter, abi.encodeWithSelector(IBridgeAdapter.estimateBridgeFee.selector), abi.encode(1 ether)
        );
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

    function testFuzz_shouldEmit_BridgedOut(uint256 amount) public {
        vm.assume(amount > 0);

        vm.expectEmit();
        emit BridgeCoordinator.BridgedOut(bridgeType, remoteChainId, sender, remoteRecipient, amount, messageId);

        vm.prank(sender);
        coordinator.bridge(bridgeType, remoteChainId, remoteRecipient, amount, "");
    }
}

contract BridgeCoordinator_Rollback_Test is BridgeCoordinatorTest {
    bytes32 originalRemoteSender = keccak256("originalRemoteSender");
    bytes32 originalOmnichainRecipient = keccak256("originalOmnichainRecipient");
    uint256 originalAmount = 1000 ether;
    bytes32 originalMessageId = keccak256("originalMessageId");
    bytes32 failedMessagesHash;

    function setUp() public override {
        super.setUp();

        failedMessagesHash = keccak256(
            abi.encode(
                remoteChainId,
                coordinator.encodeBridgeMessage(originalRemoteSender, originalOmnichainRecipient, originalAmount)
            )
        );
        coordinator.workaround_setFailedMessageExecution(originalMessageId, failedMessagesHash);
    }

    function test_shouldRevert_whenNoLocalAdapter() public {
        coordinator.workaround_setOutboundLocalBridgeAdapter(bridgeType, address(0)); // remove local adapter

        vm.expectRevert(BridgeCoordinator.NoLocalBridgeAdapter.selector);
        coordinator.rollback(
            bridgeType,
            remoteChainId,
            originalRemoteSender,
            originalOmnichainRecipient,
            originalAmount,
            originalMessageId,
            ""
        );
    }

    function test_shouldRevert_whenNoRemoteAdapter() public {
        // remove remote adapter
        coordinator.workaround_setOutboundRemoteBridgeAdapter(bridgeType, remoteChainId, bytes32(0));

        vm.expectRevert(BridgeCoordinator.NoRemoteBridgeAdapter.selector);
        coordinator.rollback(
            bridgeType,
            remoteChainId,
            originalRemoteSender,
            originalOmnichainRecipient,
            originalAmount,
            originalMessageId,
            ""
        );
    }

    function test_shouldRevert_whenOnlyInboundLocalAdapter() public {
        coordinator.workaround_setOutboundLocalBridgeAdapter(bridgeType, address(0)); // remove local adapter
        coordinator.workaround_setIsInboundOnlyLocalBridgeAdapter(bridgeType, localAdapter, true);

        vm.expectRevert(BridgeCoordinator.NoLocalBridgeAdapter.selector);
        coordinator.rollback(
            bridgeType,
            remoteChainId,
            originalRemoteSender,
            originalOmnichainRecipient,
            originalAmount,
            originalMessageId,
            ""
        );
    }

    function test_shouldRevert_whenOnlyInboundRemoteAdapter() public {
        // remove remote adapter
        coordinator.workaround_setOutboundRemoteBridgeAdapter(bridgeType, remoteChainId, bytes32(0));
        coordinator.workaround_setIsInboundOnlyRemoteBridgeAdapter(bridgeType, remoteChainId, remoteAdapter, true);

        vm.expectRevert(BridgeCoordinator.NoRemoteBridgeAdapter.selector);
        coordinator.rollback(
            bridgeType,
            remoteChainId,
            originalRemoteSender,
            originalOmnichainRecipient,
            originalAmount,
            originalMessageId,
            ""
        );
    }

    function test_shouldRevert_whenNoFailedMessageExecution() public {
        bytes32 badMessageId = keccak256("badMessageId");

        vm.expectRevert(BridgeCoordinator.NoFailedMessageExecution.selector);
        coordinator.rollback(
            bridgeType,
            remoteChainId,
            originalRemoteSender,
            originalOmnichainRecipient,
            originalAmount,
            badMessageId,
            ""
        );
    }

    function test_shouldRevert_whenIncorrectFailedMessageData() public {
        // Register remote adapter for different chain ID so that the rollback does not revert on missing adapter
        coordinator.workaround_setOutboundRemoteBridgeAdapter(bridgeType, remoteChainId + 1, remoteAdapter);

        vm.expectRevert(BridgeCoordinator.InvalidMessageData.selector);
        coordinator.rollback(
            bridgeType,
            remoteChainId + 1,
            originalRemoteSender,
            originalOmnichainRecipient,
            originalAmount,
            originalMessageId,
            ""
        );

        vm.expectRevert(BridgeCoordinator.InvalidMessageData.selector);
        coordinator.rollback(
            bridgeType,
            remoteChainId,
            originalRemoteSender << 1,
            originalOmnichainRecipient,
            originalAmount,
            originalMessageId,
            ""
        );

        vm.expectRevert(BridgeCoordinator.InvalidMessageData.selector);
        coordinator.rollback(
            bridgeType,
            remoteChainId,
            originalRemoteSender,
            originalOmnichainRecipient << 1,
            originalAmount,
            originalMessageId,
            ""
        );

        vm.expectRevert(BridgeCoordinator.InvalidMessageData.selector);
        coordinator.rollback(
            bridgeType,
            remoteChainId,
            originalRemoteSender,
            originalOmnichainRecipient,
            originalAmount + 1,
            originalMessageId,
            ""
        );
    }

    function test_shouldDeleteFailedMessageHash() public {
        assertEq(coordinator.failedMessageExecutions(originalMessageId), failedMessagesHash);

        coordinator.rollback(
            bridgeType,
            remoteChainId,
            originalRemoteSender,
            originalOmnichainRecipient,
            originalAmount,
            originalMessageId,
            ""
        );

        assertEq(coordinator.failedMessageExecutions(originalMessageId), bytes32(0));
    }

    function testFuzz_shouldBridgeRollbackMessage(uint256 fee, bytes memory bridgeParams) public {
        fee = bound(fee, 0, 10 ether);
        deal(address(this), fee);

        vm.expectCall(
            localAdapter,
            fee,
            abi.encodeWithSelector(
                IBridgeAdapter.bridge.selector,
                remoteChainId,
                remoteAdapter,
                coordinator.encodeRollbackMessage(
                    originalMessageId, originalRemoteSender, originalAmount
                ),
                bridgeParams
            )
        );

        coordinator.rollback{ value: fee }(
            bridgeType,
            remoteChainId,
            originalRemoteSender,
            originalOmnichainRecipient,
            originalAmount,
            originalMessageId,
            bridgeParams
        );
    }

    function test_shouldEmit_RollbackedOut() public {
        vm.expectEmit();
        emit BridgeCoordinator.RollbackedOut(
            bridgeType,
            remoteChainId,
            originalRemoteSender,
            originalAmount,
            originalMessageId,
            messageId
        );

        coordinator.rollback(
            bridgeType,
            remoteChainId,
            originalRemoteSender,
            originalOmnichainRecipient,
            originalAmount,
            originalMessageId,
            ""
        );
    }

    function test_shouldReturnMessageId() public {
        bytes32 returnedMessageId = coordinator.rollback(
            bridgeType,
            remoteChainId,
            originalRemoteSender,
            originalOmnichainRecipient,
            originalAmount,
            originalMessageId,
            ""
        );

        assertEq(returnedMessageId, messageId);
    }
}

abstract contract BridgeCoordinator_SettleInboundBridge_Test is BridgeCoordinatorTest {
    bytes messageData;

    function test_shouldRevert_whenCallerNotLocalAdapter_whenCallerNotInboundAdapter() public {
        address badCaller = makeAddr("badCaller");
        coordinator.workaround_setIsInboundOnlyLocalBridgeAdapter(bridgeType, badCaller, false);

        vm.expectRevert(BridgeCoordinator.OnlyLocalAdapter.selector);
        vm.prank(badCaller);
        coordinator.settleInboundBridge(bridgeType, remoteChainId, remoteAdapter, messageData, messageId);
    }

    function test_shouldRevert_whenRemoteSenderNotRemoteAdapter_whenRemoteSenderNotInboundAdapter() public {
        bytes32 badRemoteAdapter = bytes32(uint256(uint160(makeAddr("badRemoteAdapter"))));
        coordinator.workaround_setIsInboundOnlyRemoteBridgeAdapter(bridgeType, remoteChainId, badRemoteAdapter, false);

        vm.expectRevert(BridgeCoordinator.OnlyRemoteAdapter.selector);
        vm.prank(localAdapter);
        coordinator.settleInboundBridge(bridgeType, remoteChainId, badRemoteAdapter, messageData, messageId);
    }

    function test_shouldPass_whenCallerIsInboundOnlyLocalAdapter() public {
        address inboundOnlyLocalAdapter = makeAddr("inboundOnlyLocalAdapter");
        coordinator.workaround_setIsInboundOnlyLocalBridgeAdapter(bridgeType, inboundOnlyLocalAdapter, true);

        vm.prank(inboundOnlyLocalAdapter);
        coordinator.settleInboundBridge(bridgeType, remoteChainId, remoteAdapter, messageData, messageId);
    }

    function test_shouldPass_whenRemoteSenderIsInboundOnlyRemoteAdapter() public {
        bytes32 inboundOnlyRemoteAdapter = bytes32(uint256(uint160(makeAddr("inboundOnlyRemoteAdapter"))));
        coordinator.workaround_setIsInboundOnlyRemoteBridgeAdapter(
            bridgeType, remoteChainId, inboundOnlyRemoteAdapter, true
        );

        vm.prank(localAdapter);
        coordinator.settleInboundBridge(bridgeType, remoteChainId, inboundOnlyRemoteAdapter, messageData, messageId);
    }
}

contract BridgeCoordinator_SettleInboundBridge_BridgeMessage_Test is BridgeCoordinator_SettleInboundBridge_Test {
    function setUp() public override {
        super.setUp();

        messageData = coordinator.encodeBridgeMessage(remoteSender, bytes32(uint256(uint160(recipient))), 500);
    }

    function test_shouldStoreFailedMessage_whenRecipientIsZero() public {
        messageData = coordinator.encodeBridgeMessage(remoteSender, bytes32(0), 500);

        vm.expectEmit();
        emit BridgeCoordinator.MessageExecutionFailed(messageId);

        vm.prank(localAdapter);
        coordinator.settleInboundBridge(bridgeType, remoteChainId, remoteAdapter, messageData, messageId);

        bytes32 failedMessageHash = keccak256(abi.encode(remoteChainId, messageData));
        assertEq(coordinator.failedMessageExecutions(messageId), failedMessageHash);
    }

    function test_shouldStoreFailedMessage_whenAmountIsZero() public {
        messageData = coordinator.encodeBridgeMessage(remoteSender, remoteRecipient, 0);

        vm.expectEmit();
        emit BridgeCoordinator.MessageExecutionFailed(messageId);

        vm.prank(localAdapter);
        coordinator.settleInboundBridge(bridgeType, remoteChainId, remoteAdapter, messageData, messageId);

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
        coordinator.settleInboundBridge(bridgeType, remoteChainId, remoteAdapter, messageData, messageId);
    }

    function test_shouldEmit_BridgedIn() public {
        vm.expectEmit();
        emit BridgeCoordinator.BridgedIn(bridgeType, remoteChainId, remoteSender, recipient, 500, messageId);

        vm.prank(localAdapter);
        coordinator.settleInboundBridge(bridgeType, remoteChainId, remoteAdapter, messageData, messageId);
    }
}

contract BridgeCoordinator_SettleInboundBridge_RollbackMessage_Test is BridgeCoordinator_SettleInboundBridge_Test {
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
        coordinator.settleInboundBridge(bridgeType, remoteChainId, remoteAdapter, messageData, messageId);

        bytes32 failedMessageHash = keccak256(abi.encode(remoteChainId, messageData));
        assertEq(coordinator.failedMessageExecutions(messageId), failedMessageHash);
    }

    function test_shouldStoreFailedMessage_whenAmountIsZero() public {
        messageData = coordinator.encodeRollbackMessage(originalMessageId, remoteRecipient, 0);

        vm.expectEmit();
        emit BridgeCoordinator.MessageExecutionFailed(messageId);

        vm.prank(localAdapter);
        coordinator.settleInboundBridge(bridgeType, remoteChainId, remoteAdapter, messageData, messageId);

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
        coordinator.settleInboundBridge(bridgeType, remoteChainId, remoteAdapter, messageData, messageId);
    }

    function test_shouldEmit_RollbackedIn() public {
        vm.expectEmit();
        emit BridgeCoordinator.RollbackedIn(bridgeType, remoteChainId, recipient, 500, originalMessageId, messageId);

        vm.prank(localAdapter);
        coordinator.settleInboundBridge(bridgeType, remoteChainId, remoteAdapter, messageData, messageId);
    }
}

contract BridgeCoordinator_SetIsInboundOnlyLocalBridgeAdapter_Test is BridgeCoordinatorTest {
    address newAdapter = makeAddr("newAdapter");

    function setUp() public override {
        super.setUp();

        vm.mockCall(
            newAdapter,
            abi.encodeWithSelector(IBridgeAdapter.bridgeCoordinator.selector),
            abi.encode(address(coordinator))
        );
        vm.mockCall(newAdapter, abi.encodeWithSelector(IBridgeAdapter.bridgeType.selector), abi.encode(bridgeType));
    }

    function test_shouldRevert_whenCallerNotManager() public {
        address caller = makeAddr("notManager");

        vm.expectRevert(
            abi.encodeWithSelector(IAccessControl.AccessControlUnauthorizedAccount.selector, caller, managerRole)
        );
        vm.prank(caller);
        coordinator.setIsInboundOnlyLocalBridgeAdapter(bridgeType, IBridgeAdapter(newAdapter), true);
    }

    function testFuzz_shouldRevert_whenCoordinatorMismatch_whenAdding(address notCoordinator) public {
        vm.assume(notCoordinator != address(coordinator));

        vm.mockCall(
            newAdapter, abi.encodeWithSelector(IBridgeAdapter.bridgeCoordinator.selector), abi.encode(notCoordinator)
        );

        vm.expectRevert(BridgeCoordinator.CoordinatorMismatch.selector);
        vm.prank(manager);
        coordinator.setIsInboundOnlyLocalBridgeAdapter(bridgeType, IBridgeAdapter(newAdapter), true);
    }

    function testFuzz_shouldRevert_whenBridgeTypeMismatch_whenAdding(uint16 badBridgeType) public {
        vm.assume(badBridgeType != bridgeType);

        vm.mockCall(newAdapter, abi.encodeWithSelector(IBridgeAdapter.bridgeType.selector), abi.encode(badBridgeType));

        vm.expectRevert(BridgeCoordinator.BridgeTypeMismatch.selector);
        vm.prank(manager);
        coordinator.setIsInboundOnlyLocalBridgeAdapter(bridgeType, IBridgeAdapter(newAdapter), true);
    }

    function testFuzz_shouldSetNewAdapter(uint16 _bridgeType, address _newAdapter) public {
        vm.assume(_newAdapter != address(0));
        vm.assume(_newAdapter != VM_ADDRESS);

        vm.mockCall(
            _newAdapter,
            abi.encodeWithSelector(IBridgeAdapter.bridgeCoordinator.selector),
            abi.encode(address(coordinator))
        );
        vm.mockCall(_newAdapter, abi.encodeWithSelector(IBridgeAdapter.bridgeType.selector), abi.encode(_bridgeType));

        vm.prank(manager);
        coordinator.setIsInboundOnlyLocalBridgeAdapter(_bridgeType, IBridgeAdapter(_newAdapter), true);

        assertTrue(coordinator.isInboundOnlyLocalBridgeAdapter(_bridgeType, _newAdapter));

        vm.prank(manager);
        coordinator.setIsInboundOnlyLocalBridgeAdapter(_bridgeType, IBridgeAdapter(_newAdapter), false);

        assertFalse(coordinator.isInboundOnlyLocalBridgeAdapter(_bridgeType, _newAdapter));
    }
}

contract BridgeCoordinator_SetIsInboundOnlyRemoteBridgeAdapter_Test is BridgeCoordinatorTest {
    bytes32 newAdapter = bytes32(uint256(uint160(makeAddr("newAdapter"))));

    function test_shouldRevert_whenCallerNotManager() public {
        address caller = makeAddr("notManager");

        vm.expectRevert(
            abi.encodeWithSelector(IAccessControl.AccessControlUnauthorizedAccount.selector, caller, managerRole)
        );
        vm.prank(caller);
        coordinator.setIsInboundOnlyRemoteBridgeAdapter(bridgeType, remoteChainId, newAdapter, true);
    }

    function testFuzz_shouldSetNewAdapter_whenAdding(
        uint16 _bridgeType,
        uint256 _chainId,
        address _newAdapter
    )
        public
    {
        vm.assume(_newAdapter != address(0));
        newAdapter = bytes32(uint256(uint160(_newAdapter)));

        vm.prank(manager);
        coordinator.setIsInboundOnlyRemoteBridgeAdapter(_bridgeType, _chainId, newAdapter, true);

        assertTrue(coordinator.isInboundOnlyRemoteBridgeAdapter(_bridgeType, _chainId, newAdapter));

        vm.prank(manager);
        coordinator.setIsInboundOnlyRemoteBridgeAdapter(_bridgeType, _chainId, newAdapter, false);

        assertFalse(coordinator.isInboundOnlyRemoteBridgeAdapter(_bridgeType, _chainId, newAdapter));
    }
}

contract BridgeCoordinator_SwapOutboundLocalBridgeAdapter_Test is BridgeCoordinatorTest {
    address newAdapter = makeAddr("newAdapter");

    function setUp() public override {
        super.setUp();

        coordinator.workaround_setIsInboundOnlyLocalBridgeAdapter(bridgeType, newAdapter, true);
    }

    function test_shouldRevert_whenCallerNotManager() public {
        address caller = makeAddr("notManager");

        vm.expectRevert(
            abi.encodeWithSelector(IAccessControl.AccessControlUnauthorizedAccount.selector, caller, managerRole)
        );
        vm.prank(caller);
        coordinator.swapOutboundLocalBridgeAdapter(bridgeType, IBridgeAdapter(newAdapter));
    }

    function test_shouldRevert_whenAdapterNotInInboundList() public {
        coordinator.workaround_setIsInboundOnlyLocalBridgeAdapter(bridgeType, newAdapter, false);

        vm.expectRevert(BridgeCoordinator.AdapterNotInInboundList.selector);
        vm.prank(manager);
        coordinator.swapOutboundLocalBridgeAdapter(bridgeType, IBridgeAdapter(newAdapter));
    }

    function test_shouldSwapAdapters() public {
        assertEq(address(coordinator.localBridgeAdapter(bridgeType)), localAdapter);
        assertFalse(coordinator.isInboundOnlyLocalBridgeAdapter(bridgeType, localAdapter));
        assertTrue(coordinator.isInboundOnlyLocalBridgeAdapter(bridgeType, newAdapter));

        vm.prank(manager);
        coordinator.swapOutboundLocalBridgeAdapter(bridgeType, IBridgeAdapter(newAdapter));

        assertEq(address(coordinator.localBridgeAdapter(bridgeType)), newAdapter);
        assertTrue(coordinator.isInboundOnlyLocalBridgeAdapter(bridgeType, localAdapter));
        assertFalse(coordinator.isInboundOnlyLocalBridgeAdapter(bridgeType, newAdapter));
    }

    function test_shouldRemoveAdapter() public {
        assertEq(address(coordinator.localBridgeAdapter(bridgeType)), localAdapter);
        assertFalse(coordinator.isInboundOnlyLocalBridgeAdapter(bridgeType, localAdapter));

        vm.prank(manager);
        coordinator.swapOutboundLocalBridgeAdapter(bridgeType, IBridgeAdapter(address(0)));

        assertEq(address(coordinator.localBridgeAdapter(bridgeType)), address(0));
        assertTrue(coordinator.isInboundOnlyLocalBridgeAdapter(bridgeType, localAdapter));
    }
}

contract BridgeCoordinator_SwapOutboundRemoteBridgeAdapter_Test is BridgeCoordinatorTest {
    bytes32 newAdapter = bytes32(uint256(uint160(makeAddr("newAdapter"))));

    function setUp() public override {
        super.setUp();

        coordinator.workaround_setIsInboundOnlyRemoteBridgeAdapter(bridgeType, remoteChainId, newAdapter, true);
    }

    function test_shouldRevert_whenCallerNotManager() public {
        address caller = makeAddr("notManager");

        vm.expectRevert(
            abi.encodeWithSelector(IAccessControl.AccessControlUnauthorizedAccount.selector, caller, managerRole)
        );
        vm.prank(caller);
        coordinator.swapOutboundRemoteBridgeAdapter(bridgeType, remoteChainId, newAdapter);
    }

    function test_shouldRevert_whenAdapterNotInInboundList() public {
        coordinator.workaround_setIsInboundOnlyRemoteBridgeAdapter(bridgeType, remoteChainId, newAdapter, false);

        vm.expectRevert(BridgeCoordinator.AdapterNotInInboundList.selector);
        vm.prank(manager);
        coordinator.swapOutboundRemoteBridgeAdapter(bridgeType, remoteChainId, newAdapter);
    }

    function test_shouldSwapAdapters() public {
        assertEq(coordinator.remoteBridgeAdapter(bridgeType, remoteChainId), remoteAdapter);
        assertFalse(coordinator.isInboundOnlyRemoteBridgeAdapter(bridgeType, remoteChainId, remoteAdapter));
        assertTrue(coordinator.isInboundOnlyRemoteBridgeAdapter(bridgeType, remoteChainId, newAdapter));

        vm.prank(manager);
        coordinator.swapOutboundRemoteBridgeAdapter(bridgeType, remoteChainId, newAdapter);

        assertEq(coordinator.remoteBridgeAdapter(bridgeType, remoteChainId), newAdapter);
        assertTrue(coordinator.isInboundOnlyRemoteBridgeAdapter(bridgeType, remoteChainId, remoteAdapter));
        assertFalse(coordinator.isInboundOnlyRemoteBridgeAdapter(bridgeType, remoteChainId, newAdapter));
    }

    function test_shouldRemoveAdapter() public {
        assertEq(coordinator.remoteBridgeAdapter(bridgeType, remoteChainId), remoteAdapter);
        assertFalse(coordinator.isInboundOnlyRemoteBridgeAdapter(bridgeType, remoteChainId, remoteAdapter));

        vm.prank(manager);
        coordinator.swapOutboundRemoteBridgeAdapter(bridgeType, remoteChainId, bytes32(0));

        assertEq(coordinator.remoteBridgeAdapter(bridgeType, remoteChainId), bytes32(0));
        assertTrue(coordinator.isInboundOnlyRemoteBridgeAdapter(bridgeType, remoteChainId, remoteAdapter));
    }
}

contract BridgeCoordinator_ForceRemoveLocalBridgeAdapter_Test is BridgeCoordinatorTest {
    function test_shouldRevert_whenCallerNotEmergencyRole() public {
        address caller = makeAddr("notEmergency");

        vm.expectRevert(
            abi.encodeWithSelector(IAccessControl.AccessControlUnauthorizedAccount.selector, caller, emergencyRole)
        );
        vm.prank(caller);
        coordinator.forceRemoveLocalBridgeAdapter(bridgeType);
    }

    function test_shouldRemoveLocalAdapter() public {
        assertEq(address(coordinator.localBridgeAdapter(bridgeType)), localAdapter);

        vm.prank(emergency);
        coordinator.forceRemoveLocalBridgeAdapter(bridgeType);

        assertEq(address(coordinator.localBridgeAdapter(bridgeType)), address(0));
    }
}

contract BridgeCoordinator_ForceRemoveRemoteBridgeAdapter_Test is BridgeCoordinatorTest {
    function test_shouldRevert_whenCallerNotEmergencyRole() public {
        address caller = makeAddr("notEmergency");

        vm.expectRevert(
            abi.encodeWithSelector(IAccessControl.AccessControlUnauthorizedAccount.selector, caller, emergencyRole)
        );
        vm.prank(caller);
        coordinator.forceRemoveRemoteBridgeAdapter(bridgeType, remoteChainId);
    }

    function test_shouldRemoveRemoteAdapter() public {
        assertEq(coordinator.remoteBridgeAdapter(bridgeType, remoteChainId), remoteAdapter);

        vm.prank(emergency);
        coordinator.forceRemoveRemoteBridgeAdapter(bridgeType, remoteChainId);

        assertEq(coordinator.remoteBridgeAdapter(bridgeType, remoteChainId), bytes32(0));
    }
}

contract BridgeCoordinator_ForceRemoveInboundOnlyLocalBridgeAdapter_Test is BridgeCoordinatorTest {
    function test_shouldRevert_whenCallerNotEmergencyRole() public {
        address caller = makeAddr("notEmergency");

        vm.expectRevert(
            abi.encodeWithSelector(IAccessControl.AccessControlUnauthorizedAccount.selector, caller, emergencyRole)
        );
        vm.prank(caller);
        coordinator.forceRemoveInboundOnlyLocalBridgeAdapter(bridgeType, localAdapter);
    }

    function test_shouldRemoveInboundOnlyLocalAdapter() public {
        coordinator.workaround_setIsInboundOnlyLocalBridgeAdapter(bridgeType, localAdapter, true);
        assertTrue(coordinator.isInboundOnlyLocalBridgeAdapter(bridgeType, localAdapter));

        vm.prank(emergency);
        coordinator.forceRemoveInboundOnlyLocalBridgeAdapter(bridgeType, localAdapter);

        assertFalse(coordinator.isInboundOnlyLocalBridgeAdapter(bridgeType, localAdapter));
    }
}

contract BridgeCoordinator_ForceRemoveInboundOnlyRemoteBridgeAdapter_Test is BridgeCoordinatorTest {
    function test_shouldRevert_whenCallerNotEmergencyRole() public {
        address caller = makeAddr("notEmergency");

        vm.expectRevert(
            abi.encodeWithSelector(IAccessControl.AccessControlUnauthorizedAccount.selector, caller, emergencyRole)
        );
        vm.prank(caller);
        coordinator.forceRemoveInboundOnlyRemoteBridgeAdapter(bridgeType, remoteChainId, remoteAdapter);
    }

    function test_shouldRemoveInboundOnlyRemoteAdapter() public {
        coordinator.workaround_setIsInboundOnlyRemoteBridgeAdapter(bridgeType, remoteChainId, remoteAdapter, true);
        assertTrue(coordinator.isInboundOnlyRemoteBridgeAdapter(bridgeType, remoteChainId, remoteAdapter));

        vm.prank(emergency);
        coordinator.forceRemoveInboundOnlyRemoteBridgeAdapter(bridgeType, remoteChainId, remoteAdapter);

        assertFalse(coordinator.isInboundOnlyRemoteBridgeAdapter(bridgeType, remoteChainId, remoteAdapter));
    }
}

contract BridgeCoordinator_SupportsBridgeTypeFor_Test is BridgeCoordinatorTest {
    function test_shouldReturnTrue_whenLocalAndRemoteAdaptersSet() public view {
        assertTrue(coordinator.supportsBridgeTypeFor(bridgeType, remoteChainId));
    }

    function test_shouldReturnFalse_whenLocalAdapterNotSet() public view {
        assertFalse(coordinator.supportsBridgeTypeFor(bridgeType + 1, remoteChainId));
    }

    function test_shouldReturnFalse_whenRemoteAdapterNotSet() public view {
        assertFalse(coordinator.supportsBridgeTypeFor(bridgeType, remoteChainId + 1));
    }
}

contract BridgeCoordinator_EncodeDecodeOmnichainAddress_Test is BridgeCoordinatorTest {
    function testFuzz_shouldReturnEncodedAddress(address addr) public view {
        bytes32 oAddr = coordinator.encodeOmnichainAddress(addr);

        assertEq(oAddr, bytes32(uint256(uint160(addr))));
    }

    function testFuzz_shouldReturnDecodedAddress(bytes32 oAddr) public view {
        address addr = coordinator.decodeOmnichainAddress(oAddr);

        assertEq(addr, address(uint160(uint256(oAddr))));
    }

    function testFuzz_shouldReturnSameAddress_whenEncodeThenDecode(address addr) public view {
        bytes32 oAddr = coordinator.encodeOmnichainAddress(addr);
        address decodedAddr = coordinator.decodeOmnichainAddress(oAddr);

        assertEq(decodedAddr, addr);
    }
}
