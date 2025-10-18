// SPDX-License-Identifier: UNLICENSED
pragma solidity 0.8.29;

import { Test } from "forge-std/Test.sol";

import { Initializable } from "@openzeppelin/contracts-upgradeable/proxy/utils/Initializable.sol";
import { IAccessControl } from "@openzeppelin/contracts/access/IAccessControl.sol";

import { BridgeCoordinator, IBridgeCoordinator, IBridgeAdapter, IERC20 } from "../../src/bridge/BridgeCoordinator.sol";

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

        vm.startPrank(manager);
        coordinator.setLocalBridgeAdapter(bridgeType, IBridgeAdapter(localAdapter));
        coordinator.setRemoteBridgeAdapter(bridgeType, remoteChainId, remoteAdapter);
        vm.stopPrank();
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
        vm.prank(manager);
        coordinator.setLocalBridgeAdapter(bridgeType, IBridgeAdapter(address(0))); // remove local adapter

        vm.expectRevert(BridgeCoordinator.NoLocalBridgeAdapter.selector);
        coordinator.bridge(bridgeType, remoteChainId, remoteRecipient, 1, "");
    }

    function test_shouldRevert_whenNoRemoteAdapter() public {
        vm.prank(manager);
        coordinator.setRemoteBridgeAdapter(bridgeType, remoteChainId, bytes32(0)); // remove remote adapter

        vm.expectRevert(BridgeCoordinator.NoRemoteBridgeAdapter.selector);
        coordinator.bridge(bridgeType, remoteChainId, remoteRecipient, 1, "");
    }

    function test_shouldRevert_whenOnlyInboundLocalAdapter() public {
        vm.prank(manager);
        coordinator.setLocalBridgeAdapter(bridgeType, IBridgeAdapter(address(0))); // remove local adapter
        coordinator.workaround_setInboundOnlyLocalBridgeAdapter(bridgeType, localAdapter, true);

        vm.expectRevert(BridgeCoordinator.NoLocalBridgeAdapter.selector);
        coordinator.bridge(bridgeType, remoteChainId, remoteRecipient, 1, "");
    }

    function test_shouldRevert_whenOnlyInboundRemoteAdapter() public {
        vm.prank(manager);
        coordinator.setRemoteBridgeAdapter(bridgeType, remoteChainId, bytes32(0)); // remove remote adapter
        coordinator.workaround_setInboundOnlyRemoteBridgeAdapter(bridgeType, remoteChainId, remoteAdapter, true);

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
                abi.encode(
                    IBridgeCoordinator.Message(coordinator.encodeOmnichainAddress(sender), remoteRecipient, amount)
                ),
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
        emit IBridgeCoordinator.BridgedOut(bridgeType, remoteChainId, sender, remoteRecipient, amount, messageId);

        vm.prank(sender);
        coordinator.bridge(bridgeType, remoteChainId, remoteRecipient, amount, "");
    }
}

