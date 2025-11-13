// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

/**
 * @title IMinimalMerchantController
 * @notice Minimal interface for MerchantController to be used with the UnisversalJITHook.
 * @dev Provides minting and burning functionalities callable by the approved hook and exposes a method for asset whitelisting checks.
 */
interface IMinimalMerchantController {
    /**
     * @notice Mints wrapped tokens from the hook.
     * @dev Can only be called by the configured hook address.
     * @param asset The address of the wrapped asset to mint.
     * @param to The recipient address of the minted tokens.
     * @param amount The amount of tokens to mint.
     */
    function mintFromHook(address asset, address to, uint256 amount) external;

    /**
     * @notice Burns wrapped tokens from the hook.
     * @dev Can only be called by the configured hook address.
     * @param asset The address of the wrapped asset to burn.
     * @param from The address from which tokens will be burned.
     * @param amount The amount of tokens to burn.
     */
    function burnFromHook(address asset, address from, uint256 amount) external;

    /**
     * @notice Checks if an asset is whitelisted as a uAsset.
     * @param asset The address of the asset to check.
     * @return bool True if the asset is whitelisted, false otherwise.
     */
    function isAssetWhitelisted(address asset) external view returns (bool);
}
