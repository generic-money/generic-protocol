// SPDX-License-Identifier: BUSL-1.1
pragma solidity 0.8.29;

import { IBridgeAdapter } from "../interfaces/IBridgeAdapter.sol";
import { IBridgeCoordinator } from "../interfaces/IBridgeCoordinator.sol";

abstract contract BaseAdapter is IBridgeAdapter {
    uint16 public immutable bridgeType;
    IBridgeCoordinator public immutable coordinator;

    constructor(uint16 _bridgeType, IBridgeCoordinator _coordinator) {
        bridgeType = _bridgeType;
        coordinator = _coordinator;
    }

    function bridgeCoordinator() external view override returns (address) {
        return address(coordinator);
    }
}