contract BridgeCoordinator_SettleInboundBridge_Test is BridgeCoordinatorTest {
    bytes messageData = abi.encode(IBridgeCoordinator.Message(remoteSender, bytes32(uint256(uint160(recipient))), 500));

    function test_shouldRevert_whenCallerNotLocalAdapter_whenCallerNotInboundAdapter() public {
        address badCaller = makeAddr("badCaller");
        coordinator.workaround_setInboundOnlyLocalBridgeAdapter(bridgeType, badCaller, false);

        vm.expectRevert(BridgeCoordinator.OnlyLocalAdapter.selector);
        vm.prank(badCaller);
        coordinator.settleInboundBridge(bridgeType, remoteChainId, remoteAdapter, messageData, messageId);
    }

    function test_shouldRevert_whenRemoteSenderNotRemoteAdapter_whenRemoteSenderNotInboundAdapter() public {
        bytes32 badRemoteAdapter = bytes32(uint256(uint160(makeAddr("badRemoteAdapter"))));
        coordinator.workaround_setInboundOnlyRemoteBridgeAdapter(bridgeType, remoteChainId, badRemoteAdapter, false);

        vm.expectRevert(BridgeCoordinator.OnlyRemoteAdapter.selector);
        vm.prank(localAdapter);
        coordinator.settleInboundBridge(bridgeType, remoteChainId, badRemoteAdapter, messageData, messageId);
    }

    function test_shouldPass_whenCallerIsInboundOnlyLocalAdapter() public {
        address inboundOnlyLocalAdapter = makeAddr("inboundOnlyLocalAdapter");
        coordinator.workaround_setInboundOnlyLocalBridgeAdapter(bridgeType, inboundOnlyLocalAdapter, true);

        vm.prank(inboundOnlyLocalAdapter);
        coordinator.settleInboundBridge(bridgeType, remoteChainId, remoteAdapter, messageData, messageId);
    }

    function test_shouldPass_whenRemoteSenderIsInboundOnlyRemoteAdapter() public {
        bytes32 inboundOnlyRemoteAdapter = bytes32(uint256(uint160(makeAddr("inboundOnlyRemoteAdapter"))));
        coordinator.workaround_setInboundOnlyRemoteBridgeAdapter(
            bridgeType, remoteChainId, inboundOnlyRemoteAdapter, true
        );

        vm.prank(localAdapter);
        coordinator.settleInboundBridge(bridgeType, remoteChainId, inboundOnlyRemoteAdapter, messageData, messageId);
    }

    function test_shouldRevert_whenRecipientIsZero() public {
        messageData = abi.encode(IBridgeCoordinator.Message(remoteSender, bytes32(0), 500));

        vm.expectRevert(BridgeCoordinator.InvalidRecipient.selector);
        vm.prank(localAdapter);
        coordinator.settleInboundBridge(bridgeType, remoteChainId, remoteAdapter, messageData, messageId);
    }

    function test_shouldRevert_whenAmountIsZero() public {
        messageData = abi.encode(IBridgeCoordinator.Message(remoteSender, remoteRecipient, 0));

        vm.expectRevert(BridgeCoordinator.InvalidAmount.selector);
        vm.prank(localAdapter);
        coordinator.settleInboundBridge(bridgeType, remoteChainId, remoteAdapter, messageData, messageId);
    }

    function testFuzz_shouldUnlockTokens(address _recipient, uint256 amount) public {
        vm.assume(_recipient != address(0));
        vm.assume(amount > 0);

        messageData = abi.encode(
            IBridgeCoordinator.Message(remoteSender, coordinator.encodeOmnichainAddress(_recipient), amount)
        );

        vm.expectCall(share, abi.encodeWithSelector(IERC20.transfer.selector, _recipient, amount));

        vm.prank(localAdapter);
        coordinator.settleInboundBridge(bridgeType, remoteChainId, remoteAdapter, messageData, messageId);
    }

    function test_shouldEmit_BridgedIn() public {
        vm.expectEmit();
        emit IBridgeCoordinator.BridgedIn(bridgeType, remoteChainId, remoteSender, recipient, 500, messageId);

        vm.prank(localAdapter);
        coordinator.settleInboundBridge(bridgeType, remoteChainId, remoteAdapter, messageData, messageId);
    }
}

contract BridgeCoordinator_SetLocalBridgeAdapter_Test is BridgeCoordinatorTest {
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
        coordinator.setLocalBridgeAdapter(bridgeType, IBridgeAdapter(newAdapter));
    }

    function testFuzz_shouldRevert_whenCoordinatorMismatch_whenAdapterNotZero(address notCoordinator) public {
        vm.assume(notCoordinator != address(coordinator));

        vm.mockCall(
            newAdapter, abi.encodeWithSelector(IBridgeAdapter.bridgeCoordinator.selector), abi.encode(notCoordinator)
        );

        vm.expectRevert(BridgeCoordinator.CoordinatorMismatch.selector);
        vm.prank(manager);
        coordinator.setLocalBridgeAdapter(bridgeType, IBridgeAdapter(newAdapter));
    }

    function testFuzz_shouldRevert_whenBridgeTypeMismatch_whenAdapterNotZero(uint16 badBridgeType) public {
        vm.assume(badBridgeType != bridgeType);

        vm.mockCall(newAdapter, abi.encodeWithSelector(IBridgeAdapter.bridgeType.selector), abi.encode(badBridgeType));

        vm.expectRevert(BridgeCoordinator.BridgeTypeMismatch.selector);
        vm.prank(manager);
        coordinator.setLocalBridgeAdapter(bridgeType, IBridgeAdapter(newAdapter));
    }

    function testFuzz_shouldSetNewAdapter_whenAdapterNotZero(uint16 _bridgeType, address _newAdapter) public {
        vm.assume(_newAdapter != address(0));
        vm.assume(_newAdapter != VM_ADDRESS);

        vm.mockCall(
            _newAdapter,
            abi.encodeWithSelector(IBridgeAdapter.bridgeCoordinator.selector),
            abi.encode(address(coordinator))
        );
        vm.mockCall(_newAdapter, abi.encodeWithSelector(IBridgeAdapter.bridgeType.selector), abi.encode(_bridgeType));

        vm.prank(manager);
        coordinator.setLocalBridgeAdapter(_bridgeType, IBridgeAdapter(_newAdapter));

        assertEq(address(coordinator.localBridgeAdapter(_bridgeType)), _newAdapter);
    }

    function test_shouldRemoveAdapter_whenAdapterZero() public {
        vm.prank(manager);
        coordinator.setLocalBridgeAdapter(bridgeType, IBridgeAdapter(address(0)));

        assertEq(address(coordinator.localBridgeAdapter(bridgeType)), address(0));
    }

    function test_shouldPushOldAdapterToInboundOnlyList() public {
        vm.prank(manager);
        coordinator.setLocalBridgeAdapter(bridgeType, IBridgeAdapter(newAdapter));

        vm.prank(manager);
        coordinator.setLocalBridgeAdapter(bridgeType, IBridgeAdapter(address(0)));

        assertTrue(coordinator.isInboundOnlyLocalBridgeAdapter(bridgeType, localAdapter));
        assertTrue(coordinator.isInboundOnlyLocalBridgeAdapter(bridgeType, newAdapter));
    }
}

