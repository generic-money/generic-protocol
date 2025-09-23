// SPDX-License-Identifier: UNLICENSED
pragma solidity 0.8.29;

import {Test} from "forge-std/Test.sol";

import {USDMBridgeHub} from "../../../src/bridge/USDMBridgeHub.sol";
import {IBridgeAdapter} from "../../../src/interfaces/IBridgeAdapter.sol";

import {MockERC20} from "../../helper/MockERC20.sol";

contract MockBridgeAdapter is IBridgeAdapter {
    address private _hub;
    uint256 public quotedFee;
    bool public shouldRevert;

    constructor(address hub_, uint256 fee) {
        _hub = hub_;
        quotedFee = fee;
    }

    function updateBridgeHub(address hub_) external {
        _hub = hub_;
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
    ) external payable override returns (bytes32 messageId) {
        if (shouldRevert) revert("MockBridgeAdapter: revert");
        messageId = keccak256(
            abi.encode(
                destChainId,
                recipient,
                amount,
                adapterParams,
                block.number
            )
        );
    }

    function estimateBridgeFee(
        uint256 destChainId,
        uint256 amount,
        bytes calldata adapterParams
    ) external view override returns (uint256 nativeFee) {
        destChainId;
        amount;
        adapterParams;
        return quotedFee;
    }

    function adapterType() external pure override returns (string memory) {
        return "MOCK";
    }

    function bridgeHub() external view override returns (address) {
        return _hub;
    }
}

abstract contract USDMBridgeHubTest is Test {
    USDMBridgeHub hub;
    MockERC20 usdm;
    MockBridgeAdapter defaultAdapter;
    MockBridgeAdapter secondaryAdapter;

    address user = makeAddr("user");
    address recipient = makeAddr("recipient");
    uint256 constant ARBITRUM_CHAIN_ID = 42161;

    function setUp() public virtual {
        usdm = new MockERC20(6);
        defaultAdapter = new MockBridgeAdapter(address(0), 0.01 ether);
        secondaryAdapter = new MockBridgeAdapter(address(0), 0.02 ether);

        hub = new USDMBridgeHub(address(usdm), defaultAdapter);

        defaultAdapter.updateBridgeHub(address(hub));
        secondaryAdapter.updateBridgeHub(address(hub));

        deal(address(usdm), user, 1_000e6);
        vm.prank(user);
        usdm.approve(address(hub), type(uint256).max);
    }
}

contract USDMBridgeHub_Bridge_RevertUnsupportedChain_Test is USDMBridgeHubTest {
    function test_bridge_shouldRevert_whenChainNotSupported() public {
        vm.startPrank(user);
        vm.expectRevert(
            abi.encodeWithSelector(
                USDMBridgeHub.ChainNotSupported.selector,
                ARBITRUM_CHAIN_ID
            )
        );
        hub.bridge(ARBITRUM_CHAIN_ID, recipient, 100e6, new bytes(0));
        vm.stopPrank();
    }

    function test_bridge_shouldRevert_whenRecipientZero() public {
        vm.startPrank(user);
        vm.expectRevert(USDMBridgeHub.ZeroNotValidInput.selector);
        hub.bridge(ARBITRUM_CHAIN_ID, address(0), 100e6, new bytes(0));
        vm.stopPrank();
    }

    function test_bridge_shouldRevert_whenAmountZero() public {
        vm.startPrank(user);
        vm.expectRevert(USDMBridgeHub.ZeroNotValidInput.selector);
        hub.bridge(ARBITRUM_CHAIN_ID, recipient, 0, new bytes(0));
        vm.stopPrank();
    }
}

contract USDMBridgeHub_EstimateFee_RevertUnsupportedChain_Test is
    USDMBridgeHubTest
{
    function test_estimateBridgeFee_shouldRevert_whenChainNotSupported()
        public
    {
        vm.expectRevert(
            abi.encodeWithSelector(
                USDMBridgeHub.ChainNotSupported.selector,
                ARBITRUM_CHAIN_ID
            )
        );
        hub.estimateBridgeFee(ARBITRUM_CHAIN_ID, 100e6);
    }
}

contract USDMBridgeHub_GetAdapter_RevertUnsupportedChain_Test is
    USDMBridgeHubTest
{
    function test_getAdapter_shouldRevert_whenChainNotSupported() public {
        vm.expectRevert(
            abi.encodeWithSelector(
                USDMBridgeHub.ChainNotSupported.selector,
                ARBITRUM_CHAIN_ID
            )
        );
        hub.getAdapter(ARBITRUM_CHAIN_ID);
    }
}

contract USDMBridgeHub_ReceiveMessage_RevertInvalidAdapter_Test is
    USDMBridgeHubTest
{
    function test_receiveMessage_shouldRevert_whenCallerNotAdapter() public {
        hub.setSupportedChain(ARBITRUM_CHAIN_ID, true);

        vm.expectRevert(USDMBridgeHub.InvalidAdapter.selector);
        hub.receiveMessage(
            ARBITRUM_CHAIN_ID,
            address(this),
            recipient,
            100e6,
            1
        );
    }
}

