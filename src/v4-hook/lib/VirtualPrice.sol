// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {TickMath} from "@uniswap/v4-core/src/libraries/TickMath.sol";
import {FullMath} from "@uniswap/v4-core/src/libraries/FullMath.sol";
import {SafeCast} from "@uniswap/v4-core/src/libraries/SafeCast.sol";
import {SqrtPriceMath} from "@uniswap/v4-core/src/libraries/SqrtPriceMath.sol";

// TODO: This is a utils under the test repo, check if there is any other way to do it and if it's accurate
import {LiquidityAmounts} from "@uniswap/v4-core/test/utils/LiquidityAmounts.sol";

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
    function clampLiquidity0(VirtualPrice memory virtualPrice, uint256 liquidity, int24 tickLower, int24 tickUpper)
        internal
        pure
        returns (uint128)
    {
        if (liquidity == 0) return 0;

        (uint160 sqrtPriceLower, uint160 sqrtPriceUpper, uint160 sqrtPriceCurrent) =
            _validateRange(tickLower, tickUpper, virtualPrice.virtualSqrtPriceX96);

        if (sqrtPriceCurrent == sqrtPriceLower) return 0;

        // Amount0 is proportional to differences in inverse sqrt prices
        return SafeCast.toUint128(FullMath.mulDiv(liquidity, uint256(sqrtPriceCurrent - sqrtPriceLower) * uint256(sqrtPriceUpper), uint256(sqrtPriceUpper - sqrtPriceLower) * uint256(sqrtPriceCurrent)));
    }


    // This function is used to clamp liquidity when supplying token1, this is when a zeroForOne swap is happening
    function clampLiquidity1(VirtualPrice memory virtualPrice, uint256 liquidity, int24 tickLower, int24 tickUpper)
        internal
        pure
        returns (uint128)
    {
        if (liquidity == 0) return 0;

        (uint160 sqrtPriceLower, uint160 sqrtPriceUpper, uint160 sqrtPriceCurrent) =
            _validateRange(tickLower, tickUpper, virtualPrice.virtualSqrtPriceX96);

        if (sqrtPriceCurrent == sqrtPriceUpper) return 0;

        // Token1 amount is proportional to sqrt differences, so scaling is linear in sqrt prices
        return SafeCast.toUint128(FullMath.mulDiv(liquidity, uint256(sqrtPriceUpper - sqrtPriceCurrent), uint256(sqrtPriceUpper - sqrtPriceLower)));
    }

    // Used when swapping from token1 to token0
    function calculateNewVirtualPriceUpper(VirtualPrice memory virtualPrice, uint256 amountIn, uint256 totalAmount1, int24 tickUpper)
        internal
        pure
        returns (uint160)
    {
        uint160 sqrtPriceUpper = TickMath.getSqrtPriceAtTick(tickUpper);
        uint128 liquidity = LiquidityAmounts.getLiquidityForAmount1(virtualPrice.virtualSqrtPriceX96, sqrtPriceUpper, totalAmount1);

        return SqrtPriceMath.getNextSqrtPriceFromInput(virtualPrice.virtualSqrtPriceX96, liquidity, amountIn, false);
    }

    // Used when swapping from token0 to token1
    function calculateNewVirtualPriceLower(VirtualPrice memory virtualPrice, uint256 amountIn, uint256 totalAmount0, int24 tickLower)
        internal
        pure
        returns (uint160)
    {
        uint160 sqrtPriceLower = TickMath.getSqrtPriceAtTick(tickLower);
        uint128 liquidity = LiquidityAmounts.getLiquidityForAmount1(sqrtPriceLower, virtualPrice.virtualSqrtPriceX96, totalAmount0);

        return SqrtPriceMath.getNextSqrtPriceFromInput(virtualPrice.virtualSqrtPriceX96, liquidity, amountIn, true);
    }

    // TODO: The requires can probably be removed to save gas if we never hit these reverts in the hook
    function _validateRange(int24 tickLower, int24 tickUpper, uint160 sqrtPriceCurrent)
        private
        pure
        returns (uint160 sqrtPriceLower, uint160 sqrtPriceUpper, uint160)
    {
        require(tickLower < tickUpper, "Tick lower must be less than tick upper");

        sqrtPriceLower = TickMath.getSqrtPriceAtTick(tickLower);
        sqrtPriceUpper = TickMath.getSqrtPriceAtTick(tickUpper);

        require(
            sqrtPriceCurrent >= sqrtPriceLower && sqrtPriceCurrent <= sqrtPriceUpper,
            "Virtual price must be between tick lower and upper"
        );

        return (sqrtPriceLower, sqrtPriceUpper, sqrtPriceCurrent);
    }
}