contract BridgeCoordinator_SetRemoteBridgeAdapter_Test is BridgeCoordinatorTest {
    bytes32 newAdapter = bytes32(uint256(uint160(makeAddr("newAdapter"))));

    function test_shouldRevert_whenCallerNotManager() public {
        address caller = makeAddr("notManager");

        vm.expectRevert(
            abi.encodeWithSelector(IAccessControl.AccessControlUnauthorizedAccount.selector, caller, managerRole)
        );
        vm.prank(caller);
        coordinator.setRemoteBridgeAdapter(bridgeType, remoteChainId, newAdapter);
    }

    function testFuzz_shouldSetNewAdapter_whenAdapterNotZero(
        uint16 _bridgeType,
        uint256 _chainId,
        address _newAdapter
    )
        public
    {
        vm.assume(_newAdapter != address(0));
        newAdapter = bytes32(uint256(uint160(_newAdapter)));

        vm.prank(manager);
        coordinator.setRemoteBridgeAdapter(_bridgeType, _chainId, newAdapter);

        assertEq(coordinator.remoteBridgeAdapter(_bridgeType, _chainId), newAdapter);
    }

    function test_shouldRemoveAdapter_whenAdapterZero() public {
        vm.prank(manager);
        coordinator.setRemoteBridgeAdapter(bridgeType, remoteChainId, bytes32(0));

        assertEq(coordinator.remoteBridgeAdapter(bridgeType, remoteChainId), bytes32(0));
    }

    function test_shouldPushOldAdapterToInboundOnlyList() public {
        vm.prank(manager);
        coordinator.setRemoteBridgeAdapter(bridgeType, remoteChainId, newAdapter);

        vm.prank(manager);
        coordinator.setRemoteBridgeAdapter(bridgeType, remoteChainId, bytes32(0));

        assertTrue(coordinator.isInboundOnlyRemoteBridgeAdapter(bridgeType, remoteChainId, remoteAdapter));
        assertTrue(coordinator.isInboundOnlyRemoteBridgeAdapter(bridgeType, remoteChainId, newAdapter));
    }
}

contract BridgeCoordinator_RemoveInboundOnlyLocalBridgeAdapter_Test is BridgeCoordinatorTest {
    function test_shouldRevert_whenCallerNotManager() public {
        address caller = makeAddr("notManager");

        vm.expectRevert(
            abi.encodeWithSelector(IAccessControl.AccessControlUnauthorizedAccount.selector, caller, managerRole)
        );
        vm.prank(caller);
        coordinator.removeInboundOnlyLocalBridgeAdapter(bridgeType, localAdapter);
    }

    function test_shouldRemoveInboundOnlyLocalAdapter() public {
        coordinator.workaround_setInboundOnlyLocalBridgeAdapter(bridgeType, localAdapter, true);
        assertTrue(coordinator.isInboundOnlyLocalBridgeAdapter(bridgeType, localAdapter));

        vm.prank(manager);
        coordinator.removeInboundOnlyLocalBridgeAdapter(bridgeType, localAdapter);

        assertFalse(coordinator.isInboundOnlyLocalBridgeAdapter(bridgeType, localAdapter));
    }
}

contract BridgeCoordinator_RemoveInboundOnlyRemoteBridgeAdapter_Test is BridgeCoordinatorTest {
    function test_shouldRevert_whenCallerNotManager() public {
        address caller = makeAddr("notManager");

        vm.expectRevert(
            abi.encodeWithSelector(IAccessControl.AccessControlUnauthorizedAccount.selector, caller, managerRole)
        );
        vm.prank(caller);
        coordinator.removeInboundOnlyRemoteBridgeAdapter(bridgeType, remoteChainId, remoteAdapter);
    }

    function test_shouldRemoveInboundOnlyRemoteAdapter() public {
        coordinator.workaround_setInboundOnlyRemoteBridgeAdapter(bridgeType, remoteChainId, remoteAdapter, true);
        assertTrue(coordinator.isInboundOnlyRemoteBridgeAdapter(bridgeType, remoteChainId, remoteAdapter));

        vm.prank(manager);
        coordinator.removeInboundOnlyRemoteBridgeAdapter(bridgeType, remoteChainId, remoteAdapter);

        assertFalse(coordinator.isInboundOnlyRemoteBridgeAdapter(bridgeType, remoteChainId, remoteAdapter));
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
        coordinator.workaround_setInboundOnlyLocalBridgeAdapter(bridgeType, localAdapter, true);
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
        coordinator.workaround_setInboundOnlyRemoteBridgeAdapter(bridgeType, remoteChainId, remoteAdapter, true);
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
