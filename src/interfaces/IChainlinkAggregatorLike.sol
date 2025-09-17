// SPDX-License-Identifier: BUSL-1.1
pragma solidity >=0.8.0;

/**
 * @title IChainlinkAggregatorLike
 * @notice Interface for interacting with Chainlink price feed aggregators
 * @dev This interface provides a simplified view of Chainlink aggregator contracts,
 * focusing on the essential functions needed for price data retrieval.
 * It follows the Chainlink AggregatorV3Interface pattern but with a reduced surface area.
 */
interface IChainlinkAggregatorLike {
    /**
     * @notice Returns the number of decimals the aggregator responses represent
     * @return The number of decimals for the price data (e.g., 8 for USD pairs, 18 for ETH pairs)
     */
    function decimals() external view returns (uint8);

    /**
     * @notice Returns the latest price from the aggregator
     * @dev This function provides the most recent price data available from the oracle.
     * The returned value should be divided by 10^decimals() to get the actual price.
     * @return The latest price as a signed integer
     * @custom:security Always check that the returned value is positive and within expected bounds
     */
    function latestAnswer() external view returns (int256);
}
