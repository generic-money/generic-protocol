// SPDX-License-Identifier: BUSL-1.1
pragma solidity 0.8.29;

import { IBridgeAdapter } from "../interfaces/IBridgeAdapter.sol";
import { IBridgeCoordinator } from "../interfaces/IBridgeCoordinator.sol";

/**
 * @title BaseAdapter
 * @notice Abstract base contract for bridge adapters that provides common functionality
 * @dev Implements standard adapter properties and coordinator reference. Inheriting contracts
 * must implement the bridge and estimateBridgeFee functions for specific bridge protocols.
 */
abstract contract BaseAdapter is IBridgeAdapter {
    /**
     * @notice The bridge coordinator contract that this adapter is connected to
     */
    IBridgeCoordinator public immutable coordinator;
    /**
     * @notice Counter for the amount of bridging transactions done by the adapter
     */
    uint32 public nonce;

    /**
     * @notice Initializes the base adapter with bridge type and coordinator
     * @param _coordinator The bridge coordinator contract address
     */
    constructor(IBridgeCoordinator _coordinator) {
        coordinator = _coordinator;
    }

    /**
     * @notice Returns the address of the bridge coordinator this adapter is connected to
     * @return The address of the bridge coordinator contract
     */
    function bridgeCoordinator() external view override returns (address) {
        return address(coordinator);
    }

    function bridgeType() public view virtual returns (uint16);

    /**
     * @notice Returns the messageId for the bridging and receiving of the shares
     * @param chainId The destination chain ID for the bridge operation
     * @return The bytes32 encoded messageId of the bridge transaction
     */
    function getMessageId(uint256 chainId) public view returns (bytes32) {
        // forge-lint: disable-next-line(asm-keccak256)
        return keccak256(abi.encodePacked(chainId, bridgeType(), block.timestamp, nonce));
    }
}
