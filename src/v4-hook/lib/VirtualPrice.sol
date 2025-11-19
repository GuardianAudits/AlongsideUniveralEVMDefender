// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {TickMath} from "@uniswap/v4-core/src/libraries/TickMath.sol";
import {FullMath} from "@uniswap/v4-core/src/libraries/FullMath.sol";
import {SafeCast} from "@uniswap/v4-core/src/libraries/SafeCast.sol";

struct VirtualPrice {
    // The timestamp of the last update
    uint48 timestamp;
    uint160 virtualSqrtPriceX96;
}

library VirtualPriceLibrary {
    function update(VirtualPrice storage virtualPrice, uint160 virtualSqrtPriceX96) internal {
        virtualPrice.timestamp = uint48(block.timestamp);
        virtualPrice.virtualSqrtPriceX96 = virtualSqrtPriceX96;
    }

    // This function is used to clamp liquidity when supplying token0, this is when a !zeroForOne swap is happening
    function clampLiquidity0(VirtualPrice memory virtualPrice, uint128 liquidity, int24 tickLower, int24 tickUpper) internal pure returns (uint128) {
        // TODO: we should never his this in the hook, remove after testing
        require(tickLower < tickUpper, "Tick lower must be less than tick upper");

        uint160 sqrtPriceLower = TickMath.getSqrtPriceAtTick(tickLower);
        uint160 sqrtPriceUpper = TickMath.getSqrtPriceAtTick(tickUpper);
        uint160 sqrtPriceCurrent = virtualPrice.virtualSqrtPriceX96;

        // TODO: we should never his this in the hook, remove after testing
        require(sqrtPriceCurrent >= sqrtPriceLower && sqrtPriceCurrent <= sqrtPriceUpper, "Virtual price must be between tick lower and upper");

        uint160 originalRange = sqrtPriceUpper - sqrtPriceLower;
        uint160 newRange = sqrtPriceCurrent - sqrtPriceLower;

        return _clampLiquidity(liquidity, originalRange, newRange);
    }


    // This function is used to clamp liquidity when supplying token1, this is when a zeroForOne swap is happening
    function clampLiquidity1(VirtualPrice memory virtualPrice, uint128 liquidity, int24 tickLower, int24 tickUpper) internal pure returns (uint128) {
        // TODO: we should never his this in the hook, remove after testing
        require(tickLower < tickUpper, "Tick lower must be less than tick upper");

        uint160 sqrtPriceLower = TickMath.getSqrtPriceAtTick(tickLower);
        uint160 sqrtPriceUpper = TickMath.getSqrtPriceAtTick(tickUpper);
        uint160 sqrtPriceCurrent = virtualPrice.virtualSqrtPriceX96;

        // TODO: we should never his this in the hook, remove after testing
        require(sqrtPriceCurrent >= sqrtPriceLower && sqrtPriceCurrent <= sqrtPriceUpper, "Virtual price must be between tick lower and upper");

        uint160 originalRange = sqrtPriceUpper - sqrtPriceLower;
        uint160 newRange = sqrtPriceUpper - sqrtPriceCurrent;

        return _clampLiquidity(liquidity, originalRange, newRange);
    }

    function _clampLiquidity(uint128 liquidity, uint160 oldRange, uint160 newRange) private pure returns (uint128) {
        return SafeCast.toUint128(FullMath.mulDiv(liquidity, newRange, oldRange));
    }
}