contract USDMBridgeHub_SetPreferredAdapter_RevertInvalidAdapter_Test is
    USDMBridgeHubTest
{
    function test_setPreferredAdapter_shouldRevert_whenAdapterZero() public {
        vm.expectRevert(USDMBridgeHub.ZeroNotValidInput.selector);
        hub.setPreferredAdapter(ARBITRUM_CHAIN_ID, address(0));
    }
}

contract USDMBridgeHub_ReceiveMessage_RevertZeroInputs_Test is
    USDMBridgeHubTest
{
    function setUp() public override {
        super.setUp();
        hub.setSupportedChain(ARBITRUM_CHAIN_ID, true);
    }

    function test_receiveMessage_shouldRevert_whenRecipientZero() public {
        vm.prank(address(defaultAdapter));
        vm.expectRevert(USDMBridgeHub.ZeroNotValidInput.selector);
        hub.receiveMessage(ARBITRUM_CHAIN_ID, address(this), address(0), 1, 1);
    }

    function test_receiveMessage_shouldRevert_whenAmountZero() public {
        vm.prank(address(defaultAdapter));
        vm.expectRevert(USDMBridgeHub.ZeroNotValidInput.selector);
        hub.receiveMessage(ARBITRUM_CHAIN_ID, address(this), recipient, 0, 1);
    }
}

contract USDMBridgeHub_ReceiveMessage_Success_Test is USDMBridgeHubTest {
    uint256 constant BRIDGE_AMOUNT = 250e6;

    function setUp() public override {
        super.setUp();
        hub.setSupportedChain(ARBITRUM_CHAIN_ID, true);
        deal(address(usdm), address(hub), BRIDGE_AMOUNT);
    }

    function test_receiveMessage_shouldUnlockFunds() public {
        bytes32 messageId = keccak256(
            abi.encode(
                address(defaultAdapter),
                ARBITRUM_CHAIN_ID,
                address(this),
                recipient,
                BRIDGE_AMOUNT,
                uint256(1)
            )
        );

        vm.expectEmit();
        emit USDMBridgeHub.BridgeReceived(
            ARBITRUM_CHAIN_ID,
            recipient,
            BRIDGE_AMOUNT,
            messageId
        );

        vm.prank(address(defaultAdapter));
        bool success = hub.receiveMessage(
            ARBITRUM_CHAIN_ID,
            address(this),
            recipient,
            BRIDGE_AMOUNT,
            1
        );

        assertTrue(success);
        assertEq(usdm.balanceOf(recipient), BRIDGE_AMOUNT);
        assertEq(usdm.balanceOf(address(hub)), 0);
    }
}

contract USDMBridgeHub_ReceiveMessage_PreferredAdapter_Test is
    USDMBridgeHubTest
{
    uint256 constant BRIDGE_AMOUNT = 150e6;

    function setUp() public override {
        super.setUp();
        hub.setSupportedChain(ARBITRUM_CHAIN_ID, true);
        hub.setPreferredAdapter(ARBITRUM_CHAIN_ID, address(secondaryAdapter));
        deal(address(usdm), address(hub), BRIDGE_AMOUNT);
    }

    function test_receiveMessage_shouldAllowPreferredAdapter() public {
        bytes32 messageId = keccak256(
            abi.encode(
                address(secondaryAdapter),
                ARBITRUM_CHAIN_ID,
                address(this),
                recipient,
                BRIDGE_AMOUNT,
                uint256(7)
            )
        );

        vm.expectEmit();
        emit USDMBridgeHub.BridgeReceived(
            ARBITRUM_CHAIN_ID,
            recipient,
            BRIDGE_AMOUNT,
            messageId
        );

        vm.prank(address(secondaryAdapter));
        bool success = hub.receiveMessage(
            ARBITRUM_CHAIN_ID,
            address(this),
            recipient,
            BRIDGE_AMOUNT,
            7
        );

        assertTrue(success);
        assertEq(usdm.balanceOf(recipient), BRIDGE_AMOUNT);
        assertEq(usdm.balanceOf(address(hub)), 0);
    }

    function test_receiveMessage_shouldAllowDefaultAfterOverride() public {
        deal(address(usdm), address(hub), BRIDGE_AMOUNT);

        bytes32 messageId = keccak256(
            abi.encode(
                address(defaultAdapter),
                ARBITRUM_CHAIN_ID,
                address(this),
                recipient,
                BRIDGE_AMOUNT,
                uint256(8)
            )
        );

        vm.expectEmit();
        emit USDMBridgeHub.BridgeReceived(
            ARBITRUM_CHAIN_ID,
            recipient,
            BRIDGE_AMOUNT,
            messageId
        );

        vm.prank(address(defaultAdapter));
        bool success = hub.receiveMessage(
            ARBITRUM_CHAIN_ID,
            address(this),
            recipient,
            BRIDGE_AMOUNT,
            8
        );

        assertTrue(success);
        assertEq(usdm.balanceOf(recipient), BRIDGE_AMOUNT);
        assertEq(usdm.balanceOf(address(hub)), 0);
    }
}
