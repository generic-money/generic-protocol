// SPDX-License-Identifier: AGPL-3.0-or-later
pragma solidity >=0.8.0;

interface IController {
    /**
     * @notice Returns the address of the Vault for the given asset.
     * @param asset The address of the asset.
     * @return The address of the associated Vault.
     */
    function vault(address asset) external view returns (address);
}
