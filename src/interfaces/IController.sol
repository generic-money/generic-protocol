// SPDX-License-Identifier: BUSL-1.1
pragma solidity >=0.8.0;

interface IController {
    /**
     * @notice Returns the address of the Vault for the given asset.
     * @param asset The address of the asset.
     * @return The address of the associated Vault.
     */
    function vault(address asset) external view returns (address);
}
