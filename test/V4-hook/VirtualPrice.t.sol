// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import "forge-std/Test.sol";
import {console} from "forge-std/console.sol";

import {VirtualPrice, VirtualPriceLibrary} from "src/v4-hook/lib/VirtualPrice.sol";
import {LiquidityAmounts} from "@uniswap/v4-core/test/utils/LiquidityAmounts.sol";
import {FullMath} from "@uniswap/v4-core/src/libraries/FullMath.sol";
import {TickMath} from "@uniswap/v4-core/src/libraries/TickMath.sol";

contract VirtualPriceTest is Test {
    function test_VirtualPrice_ClampLiquidity0MatchesAmount0Portion() public {
        int24 tickLower = -600;
        int24 tickUpper = 600;
        int24 virtualTick = -120;
        uint128 liquidity = 1_000_000_000_000;

        uint160 sqrtLower = TickMath.getSqrtPriceAtTick(tickLower);
        uint160 sqrtUpper = TickMath.getSqrtPriceAtTick(tickUpper);
        uint160 sqrtVirtual = TickMath.getSqrtPriceAtTick(virtualTick);

        uint256 amount0Full = LiquidityAmounts.getAmount0ForLiquidity(sqrtLower, sqrtUpper, liquidity);
        uint256 amount0Partial = LiquidityAmounts.getAmount0ForLiquidity(sqrtLower, sqrtVirtual, liquidity);

        VirtualPrice memory virtualPrice = VirtualPrice({timestamp: 0, virtualSqrtPriceX96: sqrtVirtual});
        uint128 clamped = VirtualPriceLibrary.clampLiquidity0(virtualPrice, uint128(amount0Full), tickLower, tickUpper);
        
        assertEq(clamped, amount0Partial, "token0 amounts mismatch");
    }

    function test_VirtualPrice_ClampLiquidity1MatchesAmount1Portion() public {
        int24 tickLower = -480;
        int24 tickUpper = 720;
        int24 virtualTick = 300;
        uint128 liquidity = 5_000_000_000_000;

        uint160 sqrtLower = TickMath.getSqrtPriceAtTick(tickLower);
        uint160 sqrtUpper = TickMath.getSqrtPriceAtTick(tickUpper);
        uint160 sqrtVirtual = TickMath.getSqrtPriceAtTick(virtualTick);

        uint256 amount1Full = LiquidityAmounts.getAmount1ForLiquidity(sqrtLower, sqrtUpper, liquidity);
        uint256 amount1Partial = LiquidityAmounts.getAmount1ForLiquidity(sqrtVirtual, sqrtUpper, liquidity);

        VirtualPrice memory virtualPrice = VirtualPrice({timestamp: 0, virtualSqrtPriceX96: sqrtVirtual});
        uint128 clamped = VirtualPriceLibrary.clampLiquidity1(virtualPrice, uint128(amount1Full), tickLower, tickUpper);

        assertEq(clamped, amount1Partial, "token1 amounts mismatch");
    }
}
