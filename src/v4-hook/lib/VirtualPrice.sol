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

error InsufficientVirtualLiquidity();
error InvalidVirtualRange();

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
        return clampLiquidity0(virtualPrice, liquidity, tickLower, tickUpper, false);
    }

    function clampLiquidity0(
        VirtualPrice memory virtualPrice,
        uint256 liquidity,
        int24 tickLower,
        int24 tickUpper,
        bool roundUp
    ) internal pure returns (uint128) {
        if (liquidity == 0) return 0;

        (uint160 sqrtPriceLower, uint160 sqrtPriceUpper, uint160 sqrtPriceCurrent) =
            _validateRange(tickLower, tickUpper, virtualPrice.virtualSqrtPriceX96);

        if (sqrtPriceCurrent == sqrtPriceLower) return 0;

        // Amount0 is proportional to differences in inverse sqrt prices
        uint256 numer = uint256(sqrtPriceCurrent - sqrtPriceLower) * uint256(sqrtPriceUpper);
        uint256 denom = uint256(sqrtPriceUpper - sqrtPriceLower) * uint256(sqrtPriceCurrent);
        uint256 amount = roundUp ? FullMath.mulDivRoundingUp(liquidity, numer, denom) : FullMath.mulDiv(liquidity, numer, denom);
        return SafeCast.toUint128(amount);
    }


    // This function is used to clamp liquidity when supplying token1, this is when a zeroForOne swap is happening
    function clampLiquidity1(VirtualPrice memory virtualPrice, uint256 liquidity, int24 tickLower, int24 tickUpper)
        internal
        pure
        returns (uint128)
    {
        return clampLiquidity1(virtualPrice, liquidity, tickLower, tickUpper, false);
    }

    function clampLiquidity1(
        VirtualPrice memory virtualPrice,
        uint256 liquidity,
        int24 tickLower,
        int24 tickUpper,
        bool roundUp
    ) internal pure returns (uint128) {
        if (liquidity == 0) return 0;

        (uint160 sqrtPriceLower, uint160 sqrtPriceUpper, uint160 sqrtPriceCurrent) =
            _validateRange(tickLower, tickUpper, virtualPrice.virtualSqrtPriceX96);

        if (sqrtPriceCurrent == sqrtPriceUpper) return 0;

        // Token1 amount is proportional to sqrt differences, so scaling is linear in sqrt prices
        uint256 amount = roundUp
            ? FullMath.mulDivRoundingUp(liquidity, uint256(sqrtPriceUpper - sqrtPriceCurrent), uint256(sqrtPriceUpper - sqrtPriceLower))
            : FullMath.mulDiv(liquidity, uint256(sqrtPriceUpper - sqrtPriceCurrent), uint256(sqrtPriceUpper - sqrtPriceLower));
        return SafeCast.toUint128(amount);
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

    function quoteExactInputZeroForOne(
        VirtualPrice memory virtualPrice,
        uint256 totalToken1,
        int24 tickLower,
        int24 tickUpper,
        uint256 amount0In
    ) internal pure returns (uint256 amount1Out, uint160 sqrtPriceAfter) {
        int24 virtualTick = TickMath.getTickAtSqrtPrice(virtualPrice.virtualSqrtPriceX96);
        if (tickUpper != virtualTick) revert InvalidVirtualRange();

        (uint160 sqrtLower,, uint160 sqrtCurrent) = _validateRange(tickLower, virtualTick, virtualPrice.virtualSqrtPriceX96);
        uint160 sqrtUpper = virtualPrice.virtualSqrtPriceX96;

        if (totalToken1 == 0 || amount0In == 0) return (0, sqrtCurrent);

        uint128 liquidity = LiquidityAmounts.getLiquidityForAmount1(sqrtLower, sqrtUpper, totalToken1);

        uint256 maxAmount0 = SqrtPriceMath.getAmount0Delta(sqrtLower, sqrtCurrent, liquidity, true);
        if (amount0In >= maxAmount0) {
            amount1Out = SqrtPriceMath.getAmount1Delta(sqrtLower, sqrtCurrent, liquidity, false);
            return (amount1Out, sqrtLower);
        }

        uint160 sqrtNext = SqrtPriceMath.getNextSqrtPriceFromInput(sqrtCurrent, liquidity, amount0In, true);
        amount1Out = SqrtPriceMath.getAmount1Delta(sqrtNext, sqrtCurrent, liquidity, false);
        return (amount1Out, sqrtNext);
    }

    function quoteExactInputOneForZero(
        VirtualPrice memory virtualPrice,
        uint256 totalToken0,
        int24 tickLower,
        int24 tickUpper,
        uint256 amount1In
    ) internal pure returns (uint256 amount0Out, uint160 sqrtPriceAfter) {
        int24 virtualTick = TickMath.getTickAtSqrtPrice(virtualPrice.virtualSqrtPriceX96);
        if (tickLower != virtualTick) revert InvalidVirtualRange();

        (, uint160 sqrtUpper, uint160 sqrtCurrent) = _validateRange(virtualTick, tickUpper, virtualPrice.virtualSqrtPriceX96);
        uint160 sqrtLower = virtualPrice.virtualSqrtPriceX96;

        if (totalToken0 == 0 || amount1In == 0) return (0, sqrtCurrent);

        uint128 liquidity = LiquidityAmounts.getLiquidityForAmount0(sqrtLower, sqrtUpper, totalToken0);

        uint256 maxAmount1 = SqrtPriceMath.getAmount1Delta(sqrtCurrent, sqrtUpper, liquidity, true);
        if (amount1In >= maxAmount1) {
            amount0Out = SqrtPriceMath.getAmount0Delta(sqrtCurrent, sqrtUpper, liquidity, false);
            return (amount0Out, sqrtUpper);
        }

        uint160 sqrtNext = SqrtPriceMath.getNextSqrtPriceFromInput(sqrtCurrent, liquidity, amount1In, false);
        amount0Out = SqrtPriceMath.getAmount0Delta(sqrtCurrent, sqrtNext, liquidity, false);
        return (amount0Out, sqrtNext);
    }

    function quoteExactOutputZeroForOne(
        VirtualPrice memory virtualPrice,
        uint256 totalToken1,
        int24 tickLower,
        int24 tickUpper,
        uint256 amount1Out
    ) internal pure returns (uint256 amount0In, uint160 sqrtPriceAfter) {
        int24 virtualTick = TickMath.getTickAtSqrtPrice(virtualPrice.virtualSqrtPriceX96);
        if (tickUpper != virtualTick) revert InvalidVirtualRange();

        (uint160 sqrtLower,, uint160 sqrtCurrent) = _validateRange(tickLower, virtualTick, virtualPrice.virtualSqrtPriceX96);
        uint160 sqrtUpper = virtualPrice.virtualSqrtPriceX96;

        if (amount1Out == 0 || totalToken1 == 0) return (0, sqrtCurrent);

        uint128 liquidity = LiquidityAmounts.getLiquidityForAmount1(sqrtLower, sqrtUpper, totalToken1);

        uint256 maxAmount1 = SqrtPriceMath.getAmount1Delta(sqrtLower, sqrtCurrent, liquidity, false);
        if (amount1Out > maxAmount1) revert InsufficientVirtualLiquidity();

        if (amount1Out == maxAmount1) {
            amount0In = SqrtPriceMath.getAmount0Delta(sqrtLower, sqrtCurrent, liquidity, true);
            return (amount0In, sqrtLower);
        }

        uint160 sqrtNext = SqrtPriceMath.getNextSqrtPriceFromOutput(sqrtCurrent, liquidity, amount1Out, true);
        amount0In = SqrtPriceMath.getAmount0Delta(sqrtNext, sqrtCurrent, liquidity, true);
        return (amount0In, sqrtNext);
    }

    function quoteExactOutputOneForZero(
        VirtualPrice memory virtualPrice,
        uint256 totalToken0,
        int24 tickLower,
        int24 tickUpper,
        uint256 amount0Out
    ) internal pure returns (uint256 amount1In, uint160 sqrtPriceAfter) {
        int24 virtualTick = TickMath.getTickAtSqrtPrice(virtualPrice.virtualSqrtPriceX96);
        if (tickLower != virtualTick) revert InvalidVirtualRange();

        (, uint160 sqrtUpper, uint160 sqrtCurrent) = _validateRange(virtualTick, tickUpper, virtualPrice.virtualSqrtPriceX96);
        uint160 sqrtLower = virtualPrice.virtualSqrtPriceX96;

        if (amount0Out == 0 || totalToken0 == 0) return (0, sqrtCurrent);

        uint128 liquidity = LiquidityAmounts.getLiquidityForAmount0(sqrtLower, sqrtUpper, totalToken0);

        uint256 maxAmount0 = SqrtPriceMath.getAmount0Delta(sqrtCurrent, sqrtUpper, liquidity, false);
        if (amount0Out > maxAmount0) revert InsufficientVirtualLiquidity();

        if (amount0Out == maxAmount0) {
            amount1In = SqrtPriceMath.getAmount1Delta(sqrtCurrent, sqrtUpper, liquidity, true);
            return (amount1In, sqrtUpper);
        }

        uint160 sqrtNext = SqrtPriceMath.getNextSqrtPriceFromOutput(sqrtCurrent, liquidity, amount0Out, false);
        amount1In = SqrtPriceMath.getAmount1Delta(sqrtCurrent, sqrtNext, liquidity, true);
        return (amount1In, sqrtNext);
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
