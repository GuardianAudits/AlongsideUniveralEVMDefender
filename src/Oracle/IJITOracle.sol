// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {PoolId} from "@uniswap/v4-core/src/types/PoolId.sol";

interface IJITOracle {
    struct OracleUpdate {
        PoolId poolId;
        int24 tickPrice;
        int24 spread;
        int24 range;
        uint128 liquidity;
    }

    struct OracleRound {
        int24 tickPrice;
        int24 spread;
        int24 range;
        uint128 liquidity;
        uint56 timestamp;
    }

    struct OracleReport {
        int24 tickPrice;
        int24 spread;
        int24 range;
        uint256 timestamp;
        uint256 liquidity;
    }

    error InvalidMaxDeltaTick();
    error InvalidTickSpacing();
    error InvalidSpreadSpacing();
    error MaxDeltaTickExceeded();
    error PriceOutOfBounds();
    error PriceFrequency();
    error SpreadTooLarge();
    error SpreadTooSmall();
    error StalePrice();

    function setPrice(OracleUpdate memory update) external;

    function setPrices(OracleUpdate[] memory updates) external;

    function getPrice(PoolId poolId) external view returns (OracleReport memory);

    function safeGetPrice(PoolId poolId) external view returns (OracleReport memory report);
}
