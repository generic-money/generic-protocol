// SPDX-License-Identifier: UNLICENSED
pragma solidity 0.8.29;

import { ERC4626, IERC20, ERC20 } from "@openzeppelin/contracts/token/ERC20/extensions/ERC4626.sol";

import { IYearnTokenizedStrategy } from "../../src/interfaces/IYearnTokenizedStrategy.sol";

contract MockYearnTokenizedStrategy is ERC4626, IYearnTokenizedStrategy {
    constructor(IERC20 asset) ERC4626(asset) ERC20("Mock Yearn Tokenized Strategy", "mYST") { }

    function withdraw(
        uint256 assets,
        address receiver,
        address owner,
        uint256 /* maxLoss */
    )
        external
        returns (uint256 shares)
    {
        return withdraw(assets, receiver, owner);
    }

    function redeem(
        uint256 shares,
        address receiver,
        address owner,
        uint256 /* maxLoss */
    )
        external
        returns (uint256)
    {
        return redeem(shares, receiver, owner);
    }
}
