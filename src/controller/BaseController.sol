// SPDX-License-Identifier: BUSL-1.1
pragma solidity 0.8.29;

import { AccessControlUpgradeable } from "@openzeppelin/contracts-upgradeable/access/AccessControlUpgradeable.sol";
import { ReentrancyGuardTransientUpgradeable } from
    "@openzeppelin/contracts-upgradeable/utils/ReentrancyGuardTransientUpgradeable.sol";

import { IChainlinkAggregatorLike } from "../interfaces/IChainlinkAggregatorLike.sol";

abstract contract BaseController is AccessControlUpgradeable, ReentrancyGuardTransientUpgradeable {
    struct PriceFeed {
        IChainlinkAggregatorLike feed;
        uint24 heartbeat;
    }

    // Note: Assuming there is a price feed {asset}/USD for every asset
    mapping(address asset => PriceFeed) public priceFeeds;
}
