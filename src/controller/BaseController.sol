// SPDX-License-Identifier: BUSL-1.1
pragma solidity 0.8.29;

import { AccessControlUpgradeable } from "@openzeppelin/contracts-upgradeable/access/AccessControlUpgradeable.sol";
import { ReentrancyGuardTransientUpgradeable } from
    "@openzeppelin/contracts-upgradeable/utils/ReentrancyGuardTransientUpgradeable.sol";

import { IChainlinkAggregatorLike } from "../interfaces/IChainlinkAggregatorLike.sol";
import { ISwapper } from "../interfaces/ISwapper.sol";
import { IYieldDistributor } from "../interfaces/IYieldDistributor.sol";

abstract contract BaseController is AccessControlUpgradeable, ReentrancyGuardTransientUpgradeable {
    /**
     * @notice Maximum basis points value representing 100%
     */
    uint256 public constant MAX_BPS = 10_000;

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

    /**
     * @notice Configuration parameters for individual vaults
     * @dev Defines operational limits and risk parameters for vault management
     * @param maxCapacity Maximum total value that can be deposited into the vault (in asset units)
     * @param maxProportionality Maximum proportion of total protocol assets this vault can hold (in basis points)
     * @param minProportionality Minimum proportion of total protocol assets this vault should maintain (in basis
     * points)
     */
    struct VaultSettings {
        uint224 maxCapacity;
        uint16 maxProportionality;
        uint16 minProportionality;
    }

    /**
     * @notice Mapping of vault addresses to their configuration settings
     * @dev Stores operational parameters for each registered vault including capacity and proportionality limits
     */
    mapping(address vault => VaultSettings) public vaultSettings;

    /**
     * @notice Linked list implementation for efficient vault management
     * @dev Structure: SENTINEL_VAULTS -> Vault1 -> Vault2 -> ... -> SENTINEL_VAULTS
     */
    mapping(address vault => address nextVault) internal _vaults;

    /**
     * @notice Total number of vaults currently registered in the system
     * @dev Maintained separately for efficient count queries without requiring linked list traversal
     */
    uint256 internal _vaultsCount;

    /**
     * @notice Mapping of asset addresses to their designated main vaults
     */
    mapping(address asset => address) public vaultFor;

    /**
     * @notice Protocol fee charged on yield generation (in basis points)
     * @dev Fee is deducted from protocol yields before distribution.
     * Maximum allowable fee is 30% (3000 basis points).
     */
    uint256 public protocolFee;

    /**
     * @notice Address that receives collected protocol fees from yield generation
     * @dev This address receives fees deducted from protocol yields based on the protocolFee rate.
     */
    address public feeCollector;

    /**
     * @notice Token swapping component for rebalancing operations
     * @dev Used to execute token swaps for rebalancing and yield optimization operations
     */
    ISwapper internal _swapper;

    /**
     * @notice Yield distribution manager for protocol earnings
     * @dev Handles the distribution of generated yields to appropriate recipients and fee collection
     */
    IYieldDistributor internal _yieldDistributor;

    /**
     * @notice Checks if a price feed exists for the given asset
     * @dev Must be implemented by inheriting contracts to define price feed validation logic.
     * This function should verify that a valid, non-zero price feed is configured
     * for the specified asset and that it meets the contract's requirements.
     * @param asset The address of the asset to check for price feed existence
     * @return True if a valid price feed is configured for the asset, false otherwise
     */
    function priceFeedExists(address asset) public view virtual returns (bool);

    /**
     * @notice Checks if the given address is a registered vault in the system
     * @dev Must be implemented by inheriting contracts to define vault validation logic.
     * This function should verify that the address is properly registered in the
     * vault linked list and meets all requirements to be considered a valid vault.
     * @param vault The address to check for vault registration status
     * @return True if the address is a registered and valid vault, false otherwise
     */
    function isVault(address vault) public view virtual returns (bool);
}
