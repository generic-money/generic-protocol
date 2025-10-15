// SPDX-License-Identifier: UNLICENSED
pragma solidity 0.8.29;

import { BridgeCoordinatorL2 } from "../../src/bridge/BridgeCoordinatorL2.sol";

contract BridgeCoordinatorL2Harness is BridgeCoordinatorL2 {
    function exposed_initializableStorageSlot() external pure returns (bytes32) {
        return _initializableStorageSlot();
    }
}
