// SPDX-License-Identifier: UNLICENSED
pragma solidity 0.8.29;

import { BridgeCoordinator } from "../../src/bridge/BridgeCoordinator.sol";

contract BridgeCoordinatorHarness is BridgeCoordinator {
    function exposed_initializableStorageSlot() external pure returns (bytes32) {
        return _initializableStorageSlot();
    }
}
