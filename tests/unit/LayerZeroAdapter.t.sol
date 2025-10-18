// SPDX-License-Identifier: UNLICENSED
pragma solidity 0.8.29;

import { TestHelperOz5 } from "@layerzerolabs/test-devtools-evm-foundry/contracts/TestHelperOz5.sol";

import { BridgeCoordinator } from "../../src/bridge/BridgeCoordinator.sol";
import { LayerZeroAdapter } from "../../src/bridge/adapters/LayerZeroAdapter.sol";
import { IBridgeCoordinator } from "../../src/interfaces/IBridgeCoordinator.sol";
import { Origin } from "@layerzerolabs/oapp-evm/contracts/oapp/OApp.sol";

contract LayerZeroAdapterHarness is LayerZeroAdapter {
    constructor(IBridgeCoordinator coordinator, address owner, address endpoint, address delegate)
        LayerZeroAdapter(coordinator, owner, endpoint, delegate)
    { }

    function exposedLzReceive(
        Origin calldata origin,
        bytes32 guid,
        bytes calldata payload,
        address executor,
        bytes calldata extraData
    )
        external
    {
        _lzReceive(origin, guid, payload, executor, extraData);
    }
}

contract LayerZeroAdapterTest is TestHelperOz5 {
    LayerZeroAdapterHarness internal l1Adapter;
    LayerZeroAdapterHarness internal l2Adapter;
    BridgeCoordinator internal coordinator;

    address internal owner = makeAddr("owner");
    address internal delegate = makeAddr("delegate");
    address internal shareToken = makeAddr("shareToken");

    uint32 internal constant EID_L1 = 1;
    uint32 internal constant EID_L2 = 2;

    uint16 internal constant BRIDGE_TYPE = 1;
    uint256 internal constant CHAIN_ID_L2 = 200;
    bytes32 internal remoteAdapterId;

    function setUp() public override {
        super.setUp();

        setUpEndpoints(2, LibraryType.UltraLightNode);

        coordinator = new BridgeCoordinator();
        coordinator.initialize(shareToken, owner);

        l1Adapter =
            new LayerZeroAdapterHarness(IBridgeCoordinator(address(coordinator)), owner, endpoints[EID_L1], delegate);

        l2Adapter =
            new LayerZeroAdapterHarness(IBridgeCoordinator(address(coordinator)), owner, endpoints[EID_L2], delegate);

        remoteAdapterId = bytes32(uint256(uint160(address(l2Adapter))));

        vm.startPrank(owner);
        coordinator.setLocalBridgeAdapter(BRIDGE_TYPE, l1Adapter);
        coordinator.setRemoteBridgeAdapter(BRIDGE_TYPE, CHAIN_ID_L2, remoteAdapterId);
        vm.stopPrank();

        // TODO: configure peers, endpoint ids, and coordinator mappings.
    }

    function test_bridgeDispatchesOutboundPacket() public {
        // TODO: implement outbound bridge flow validation.
    }

    function test_lzReceiveSettlesInboundMessage() public {
        // TODO: implement inbound settlement verification.
    }

    function test_estimateBridgeFeeUsesLayerZeroQuote() public view {
        // TODO: implement bridge fee estimation assertions.
    }
}
