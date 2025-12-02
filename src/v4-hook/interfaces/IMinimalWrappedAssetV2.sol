// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

/**
 * @title IMinimalWrappedAssetV2
 * @notice Minimal interface for WrappedAssetV2 to be used with the UnisversalJITHook.
 * @dev Provides a method for checking if a user is blacklisted.
 */
interface IMinimalWrappedAssetV2 {
    /**
     * @notice Checks if a user is blacklisted.
     * @param user The address of the user to check.
     * @return bool True if the user is blacklisted, false otherwise.
     */
    function getUserBlacklist(address user) external view returns (bool);
}
