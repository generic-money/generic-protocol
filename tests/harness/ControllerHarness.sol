// SPDX-License-Identifier: UNLICENSED
pragma solidity 0.8.29;

import { Controller } from "../../src/controller/Controller.sol";

contract ControllerHarness is Controller {
    function exposed_initializableStorageSlot() external pure returns (bytes32) {
        return _initializableStorageSlot();
    }

    function exposed_getInitializedVersion() external view returns (uint64) {
        return _getInitializedVersion();
    }
}
