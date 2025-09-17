// SPDX-License-Identifier: BUSL-1.1
pragma solidity 0.8.29;

import { AccessControlUpgradeable } from "@openzeppelin/contracts-upgradeable/access/AccessControlUpgradeable.sol";
import { ReentrancyGuardTransientUpgradeable } from
    "@openzeppelin/contracts-upgradeable/utils/ReentrancyGuardTransientUpgradeable.sol";

import { IChainlinkAggregatorLike } from "../interfaces/IChainlinkAggregatorLike.sol";

abstract contract BaseController is AccessControlUpgradeable, ReentrancyGuardTransientUpgradeable {
    /**
     * @notice Configuration structure for asset price feeds
     * @dev Encapsulates the oracle feed and its staleness parameters
     * @param feed The Chainlink-compatible price feed aggregator interface
     * @param heartbeat Maximum time in seconds between price updates before data is considered stale
     */
    struct PriceFeed {
        IChainlinkAggregatorLike feed;
        uint24 heartbeat;
    }

    /**
     * @notice Mapping of asset addresses to their configured price feeds
     * @dev Each asset is assumed to have a corresponding {asset}/USD price feed
     * @param asset The address of the asset token
     * @return feed The PriceFeed configuration containing the oracle and heartbeat
     */
    mapping(address asset => PriceFeed) public priceFeeds;
}
