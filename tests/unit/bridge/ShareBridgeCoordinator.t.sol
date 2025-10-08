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
        hub.settleInboundBridge(ARBITRUM_CHAIN_ID, address(this), recipient, 100e6, 1, bytes32("invalid"));
    }
}

contract ShareBridgeCoordinator_SettleInbound_RevertUnsupportedChain_Test is ShareBridgeCoordinatorTest {
    function test_receiveMessage_shouldRevert_whenChainNotSupported() public {
        vm.prank(address(defaultAdapter));
        vm.expectRevert(abi.encodeWithSelector(ShareBridgeCoordinator.ChainNotSupported.selector, ARBITRUM_CHAIN_ID));
        hub.settleInboundBridge(ARBITRUM_CHAIN_ID, address(this), recipient, 10, 1, bytes32("unsupported"));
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
        hub.settleInboundBridge(ARBITRUM_CHAIN_ID, address(this), address(0), 1, 1, bytes32("zero-recipient"));
    }

    function test_receiveMessage_shouldRevert_whenAmountZero() public {
        vm.prank(address(defaultAdapter));
        vm.expectRevert(ShareBridgeCoordinator.ZeroNotValidInput.selector);
        hub.settleInboundBridge(ARBITRUM_CHAIN_ID, address(this), recipient, 0, 1, bytes32("zero-amount"));
    }
}

contract ShareBridgeCoordinator_SettleInbound_Success_Test is ShareBridgeCoordinatorTest {
    uint256 constant BRIDGE_AMOUNT = 250e6;

    function setUp() public override {
        super.setUp();
        vm.prank(hubAdmin);
        hub.setSupportedChain(ARBITRUM_CHAIN_ID, true);
        deal(address(share), address(hub), BRIDGE_AMOUNT);
    }

    function test_receiveMessage_shouldUnlockFunds() public {
        bytes32 messageId = keccak256(
            abi.encode(address(defaultAdapter), ARBITRUM_CHAIN_ID, address(this), recipient, BRIDGE_AMOUNT, uint256(1))
        );

        vm.expectEmit();
        emit ShareBridgeCoordinator.BridgeReceived(ARBITRUM_CHAIN_ID, recipient, BRIDGE_AMOUNT, messageId);

        vm.prank(address(defaultAdapter));
        hub.settleInboundBridge(ARBITRUM_CHAIN_ID, address(this), recipient, BRIDGE_AMOUNT, 1, messageId);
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
        hub.settleInboundBridge(ARBITRUM_CHAIN_ID, address(this), recipient, BRIDGE_AMOUNT, 7, messageId);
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
        hub.settleInboundBridge(ARBITRUM_CHAIN_ID, address(this), recipient, BRIDGE_AMOUNT, 8, messageId);
        assertEq(share.balanceOf(recipient), BRIDGE_AMOUNT);
        assertEq(share.balanceOf(address(hub)), 0);
    }
}
