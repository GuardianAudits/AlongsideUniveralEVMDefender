// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {TickMath} from "@uniswap/v4-core/src/libraries/TickMath.sol";
import {FullMath} from "@uniswap/v4-core/src/libraries/FullMath.sol";
import {SafeCast} from "@uniswap/v4-core/src/libraries/SafeCast.sol";
import {SqrtPriceMath} from "@uniswap/v4-core/src/libraries/SqrtPriceMath.sol";

import {console} from "forge-std/console.sol";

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

    function updatePrice(VirtualPrice storage virtualPrice, uint160 virtualSqrtPriceX96) internal {
        virtualPrice.virtualSqrtPriceX96 = virtualSqrtPriceX96;
    }

    // Used when swapping from token0 to token1
    function calculateNewVirtualPriceLower(VirtualPrice memory virtualPrice, uint256 amountIn, uint128 liquidity, int24 tickLower)
        internal
        pure
        returns (uint160)
    {
        if (liquidity == 0 || amountIn == 0) return virtualPrice.virtualSqrtPriceX96;

        return SqrtPriceMath.getNextSqrtPriceFromInput(virtualPrice.virtualSqrtPriceX96, liquidity, amountIn, true);
    }

    function quoteExactInputZeroForOne(
        uint128 liquidity,
        uint160 sqrtCurrent,
        uint160 sqrtPriceLower,
        uint256 amount0In
    ) internal pure returns (uint256 amount1Out, uint160 sqrtPriceAfter) {
        if (liquidity == 0 || amount0In == 0) return (0, sqrtCurrent);
        if (sqrtPriceLower >= sqrtCurrent) revert InvalidVirtualRange();

        uint256 maxAmount0 = SqrtPriceMath.getAmount0Delta(sqrtPriceLower, sqrtCurrent, liquidity, true);
        if (amount0In > maxAmount0) {
            // NOTE: Maybe in the future we can return the max amount and adjust with the delta, for now we just revert
            revert InsufficientVirtualLiquidity();
        }

        sqrtPriceAfter = SqrtPriceMath.getNextSqrtPriceFromInput(sqrtCurrent, liquidity, amount0In, true);
        amount1Out = SqrtPriceMath.getAmount1Delta(sqrtPriceAfter, sqrtCurrent, liquidity, false);

        // TODO: Invariant, remove after testing
        require(sqrtPriceAfter >= sqrtPriceLower, "INVARIANT: sqrtPriceAfter >= sqrtPriceLower");
    }

    function quoteExactOutputZeroForOne(
        uint128 liquidity,
        uint160 sqrtCurrent,
        uint160 sqrtPriceLower,
        uint256 amount1Out
    ) internal pure returns (uint256 amount0In, uint160 sqrtPriceAfter) {
        // TODO: maybe should revert?
        if (liquidity == 0 || amount1Out == 0) return (0, sqrtCurrent);
        if (sqrtPriceLower >= sqrtCurrent) revert InvalidVirtualRange();

        uint256 maxAmount1 = SqrtPriceMath.getAmount1Delta(sqrtPriceLower, sqrtCurrent, liquidity, false);
        if (amount1Out > maxAmount1) {
            // NOTE: Maybe in the future we can return the max amount and adjust with the delta, for now we just revert
            revert InsufficientVirtualLiquidity();
        }

        sqrtPriceAfter = SqrtPriceMath.getNextSqrtPriceFromOutput(sqrtCurrent, liquidity, amount1Out, true);
        amount0In = SqrtPriceMath.getAmount0Delta(sqrtPriceAfter, sqrtCurrent, liquidity, true);

        // TODO: Invariant, remove after testing
        require(sqrtPriceAfter >= sqrtPriceLower, "INVARIANT: sqrtPriceAfter >= sqrtPriceLower");
    }

    function quoteExactInputOneForZero(
        uint128 liquidity,
        uint160 sqrtCurrent,
        uint160 sqrtPriceUpper,
        uint256 amount1In
    ) internal pure returns (uint256 amount0Out, uint160 sqrtPriceAfter) {
        if (liquidity == 0 || amount1In == 0) return (0, sqrtCurrent);
        if (sqrtPriceUpper <= sqrtCurrent) revert InvalidVirtualRange();

        console.log("Quote exact input one for zero");
        console.log("Liquidity:", liquidity);
        console.log("Sqrt current:", sqrtCurrent);
        console.log("Sqrt price upper:", sqrtPriceUpper);
        console.log("Amount 1 in:", amount1In);

        uint256 maxAmount1 = SqrtPriceMath.getAmount1Delta(sqrtCurrent, sqrtPriceUpper, liquidity, true);
        if (amount1In > maxAmount1) {
            // NOTE: Maybe in the future we can return the max amount and adjust with the delta, for now we just revert
            revert InsufficientVirtualLiquidity();
        }

        sqrtPriceAfter = SqrtPriceMath.getNextSqrtPriceFromInput(sqrtCurrent, liquidity, amount1In, false);
        amount0Out = SqrtPriceMath.getAmount0Delta(sqrtCurrent, sqrtPriceAfter, liquidity, true);

        // TODO: Invariant, remove after testing
        require(sqrtPriceAfter <= sqrtPriceUpper, "INVARIANT: sqrtPriceAfter <= sqrtPriceUpper");
    }

     function quoteExactOutputOneForZero(
        uint128 liquidity,
        uint160 sqrtCurrent,
        uint160 sqrtPriceUpper,
        uint256 amount0Out
    ) internal pure returns (uint256 amount1In, uint160 sqrtPriceAfter) {
        // TODO: maybe should revert?
        if (liquidity == 0 || amount0Out == 0) return (0, sqrtCurrent);
        if (sqrtPriceUpper <= sqrtCurrent) revert InvalidVirtualRange();

        uint256 maxAmount0 = SqrtPriceMath.getAmount0Delta(sqrtCurrent, sqrtPriceUpper, liquidity, false);
        if (amount0Out > maxAmount0) {
            // NOTE: Maybe in the future we can return the max amount and adjust with the delta, for now we just revert
            revert InsufficientVirtualLiquidity();
        }

        sqrtPriceAfter = SqrtPriceMath.getNextSqrtPriceFromOutput(sqrtCurrent, liquidity, amount0Out, false);
        amount1In = SqrtPriceMath.getAmount1Delta(sqrtCurrent, sqrtPriceAfter, liquidity, true);

        // TODO: Invariant, remove after testing
        require(sqrtPriceAfter <= sqrtPriceUpper, "INVARIANT: sqrtPriceAfter <= sqrtPriceUpper");
    }
}
