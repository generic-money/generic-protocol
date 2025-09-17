// SPDX-License-Identifier: BUSL-1.1
pragma solidity 0.8.29;

import { AccessControlUpgradeable } from "@openzeppelin/contracts-upgradeable/access/AccessControlUpgradeable.sol";
import { ReentrancyGuardTransientUpgradeable } from
    "@openzeppelin/contracts-upgradeable/utils/ReentrancyGuardTransientUpgradeable.sol";

import { IChainlinkAggregatorLike } from "../interfaces/IChainlinkAggregatorLike.sol";

abstract contract BaseController is AccessControlUpgradeable, ReentrancyGuardTransientUpgradeable {
    uint256 public constant MAX_BPS = 10_000; // 100%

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
     */
    mapping(address asset => PriceFeed) public priceFeeds;

    struct VaultSettings {
        uint224 maxCapacity;
        uint16 maxProportionality;
        uint16 minProportionality;
    }

    mapping(address vault => VaultSettings) public vaultSettings;
    // SENTINEL_VAULTS -> Vault1 -> Vault2 -> ... -> SENTINEL_VAULTS
    mapping(address vault => address nextVault) internal _vaults; // linked list of vaults
    uint256 internal _vaultsCount; // number of vaults in the linked list

    // todo: asset -> main vault

    // Price Feed Common
    function priceFeedExists(address asset) public view virtual returns (bool);

    // Vault Common
    function isVault(address vault) public view virtual returns (bool);
}
