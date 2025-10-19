// SPDX-License-Identifier: BUSL-1.1
pragma solidity 0.8.29;

import { SafeERC20, IERC20 } from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";

import { BridgeCoordinator } from "./BridgeCoordinator.sol";
import { PredepositCoordinator } from "./coordinator/PredepositCoordinator.sol";

contract BridgeCoordinatorL1 is BridgeCoordinator, PredepositCoordinator {
    using SafeERC20 for IERC20;

    /**
     * @notice Lock tokens when bridging out
     * @param owner The address that owns the tokens to be restricted
     * @param amount The amount of tokens to restrict
     */
    function _restrictTokens(address owner, uint256 amount) internal virtual override {
        IERC20(shareToken).safeTransferFrom(owner, address(this), amount);
    }

    /**
     * @notice Unlock tokens when bridging in
     * @param receiver The address that should receive the released tokens
     * @param amount The amount of tokens to release
     */
    function _releaseTokens(address receiver, uint256 amount) internal virtual override {
        IERC20(shareToken).safeTransfer(receiver, amount);
    }
}
