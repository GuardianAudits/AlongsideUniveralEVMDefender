// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {PoolId} from "@uniswap/v4-core/src/types/PoolId.sol";

/**
    * @notice Struct containing oracle price and range information.
    * @param jitLowerTick Observed tick (price) for lower bound.
    * @param jitUpperTick Observed tick (price) for upper bound.
    * @param jitLowerRange Range around jitLowerTick in ticks.
    * @param jitUpperRange Range around jitUpperTick in ticks.
    * @param timestamp Timestamp at which the report was produced.
    * @param liquidity Observed liquidity at the time of the report.
    */
struct OracleReport {
    int24 jitLowerTick;
    int24 jitUpperTick;
    uint24 jitLowerRange;
    uint24 jitUpperRange;
    uint256 timestamp;
    uint256 liquidity;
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

    /**
     * @notice Updates internal oracle state after a swap is completed in the pool.
     * @param poolId The PoolId of the relevant pool.
     * @param usedLiquidity The amount of liquidity utilized in the swap.
     * @param currentTick The current tick of the pool after the swap.
     * @param zeroForOne Direction of the swap: true for zeroToOne, false for oneToZero.
     */
    function updateRoundAfterSwap(
        PoolId poolId,
        uint128 usedLiquidity,
        int24 currentTick,
        bool zeroForOne
    ) external;
}

