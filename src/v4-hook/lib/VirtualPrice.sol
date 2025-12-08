// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {SqrtPriceMath} from "@uniswap/v4-core/src/libraries/SqrtPriceMath.sol";

struct VirtualPrice {
    // The timestamp of the last update
    uint48 timestamp;
    uint160 virtualSqrtPriceX96;
}

error InsufficientVirtualLiquidity();
error InvalidVirtualRange();
error InvalidSqrtPriceLimit();

library VirtualPriceLibrary {
    function update(VirtualPrice storage virtualPrice, uint160 virtualSqrtPriceX96, uint48 timestamp) internal {
        virtualPrice.timestamp = timestamp;
        virtualPrice.virtualSqrtPriceX96 = virtualSqrtPriceX96;
    }

    function updatePrice(VirtualPrice storage virtualPrice, uint160 virtualSqrtPriceX96) internal {
        virtualPrice.virtualSqrtPriceX96 = virtualSqrtPriceX96;
    }

    function quoteExactInputZeroForOneWithLimit(
        uint128 liquidity,
        uint160 sqrtCurrent,
        uint160 sqrtPriceLower,
        uint160 sqrtPriceLimit,
        uint256 amount0In
    ) internal pure returns (uint256 amount1Out, uint256 amount0InAfter, uint160 sqrtPriceAfter) {
        if (sqrtPriceLimit >= sqrtCurrent && sqrtPriceLimit != 0) revert InvalidSqrtPriceLimit();

        if (sqrtPriceLimit > sqrtPriceLower && sqrtPriceLimit != 0) {
            // If the limit is above the lowest price and below the virtual price, we apply the limit
            (amount1Out, amount0InAfter, sqrtPriceAfter) =
                quoteExactInputZeroForOne(liquidity, sqrtCurrent, sqrtPriceLimit, amount0In);

            // TODO: Invariant, remove after testing
            require(sqrtPriceAfter >= sqrtPriceLimit, "INVARIANT: sqrtPriceAfter >= sqrtPriceLimit");
        } else {
            // If it's equal or below the lowest price or disabled by setting the limit to 0, we don't apply the limit
            (amount1Out, amount0InAfter, sqrtPriceAfter) =
                quoteExactInputZeroForOne(liquidity, sqrtCurrent, sqrtPriceLower, amount0In);

            // TODO: Invariant, remove after testing
            require(amount0InAfter == amount0In, "INVARIANT: amount0InAfter == amount0In");
        }
    }

    function quoteExactInputZeroForOne(
        uint128 liquidity,
        uint160 sqrtCurrent,
        uint160 sqrtPriceLower,
        uint256 amount0In
    ) internal pure returns (uint256 amount1Out, uint256 amount0InAfter, uint160 sqrtPriceAfter) {
        if (liquidity == 0 || amount0In == 0) return (0, 0, sqrtCurrent);
        if (sqrtPriceLower >= sqrtCurrent) revert InvalidVirtualRange();

        // Use roundUp=true to get the actual max amount needed to reach sqrtPriceLower
        uint256 maxAmount0 = SqrtPriceMath.getAmount0Delta(sqrtPriceLower, sqrtCurrent, liquidity, true);
        
        if (amount0In >= maxAmount0) {
            // Limit reached - price goes exactly to sqrtPriceLower
            sqrtPriceAfter = sqrtPriceLower;
            amount0InAfter = maxAmount0;
        } else {
            // Normal case - calculate price based on input amount
            sqrtPriceAfter = SqrtPriceMath.getNextSqrtPriceFromInput(sqrtCurrent, liquidity, amount0In, true);
            amount0InAfter = amount0In;
        }
        
        amount1Out = SqrtPriceMath.getAmount1Delta(sqrtPriceAfter, sqrtCurrent, liquidity, false);

        // TODO: Invariant, remove after testing
        require(sqrtPriceAfter >= sqrtPriceLower, "INVARIANT: sqrtPriceAfter >= sqrtPriceLower");
    }

    function quoteExactOutputZeroForOneWithLimit(
        uint128 liquidity,
        uint160 sqrtCurrent,
        uint160 sqrtPriceLower,
        uint160 sqrtPriceLimit,
        uint256 amount1Out
    ) internal pure returns (uint256 amount0In, uint256 amount1OutAfter, uint160 sqrtPriceAfter) {
        if (sqrtPriceLimit >= sqrtCurrent && sqrtPriceLimit != 0) revert InvalidSqrtPriceLimit();

        if (sqrtPriceLimit > sqrtPriceLower && sqrtPriceLimit != 0) {
            // If the limit is above the lowest price and below the virtual price, we apply the limit
            (amount0In, amount1OutAfter, sqrtPriceAfter) =
                quoteExactOutputZeroForOne(liquidity, sqrtCurrent, sqrtPriceLimit, amount1Out);
        } else {
            // If it's equal or below the lowest price or disabled by setting the limit to 0, we don't apply the limit
            (amount0In, amount1OutAfter, sqrtPriceAfter) =
                quoteExactOutputZeroForOne(liquidity, sqrtCurrent, sqrtPriceLower, amount1Out);
        }
    }

    function quoteExactOutputZeroForOne(
        uint128 liquidity,
        uint160 sqrtCurrent,
        uint160 sqrtPriceLower,
        uint256 amount1Out
    ) internal pure returns (uint256 amount0In, uint256 amount1OutAfter, uint160 sqrtPriceAfter) {
        if (liquidity == 0 || amount1Out == 0) return (0, 0, sqrtCurrent);
        if (sqrtPriceLower >= sqrtCurrent) revert InvalidVirtualRange();

        // Use roundUp=true to get the actual max output available down to sqrtPriceLower
        uint256 maxAmount1 = SqrtPriceMath.getAmount1Delta(sqrtPriceLower, sqrtCurrent, liquidity, true);
        
        if (amount1Out >= maxAmount1) {
            // Limit reached - price goes exactly to sqrtPriceLower
            sqrtPriceAfter = sqrtPriceLower;
            amount1OutAfter = maxAmount1;
        } else {
            // Normal case - calculate price based on output amount
            sqrtPriceAfter = SqrtPriceMath.getNextSqrtPriceFromOutput(sqrtCurrent, liquidity, amount1Out, true);
            amount1OutAfter = amount1Out;
        }
        
        amount0In = SqrtPriceMath.getAmount0Delta(sqrtPriceAfter, sqrtCurrent, liquidity, true);

        // TODO: Invariant, remove after testing
        require(sqrtPriceAfter >= sqrtPriceLower, "INVARIANT: sqrtPriceAfter >= sqrtPriceLower");
    }

     function quoteExactInputOneForZeroWithLimit(
        uint128 liquidity,
        uint160 sqrtCurrent,
        uint160 sqrtPriceUpper,
        uint160 sqrtPriceLimit,
        uint256 amount1In
    ) internal pure returns (uint256 amount0Out, uint256 amount1InAfter, uint160 sqrtPriceAfter) {
        if (sqrtPriceLimit <= sqrtCurrent && sqrtPriceLimit != 0) revert InvalidSqrtPriceLimit();

        if (sqrtPriceLimit < sqrtPriceUpper && sqrtPriceLimit != 0) {
            // If the limit is below the highest price and above the virtual price, we apply the limit
            (amount0Out, amount1InAfter, sqrtPriceAfter) =
                quoteExactInputOneForZero(liquidity, sqrtCurrent, sqrtPriceLimit, amount1In);

            // TODO: Invariant, remove after testing
            // For oneForZero, price increases, so sqrtPriceAfter must be <= sqrtPriceLimit
            require(sqrtPriceAfter <= sqrtPriceLimit, "INVARIANT: sqrtPriceAfter <= sqrtPriceLimit");
        } else {
            // If it's equal or above the upper price or disabled by setting the limit to 0, we don't apply the limit
            (amount0Out, amount1InAfter, sqrtPriceAfter) =
                quoteExactInputOneForZero(liquidity, sqrtCurrent, sqrtPriceUpper, amount1In);

            // TODO: Invariant, remove after testing
            require(amount1InAfter == amount1In, "INVARIANT: amount1InAfter == amount1In");
        }
    }

    function quoteExactInputOneForZero(
        uint128 liquidity,
        uint160 sqrtCurrent,
        uint160 sqrtPriceUpper,
        uint256 amount1In
    ) internal pure returns (uint256 amount0Out, uint256 amount1InAfter, uint160 sqrtPriceAfter) {
        if (liquidity == 0 || amount1In == 0) return (0, 0, sqrtCurrent);
        if (sqrtPriceUpper <= sqrtCurrent) revert InvalidVirtualRange();

        // Use roundUp=true to get the actual max amount needed to reach sqrtPriceUpper
        uint256 maxAmount1 = SqrtPriceMath.getAmount1Delta(sqrtCurrent, sqrtPriceUpper, liquidity, true);
        
        if (amount1In >= maxAmount1) {
            // Limit reached - price goes exactly to sqrtPriceUpper
            sqrtPriceAfter = sqrtPriceUpper;
            amount1InAfter = maxAmount1;
        } else {
            // Normal case - calculate price based on input amount
            sqrtPriceAfter = SqrtPriceMath.getNextSqrtPriceFromInput(sqrtCurrent, liquidity, amount1In, false);
            amount1InAfter = amount1In;
        }
        
        amount0Out = SqrtPriceMath.getAmount0Delta(sqrtCurrent, sqrtPriceAfter, liquidity, false);

        // TODO: Invariant, remove after testing
        require(sqrtPriceAfter <= sqrtPriceUpper, "INVARIANT: sqrtPriceAfter <= sqrtPriceUpper");
    }

     function quoteExactOutputOneForZeroWithLimit(
        uint128 liquidity,
        uint160 sqrtCurrent,
        uint160 sqrtPriceUpper,
        uint160 sqrtPriceLimit,
        uint256 amount0Out
    ) internal pure returns (uint256 amount1In, uint256 amount0OutAfter, uint160 sqrtPriceAfter) {
        if (sqrtPriceLimit <= sqrtCurrent && sqrtPriceLimit != 0) revert InvalidSqrtPriceLimit();

        if (sqrtPriceLimit < sqrtPriceUpper && sqrtPriceLimit != 0) {
            // If the limit is below the highest price and above the virtual price, we apply the limit
            (amount1In, amount0OutAfter, sqrtPriceAfter) =
                quoteExactOutputOneForZero(liquidity, sqrtCurrent, sqrtPriceLimit, amount0Out);

            // TODO: Invariant, remove after testing
            // For oneForZero, price increases, so sqrtPriceAfter must be <= sqrtPriceLimit
            require(sqrtPriceAfter <= sqrtPriceLimit, "INVARIANT: sqrtPriceAfter <= sqrtPriceLimit");
        } else {
            // If it's equal or above the upper price or disabled by setting the limit to 0, we don't apply the limit
            (amount1In, amount0OutAfter, sqrtPriceAfter) =
                quoteExactOutputOneForZero(liquidity, sqrtCurrent, sqrtPriceUpper, amount0Out);

            // TODO: Invariant, remove after testing
            require(amount0OutAfter == amount0Out, "INVARIANT: amount0OutAfter == amount0Out");
        }
    }

    function quoteExactOutputOneForZero(
        uint128 liquidity,
        uint160 sqrtCurrent,
        uint160 sqrtPriceUpper,
        uint256 amount0Out
    ) internal pure returns (uint256 amount1In, uint256 amount0OutAfter, uint160 sqrtPriceAfter) {
        if (liquidity == 0 || amount0Out == 0) return (0, 0, sqrtCurrent);
        if (sqrtPriceUpper <= sqrtCurrent) revert InvalidVirtualRange();

        // Use roundUp=true to get the actual max output available up to sqrtPriceUpper
        uint256 maxAmount0 = SqrtPriceMath.getAmount0Delta(sqrtCurrent, sqrtPriceUpper, liquidity, true);
        
        if (amount0Out >= maxAmount0) {
            // Limit reached - price goes exactly to sqrtPriceUpper
            sqrtPriceAfter = sqrtPriceUpper;
            amount0OutAfter = maxAmount0;
        } else {
            // Normal case - calculate price based on output amount
            sqrtPriceAfter = SqrtPriceMath.getNextSqrtPriceFromOutput(sqrtCurrent, liquidity, amount0Out, false);
            amount0OutAfter = amount0Out;
        }
        
        amount1In = SqrtPriceMath.getAmount1Delta(sqrtCurrent, sqrtPriceAfter, liquidity, true);

        // TODO: Invariant, remove after testing
        require(sqrtPriceAfter <= sqrtPriceUpper, "INVARIANT: sqrtPriceAfter <= sqrtPriceUpper");
    }
}
