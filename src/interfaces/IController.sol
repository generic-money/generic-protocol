// SPDX-License-Identifier: AGPL-3.0-or-later
pragma solidity >=0.8.0;

interface IController {
    /**
     * @notice Returns the address of the Vault for the given asset.
     * @param asset The address of the asset.
     * @return The address of the associated Vault.
     */
    function vault(address asset) external view returns (address);

    function usdm() external view returns (address);

    function deposit(address vault, uint256 assets, address receiver) external returns (uint256 shares);
    function mint(address vault, uint256 shares, address receiver) external returns (uint256 assets);
    function withdraw(
        address vault,
        uint256 assets,
        address receiver,
        address owner
    )
        external
        returns (uint256 shares);
    function redeem(address vault, uint256 shares, address receiver, address owner) external returns (uint256 assets);

    function previewDeposit(address vault, uint256 assets) external view returns (uint256 shares);
    function previewMint(address vault, uint256 shares) external view returns (uint256 assets);
    function previewWithdraw(address vault, uint256 assets) external view returns (uint256 shares);
    function previewRedeem(address vault, uint256 shares) external view returns (uint256 assets);

    function maxDeposit(address vault, address receiver) external view returns (uint256);
    function maxMint(address vault, address receiver) external view returns (uint256);
    function maxWithdraw(address vault, address owner, uint256 availableAssets) external view returns (uint256);
    function maxRedeem(address vault, address owner, uint256 availableAssets) external view returns (uint256);
}
