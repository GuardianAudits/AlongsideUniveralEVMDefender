// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {PoolId} from "@uniswap/v4-core/src/types/PoolId.sol";

// This is the minimal interface that must be implemented by the oracle contract to respect the hook
interface IJITOracle {
    struct OracleReport {
        int24 buyTick;
        int24 sellTick;
        uint16 buyRange;
        uint16 sellRange;
        uint256 timestamp;
        uint256 liquidity;
    }

    // NOTE: This function must implement all the security checks and revert if the price is considered unsafe
    function safeGetPrice(PoolId poolId) external view returns (OracleReport memory report);

    function updateRoundAfterSwap(PoolId poolId, uint128 usedLiquidity, int24 currentTick, bool zeroForOne) external;
}
