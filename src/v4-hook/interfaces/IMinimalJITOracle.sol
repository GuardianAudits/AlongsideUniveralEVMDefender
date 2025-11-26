// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {PoolId} from "@uniswap/v4-core/src/types/PoolId.sol";

/**
    * @notice Struct containing oracle price and range information.
    * @param jitLowerTick Observed tick (price) for lower side.
    * @param jitUpperTick Observed tick (price) for upper side.
    * @param jitLowerRange Range around jitLowerTick in ticks.
    * @param jitUpperRange Range around jitUpperTick in ticks.
    * @param uAssetLiquidity Observed uAsset liquidity at the time of the report.
    * @param usdcLiquidity Observed USDC liquidity at the time of the report.
    * @param timestamp Timestamp at which the report was produced.
    */
struct OracleReport {
    int24 jitLowerTick;
    int24 jitUpperTick;
    uint24 jitLowerRange;
    uint24 jitUpperRange;
    uint256 uAssetLiquidity;
    uint256 usdcLiquidity;
    uint256 timestamp;
}

/**
 * @title IMinimalJITOracle
 * @notice Minimal interface for JIT Oracles to be used with Uniswap v4 hooks.
 * @dev Contracts implementing this interface provide oracle functionalities and are called by the hook.
 */
interface IMinimalJITOracle {
    /**
     * @notice Returns a validated price report for a given pool. Reverts if the price is deemed unsafe by oracle logic.
     * @dev This function must implement all security and sanity checks.
     * @param poolId The PoolId identifier of the Uniswap v4 pool.
     * @return report The current OracleReport for the specified pool.
     */
    function safeGetPrice(PoolId poolId) external view returns (OracleReport memory report);
}

