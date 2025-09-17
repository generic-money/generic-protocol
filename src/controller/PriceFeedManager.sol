// SPDX-License-Identifier: BUSL-1.1
pragma solidity 0.8.29;

import { BaseController, IChainlinkAggregatorLike } from "./BaseController.sol";

/**
 * @title PriceFeedManager
 * @notice Abstract contract for managing Chainlink price feeds for various assets
 * @dev Extends BaseController and provides functionality to set, retrieve, and validate price feeds
 * All prices are normalized to 18 decimals for consistency across the protocol
 */
abstract contract PriceFeedManager is BaseController {
    /**
     * @notice Role identifier for price feed management operations
     */
    bytes32 public constant PRICE_FEED_MANAGER_ROLE = keccak256("PRICE_FEED_MANAGER_ROLE");
    /**
     * @notice Number of decimals used for normalized price representation
     */
    uint8 public constant NORMALIZED_PRICE_DECIMALS = 18;

    /**
     * @notice Emitted when a price feed is updated for an asset
     */
    event PriceFeedUpdated(address indexed asset, address indexed oldFeed, address indexed newFeed);

    /**
     * @notice Thrown when attempting to set a price feed for a zero address asset
     */
    error PriceFeed_ZeroAsset();
    /**
     * @notice Thrown when attempting to set a zero address as a price feed
     */
    error PriceFeed_ZeroFeed();
    /**
     * @notice Thrown when trying to get price for an asset without a configured price feed
     */
    error PriceFeed_FeedNotExists();
    /**
     * @notice Thrown when the price feed returns an invalid (non-positive) price
     */
    error PriceFeed_InvalidPrice();
    /**
     * @notice Thrown when the price feed has more decimals than the normalized decimals
     */
    error PriceFeed_DecimalsTooHigh();

    /**
     * @notice Internal initialization function for PriceFeedManager
     * @dev Must be called during contract initialization. Currently empty but reserved for future use
     */
    // forge-lint: disable-next-line(mixed-case-function)
    function __PriceFeedManager_init() internal onlyInitializing { }

    /**
     * @notice Sets the Chainlink price feed for a specific asset
     * @dev Only callable by accounts with PRICE_FEED_MANAGER_ROLE
     * @param asset The address of the asset to set the price feed for
     * @param feed The Chainlink aggregator interface for the asset's price feed
     */
    function setPriceFeed(address asset, IChainlinkAggregatorLike feed) external onlyRole(PRICE_FEED_MANAGER_ROLE) {
        require(asset != address(0), PriceFeed_ZeroAsset());
        require(address(feed) != address(0), PriceFeed_ZeroFeed());
        emit PriceFeedUpdated(asset, address(priceFeeds[asset]), address(feed));
        priceFeeds[asset] = feed;
    }

    /**
     * @notice Retrieves the current price of an asset from its configured price feed
     * @dev Normalizes the price to 18 decimals regardless of the feed's native decimal places
     * @param asset The address of the asset to get the price for
     * @return normalizedPrice The asset's price normalized to 18 decimals
     */
    function getAssetPrice(address asset) public view returns (uint256 normalizedPrice) {
        IChainlinkAggregatorLike feed = priceFeeds[asset];
        require(address(feed) != address(0), PriceFeed_FeedNotExists());

        int256 answer = feed.latestAnswer();
        require(answer > 0, PriceFeed_InvalidPrice());

        uint8 decimals = feed.decimals();
        require(decimals <= NORMALIZED_PRICE_DECIMALS, PriceFeed_DecimalsTooHigh());

        return uint256(answer) * 10 ** (NORMALIZED_PRICE_DECIMALS - decimals);
    }

    /**
     * @notice Checks if a price feed exists for the given asset
     * @param asset The address of the asset to check
     * @return True if a price feed is configured for the asset, false otherwise
     */
    function priceFeedExists(address asset) public view returns (bool) {
        return address(priceFeeds[asset]) != address(0);
    }
}
