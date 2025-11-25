// // SPDX-License-Identifier: MIT
// pragma solidity ^0.8.26;

// import "forge-std/Test.sol";

// import {VirtualPrice, VirtualPriceLibrary} from "src/v4-hook/lib/VirtualPrice.sol";
// import {LiquidityAmounts} from "@uniswap/v4-core/test/utils/LiquidityAmounts.sol";
// import {TickMath} from "@uniswap/v4-core/src/libraries/TickMath.sol";
// import {StateLibrary} from "@uniswap/v4-core/src/libraries/StateLibrary.sol";
// import {SqrtPriceMath} from "@uniswap/v4-core/src/libraries/SqrtPriceMath.sol";
// import {FullMath} from "@uniswap/v4-core/src/libraries/FullMath.sol";
// import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
// import {PoolId, PoolIdLibrary} from "@uniswap/v4-core/src/types/PoolId.sol";
// import {IHooks} from "@uniswap/v4-core/src/interfaces/IHooks.sol";
// import {BalanceDelta, toBalanceDelta} from "@uniswap/v4-core/src/types/BalanceDelta.sol";
// import {Currency} from "@uniswap/v4-core/src/types/Currency.sol";
// import {Constants} from "@uniswap/v4-core/test/utils/Constants.sol";
// import {MockERC20} from "solmate/src/test/utils/mocks/MockERC20.sol";
// import {Actions} from "@uniswap/v4-periphery/src/libraries/Actions.sol";
// import {SafeCast} from "@uniswap/v4-core/src/libraries/SafeCast.sol";
// import {FixedPoint128} from "@uniswap/v4-core/src/libraries/FixedPoint128.sol";
// import {Position} from "@uniswap/v4-core/src/libraries/Position.sol";

// import {Deployers} from "../Helpers/utils/Deployers.sol";
// import {TickAlignment} from "src/v4-hook/lib/TickAlignment.sol";

// contract VirtualPriceTest is Test, Deployers {
//     using PoolIdLibrary for PoolKey;
//     using SafeCast for int256;

//     int24 internal constant TEST_TICK_SPACING = 60;
//     int24 internal constant INITIAL_TICK = 0;
//     uint128 internal constant TEST_LIQUIDITY = 1e18;
//     uint24 internal constant TEST_FEE = 3000;


//     PoolKey internal poolKey;
//     PoolId internal poolId;
//     Currency internal currency0;
//     Currency internal currency1;
//     MockERC20 internal token0;
//     MockERC20 internal token1;
//     address internal trader;

//     function setUp() public {
//         deployArtifacts();
//         (currency0, currency1) = deployCurrencyPair();
//         token0 = MockERC20(Currency.unwrap(currency0));
//         token1 = MockERC20(Currency.unwrap(currency1));

//         token0.mint(address(this), 10_000_000 ether);
//         token1.mint(address(this), 10_000_000 ether);
//         token0.approve(address(positionManager), type(uint256).max);
//         token1.approve(address(positionManager), type(uint256).max);
//         token0.approve(address(swapRouter), type(uint256).max);
//         token1.approve(address(swapRouter), type(uint256).max);
//         token0.approve(address(poolManager), type(uint256).max);
//         token1.approve(address(poolManager), type(uint256).max);

//         trader = makeAddr("TRADER");
//         token0.mint(trader, 10_000_000 ether);
//         token1.mint(trader, 10_000_000 ether);
//         vm.startPrank(trader);
//         token0.approve(address(swapRouter), type(uint256).max);
//         token1.approve(address(swapRouter), type(uint256).max);
//         token0.approve(address(poolManager), type(uint256).max);
//         token1.approve(address(poolManager), type(uint256).max);
//         vm.stopPrank();
//         token0.approve(address(poolManager), type(uint256).max);
//         token1.approve(address(poolManager), type(uint256).max);
//         token0.approve(address(positionManager), type(uint256).max);
//         token1.approve(address(positionManager), type(uint256).max);

//         token0.approve(trader, type(uint256).max);
//         token1.approve(trader, type(uint256).max);
//         token0.mint(trader, 10_000_000 ether);
//         token1.mint(trader, 10_000_000 ether);
//         vm.startPrank(trader);
//         token0.approve(address(swapRouter), type(uint256).max);
//         token1.approve(address(swapRouter), type(uint256).max);
//         token0.approve(address(poolManager), type(uint256).max);
//         token1.approve(address(poolManager), type(uint256).max);
//         token0.approve(address(positionManager), type(uint256).max);
//         token1.approve(address(positionManager), type(uint256).max);
//         vm.stopPrank();

//         poolKey = PoolKey(currency0, currency1, TEST_FEE, TEST_TICK_SPACING, IHooks(address(0)));
//         poolId = poolKey.toId();
//         uint160 initialSqrtPrice = TickMath.getSqrtPriceAtTick(INITIAL_TICK);
//         poolManager.initialize(poolKey, initialSqrtPrice);
//     }

//     function test_VirtualPrice_ClampLiquidity0MatchesAmount0Portion() public {
//         int24 tickLower = -600;
//         int24 tickUpper = 600;
//         int24 virtualTick = -120;
//         uint128 liquidity = 1_000_000_000_000;

//         uint160 sqrtLower = TickMath.getSqrtPriceAtTick(tickLower);
//         uint160 sqrtUpper = TickMath.getSqrtPriceAtTick(tickUpper);
//         uint160 sqrtVirtual = TickMath.getSqrtPriceAtTick(virtualTick);

//         uint256 amount0Full = LiquidityAmounts.getAmount0ForLiquidity(sqrtLower, sqrtUpper, liquidity);
//         uint256 amount0Partial = LiquidityAmounts.getAmount0ForLiquidity(sqrtLower, sqrtVirtual, liquidity);

//         VirtualPrice memory virtualPrice = VirtualPrice({timestamp: 0, virtualSqrtPriceX96: sqrtVirtual});
//         uint128 clamped = VirtualPriceLibrary.clampLiquidity0(virtualPrice, uint128(amount0Full), tickLower, tickUpper);
        
//         assertEq(clamped, amount0Partial, "token0 amounts mismatch");
//     }

//     // function test_VirtualPrice_ClampLiquidity1MatchesAmount1Portion() public {
//     //     int24 tickLower = -480;
//     //     int24 tickUpper = 720;
//     //     int24 virtualTick = 300;
//     //     uint128 liquidity = 5_000_000_000_000;

//     //     uint160 sqrtLower = TickMath.getSqrtPriceAtTick(tickLower);
//     //     uint160 sqrtUpper = TickMath.getSqrtPriceAtTick(tickUpper);
//     //     uint160 sqrtVirtual = TickMath.getSqrtPriceAtTick(virtualTick);

//     //     uint256 amount1Full = LiquidityAmounts.getAmount1ForLiquidity(sqrtLower, sqrtUpper, liquidity);
//     //     uint256 amount1Partial = LiquidityAmounts.getAmount1ForLiquidity(sqrtVirtual, sqrtUpper, liquidity);

//     //     VirtualPrice memory virtualPrice = VirtualPrice({timestamp: 0, virtualSqrtPriceX96: sqrtVirtual});
//     //     uint128 clamped = VirtualPriceLibrary.clampLiquidity1(virtualPrice, uint128(amount1Full), tickLower, tickUpper);

//     //     assertEq(clamped, amount1Partial, "token1 amounts mismatch");
//     // }

//     // function test_VirtualPriceClampMatchesRealPoolAfterSwap() public {
//     //     int24 tickLower = 60;
//     //     int24 tickUpper = 180;

//     //     uint160 sqrtLower = TickMath.getSqrtPriceAtTick(tickLower);
//     //     uint160 sqrtUpper = TickMath.getSqrtPriceAtTick(tickUpper);
//     //     uint256 mintedToken0Theory = LiquidityAmounts.getAmount0ForLiquidity(sqrtLower, sqrtUpper, TEST_LIQUIDITY);
//     //     uint256 token1Capacity = LiquidityAmounts.getAmount1ForLiquidity(sqrtLower, sqrtUpper, TEST_LIQUIDITY);

//     //     uint256 tokenId;
//     //     {
//     //         BalanceDelta mintDelta;
//     //         (tokenId, mintDelta) = _mintPosition(tickLower, tickUpper, TEST_LIQUIDITY);
//     //         assertEq(_abs(mintDelta.amount1()), 0, "position should start with token0 only");
//     //     }

//     //     uint256 targetNetAmount = _swapAmountForTargetTick(120);
//     //     uint256 targetGrossAmount = _grossAmountForNet(targetNetAmount);
//     //     swapRouter.swapExactTokensForTokens(
//     //         targetGrossAmount, 0, false, poolKey, bytes(""), address(this), block.timestamp + 1
//     //     );

//     //     (, int24 currentTick,,) = StateLibrary.getSlot0(poolManager, poolId);
//     //     assertTrue(currentTick >= tickLower && currentTick < tickUpper, "tick not inside range");

//     //     (uint160 sqrtPriceX96,,,) = StateLibrary.getSlot0(poolManager, poolId);
//     //     (uint256 expectedToken0, uint256 expectedToken1) = _expectedPositionBalances(
//     //         tokenId, tickLower, tickUpper, sqrtPriceX96, mintedToken0Theory, token1Capacity
//     //     );

//     //     BalanceDelta burnDelta = _decreasePosition(tokenId, TEST_LIQUIDITY);

//     //     uint256 actualToken0 = _abs(burnDelta.amount0());
//     //     uint256 actualToken1 = _abs(burnDelta.amount1());

//     //     assertEq(actualToken0, expectedToken0, "token0 mismatch vs clamp");
//     //     assertEq(actualToken1, expectedToken1, "token1 mismatch vs clamp");
//     // }

//     // function test_VirtualPriceClampZeroForOneNearUpperBound() public {
//     //     // Band [-180, -60] with virtual price barely below the upper bound (-61)
//     //     int24 tickLower = -180;
//     //     int24 tickUpper = -60;
//     //     int24 virtualTick = -61;

//     //     uint128 uniswapLiquidity = uint128(200 ether);
//     //     uint160 sqrtLower = TickMath.getSqrtPriceAtTick(tickLower);
//     //     uint160 sqrtUpper = TickMath.getSqrtPriceAtTick(tickUpper);
//     //     uint160 sqrtVirtual = TickMath.getSqrtPriceAtTick(virtualTick);

//     //     // Token1 notion for the whole band and for the remaining band after virtual price shift
//     //     uint256 amount1Full = LiquidityAmounts.getAmount1ForLiquidity(sqrtLower, sqrtUpper, uniswapLiquidity);
//     //     uint256 amount1Partial = LiquidityAmounts.getAmount1ForLiquidity(sqrtVirtual, sqrtUpper, uniswapLiquidity);

//     //     VirtualPrice memory virtualPrice = VirtualPrice({timestamp: 0, virtualSqrtPriceX96: sqrtVirtual});
//     //     uint128 clamped = VirtualPriceLibrary.clampLiquidity1(virtualPrice, uint128(amount1Full), tickLower, tickUpper);

//     //     assertApproxEqAbs(clamped, amount1Partial, 1, "clamp should match remaining token1 capacity");
//     //     assertGt(clamped, 0, "clamped amount should remain positive");
//     // }

//     function _expectedPositionBalances(
//         uint256 tokenId,
//         int24 tickLower,
//         int24 tickUpper,
//         uint160 sqrtPriceX96,
//         uint256 mintedToken0Theory,
//         uint256 token1Capacity
//     ) private view returns (uint256 expectedToken0, uint256 expectedToken1) {
//         (uint256 fee0, uint256 fee1) = _accruedFees(tokenId, tickLower, tickUpper);
//         VirtualPrice memory vp = VirtualPrice({timestamp: 0, virtualSqrtPriceX96: sqrtPriceX96});
//         uint256 consumedToken0 =
//             VirtualPriceLibrary.clampLiquidity0(vp, mintedToken0Theory, tickLower, tickUpper, true);
//         uint256 remainingToken1Capacity =
//             VirtualPriceLibrary.clampLiquidity1(vp, token1Capacity, tickLower, tickUpper, true);
//         expectedToken0 = mintedToken0Theory - consumedToken0 + fee0;
//         expectedToken1 = token1Capacity - remainingToken1Capacity + fee1;
//     }

//     function _mintPosition(int24 tickLower, int24 tickUpper, uint128 liquidity)
//         internal
//         returns (uint256 tokenId, BalanceDelta delta)
//     {
//         uint160 sqrtLower = TickMath.getSqrtPriceAtTick(tickLower);
//         uint160 sqrtUpper = TickMath.getSqrtPriceAtTick(tickUpper);
//         (uint160 sqrtCurrent,,,) = StateLibrary.getSlot0(poolManager, poolId);

//         (uint256 amount0Max, uint256 amount1Max) =
//             LiquidityAmounts.getAmountsForLiquidity(sqrtCurrent, sqrtLower, sqrtUpper, liquidity);
//         amount0Max += 1;
//         amount1Max += 1;

//         bytes memory actions = abi.encodePacked(
//             uint8(Actions.MINT_POSITION), uint8(Actions.SETTLE_PAIR), uint8(Actions.SWEEP), uint8(Actions.SWEEP)
//         );
//         bytes[] memory params = new bytes[](4);
//         params[0] = abi.encode(
//             poolKey,
//             tickLower,
//             tickUpper,
//             liquidity,
//             uint128(amount0Max),
//             uint128(amount1Max),
//             address(this),
//             bytes("")
//         );
//         params[1] = abi.encode(currency0, currency1);
//         params[2] = abi.encode(currency0, address(this));
//         params[3] = abi.encode(currency1, address(this));

//         uint256 balance0Before = token0.balanceOf(address(this));
//         uint256 balance1Before = token1.balanceOf(address(this));

//         tokenId = positionManager.nextTokenId();
//         positionManager.modifyLiquidities(abi.encode(actions, params), block.timestamp + 1);

//         int256 diff0 = int256(int256(token0.balanceOf(address(this))) - int256(balance0Before));
//         int256 diff1 = int256(int256(token1.balanceOf(address(this))) - int256(balance1Before));
//         int128 delta0 = diff0.toInt128();
//         int128 delta1 = diff1.toInt128();
//         delta = toBalanceDelta(delta0, delta1);
//     }

//     function _decreasePosition(uint256 tokenId, uint128 liquidity) internal returns (BalanceDelta delta) {
//         bytes memory actions = abi.encodePacked(uint8(Actions.DECREASE_LIQUIDITY), uint8(Actions.TAKE_PAIR));
//         bytes[] memory params = new bytes[](2);
//         params[0] = abi.encode(tokenId, liquidity, uint256(0), uint256(0), bytes(""));
//         params[1] = abi.encode(currency0, currency1, address(this));

//         uint256 balance0Before = token0.balanceOf(address(this));
//         uint256 balance1Before = token1.balanceOf(address(this));

//         positionManager.modifyLiquidities(abi.encode(actions, params), block.timestamp + 1);

//         int256 diff0 = int256(int256(token0.balanceOf(address(this))) - int256(balance0Before));
//         int256 diff1 = int256(int256(token1.balanceOf(address(this))) - int256(balance1Before));
//         int128 delta0 = diff0.toInt128();
//         int128 delta1 = diff1.toInt128();
//         delta = toBalanceDelta(delta0, delta1);
//     }

//     function _abs(int128 value) private pure returns (uint256) {
//         return uint256(uint128(value >= 0 ? value : -value));
//     }

//     function _accruedFees(uint256 tokenId, int24 tickLower, int24 tickUpper) private view returns (uint256 fee0, uint256 fee1) {
//         // Pool positions are owned by PositionManager, keyed by tokenId as salt
//         bytes32 positionKey =
//             Position.calculatePositionKey(address(positionManager), tickLower, tickUpper, bytes32(tokenId));
//         (uint128 liquidity, uint256 feeGrowthInside0LastX128, uint256 feeGrowthInside1LastX128) =
//             StateLibrary.getPositionInfo(poolManager, poolId, positionKey);
//         (uint256 feeGrowthInside0X128, uint256 feeGrowthInside1X128) =
//             StateLibrary.getFeeGrowthInside(poolManager, poolId, tickLower, tickUpper);

//         fee0 = FullMath.mulDiv(feeGrowthInside0X128 - feeGrowthInside0LastX128, liquidity, FixedPoint128.Q128);
//         fee1 = FullMath.mulDiv(feeGrowthInside1X128 - feeGrowthInside1LastX128, liquidity, FixedPoint128.Q128);
//     }

//     function _swapAmountForTargetTick(int24 targetTick) private view returns (uint256) {
//         (uint160 sqrtCurrent,,,) = StateLibrary.getSlot0(poolManager, poolId);
//         uint160 sqrtTarget = TickMath.getSqrtPriceAtTick(targetTick);
//         require(sqrtTarget > sqrtCurrent, "target tick must be above current");
//         return SqrtPriceMath.getAmount1Delta(sqrtCurrent, sqrtTarget, TEST_LIQUIDITY, true);
//     }

//     function _grossAmountForNet(uint256 netAmount) private pure returns (uint256) {
//         if (TEST_FEE == 0) return netAmount;
//         uint256 denominator = 1_000_000 - TEST_FEE;
//         return FullMath.mulDivRoundingUp(netAmount, 1_000_000, denominator);
//     }

//     function _netAmountAfterFee(uint256 grossAmount) private pure returns (uint256) {
//         if (TEST_FEE == 0) return grossAmount;
//         return FullMath.mulDiv(grossAmount, 1_000_000 - TEST_FEE, 1_000_000);
//     }

//     function test_quoteExactInputZeroForOne_matchesPoolSwap() public {
//         int24 tickLower = TickAlignment.nearestUsableTickLower(-800, TEST_TICK_SPACING);
//         int24 tickUpper = TickAlignment.nearestUsableTickUpper(0, TEST_TICK_SPACING);
//         uint128 liquidity = 10_000e18;
//         _mintPosition(tickLower, tickUpper, liquidity);
//         uint160 sqrtLower = TickMath.getSqrtPriceAtTick(tickLower);
//         uint160 sqrtUpper = TickMath.getSqrtPriceAtTick(tickUpper);

//         uint256 warmupAmount0Net = SqrtPriceMath.getAmount0Delta(
//             TickMath.getSqrtPriceAtTick(-50),
//             TickMath.getSqrtPriceAtTick(INITIAL_TICK),
//             liquidity,
//             true
//         );
//         uint256 warmupAmount0 = _grossAmountForNet(warmupAmount0Net);
//         vm.startPrank(trader);
//         swapRouter.swapExactTokensForTokens(warmupAmount0, 0, true, poolKey, bytes(""), trader, block.timestamp + 1);
//         vm.stopPrank();

//         (uint160 sqrtBefore,,,) = StateLibrary.getSlot0(poolManager, poolId);
//         int24 virtualTick = TickMath.getTickAtSqrtPrice(sqrtBefore);
//         assertFalse((virtualTick % TEST_TICK_SPACING) == 0, "pre swap tick should not align with spacing");

//         uint256 maxIn = SqrtPriceMath.getAmount0Delta(sqrtLower, sqrtBefore, liquidity, true);
//         uint256 amountInNet = maxIn / 2;
//         uint256 amountIn = _grossAmountForNet(amountInNet);
//         vm.startPrank(trader);
//         BalanceDelta delta =
//             swapRouter.swapExactTokensForTokens(amountIn, 0, true, poolKey, bytes(""), trader, block.timestamp + 1);
//         vm.stopPrank();

//         (uint160 sqrtAfter,,,) = StateLibrary.getSlot0(poolManager, poolId);
//         _assertQuoteExactInputZeroForOne(liquidity, sqrtLower, sqrtBefore, sqrtAfter, delta, amountIn);
//     }

//     function test_quoteExactOutputZeroForOne_matchesPoolSwap() public {
//         int24 tickLower = TickAlignment.nearestUsableTickLower(-800, TEST_TICK_SPACING);
//         int24 tickUpper = TickAlignment.nearestUsableTickUpper(0, TEST_TICK_SPACING);
//         uint128 liquidity = 10_000e18;
//         _mintPosition(tickLower, tickUpper, liquidity);
//         uint160 sqrtLower = TickMath.getSqrtPriceAtTick(tickLower);
//         uint160 sqrtUpper = TickMath.getSqrtPriceAtTick(tickUpper);

//         // Warm up to move price inside range but off-grid
//         uint256 warmupAmount0Net = SqrtPriceMath.getAmount0Delta(
//             TickMath.getSqrtPriceAtTick(-50),
//             TickMath.getSqrtPriceAtTick(INITIAL_TICK),
//             liquidity,
//             true
//         );
//         uint256 warmupAmount0 = _grossAmountForNet(warmupAmount0Net);
//         vm.startPrank(trader);
//         swapRouter.swapExactTokensForTokens(warmupAmount0, 0, true, poolKey, bytes(""), trader, block.timestamp + 1);
//         vm.stopPrank();

//         (uint160 sqrtBefore,,,) = StateLibrary.getSlot0(poolManager, poolId);
//         int24 virtualTick = TickMath.getTickAtSqrtPrice(sqrtBefore);
//         assertFalse((virtualTick % TEST_TICK_SPACING) == 0, "pre swap tick should not align with spacing");

//         uint256 maxOut = SqrtPriceMath.getAmount1Delta(sqrtBefore, sqrtLower, liquidity, false);
//         uint256 amountOutNet = maxOut / 2;

//         (uint256 quotedAmount0In, uint160 quotedSqrt) =
//             VirtualPriceLibrary.quoteExactOutputZeroForOne(liquidity, sqrtBefore, sqrtLower, amountOutNet);

//         uint256 amountInMax = _grossAmountForNet(quotedAmount0In);
//         vm.startPrank(trader);
//         BalanceDelta delta = swapRouter.swapTokensForExactTokens(
//             amountOutNet, amountInMax, true, poolKey, bytes(""), trader, block.timestamp + 1
//         );
//         vm.stopPrank();

//         (uint160 sqrtAfter,,,) = StateLibrary.getSlot0(poolManager, poolId);

//         uint256 actualAmount0Net = _netAmountAfterFee(_abs(delta.amount0()));
//         assertEq(_abs(delta.amount1()), amountOutNet, "amount1 out mismatch");
//         assertEq(actualAmount0Net, quotedAmount0In, "amount0 in mismatch (net)");
//         assertEq(quotedSqrt, sqrtAfter, "sqrt price mismatch");
//     }

//     // function test_quoteExactInputOneForZero_matchesPoolSwap() public {
//     //     int24 tickLower = TickAlignment.nearestUsableTickLower(0, TEST_TICK_SPACING);
//     //     int24 tickUpper = TickAlignment.nearestUsableTickUpper(800, TEST_TICK_SPACING);
//     //     uint128 liquidity = 10_000e18;
//     //     _mintPosition(tickLower, tickUpper, liquidity);
//     //     uint160 sqrtLower = TickMath.getSqrtPriceAtTick(tickLower);
//     //     uint160 sqrtUpper = TickMath.getSqrtPriceAtTick(tickUpper);

//     //     // Warm up: push price above grid using token1 input
//     //     uint256 warmupAmount1Net = SqrtPriceMath.getAmount1Delta(
//     //         TickMath.getSqrtPriceAtTick(INITIAL_TICK),
//     //         TickMath.getSqrtPriceAtTick(50),
//     //         liquidity,
//     //         true
//     //     );
//     //     uint256 warmupAmount1 = _grossAmountForNet(warmupAmount1Net);
//     //     vm.startPrank(trader);
//     //     swapRouter.swapExactTokensForTokens(warmupAmount1, 0, false, poolKey, bytes(""), trader, block.timestamp + 1);
//     //     vm.stopPrank();

//     //     (uint160 sqrtBefore,,,) = StateLibrary.getSlot0(poolManager, poolId);
//     //     int24 virtualTick = TickMath.getTickAtSqrtPrice(sqrtBefore);
//     //     assertFalse((virtualTick % TEST_TICK_SPACING) == 0, "pre swap tick should not align with spacing");

//     //     uint256 maxIn = SqrtPriceMath.getAmount1Delta(sqrtBefore, sqrtUpper, liquidity, true);
//     //     uint256 amountInNet = maxIn / 2;

//     //     (uint256 quotedAmount0Out, uint160 quotedSqrt) =
//     //         VirtualPriceLibrary.quoteExactInputOneForZero(liquidity, sqrtBefore, sqrtUpper, amountInNet);

//     //     uint256 amountIn = _grossAmountForNet(amountInNet);
//     //     vm.startPrank(trader);
//     //     BalanceDelta delta =
//     //         swapRouter.swapExactTokensForTokens(amountIn, 0, false, poolKey, bytes(""), trader, block.timestamp + 1);
//     //     vm.stopPrank();

//     //     (uint160 sqrtAfter,,,) = StateLibrary.getSlot0(poolManager, poolId);

//     //     uint256 actualAmount1Net = _netAmountAfterFee(_abs(delta.amount1()));
//     //     assertEq(actualAmount1Net, amountInNet, "amount1 in mismatch (net)");
//     //     assertEq(_abs(delta.amount0()), quotedAmount0Out, "amount0 out mismatch");
//     //     assertEq(quotedSqrt, sqrtAfter, "sqrt price mismatch");
//     // }

//     function test_quoteExactOutputOneForZero_matchesPoolSwap() public {
//         int24 tickLower = TickAlignment.nearestUsableTickLower(0, TEST_TICK_SPACING);
//         int24 tickUpper = TickAlignment.nearestUsableTickUpper(800, TEST_TICK_SPACING);
//         uint128 liquidity = 10_000e18;
//         _mintPosition(tickLower, tickUpper, liquidity);
//         uint160 sqrtLower = TickMath.getSqrtPriceAtTick(tickLower);
//         uint160 sqrtUpper = TickMath.getSqrtPriceAtTick(tickUpper);

//         // Warm up: push price above grid using token1 input
//         uint256 warmupAmount1Net = SqrtPriceMath.getAmount1Delta(
//             TickMath.getSqrtPriceAtTick(INITIAL_TICK),
//             TickMath.getSqrtPriceAtTick(50),
//             liquidity,
//             true
//         );
//         uint256 warmupAmount1 = _grossAmountForNet(warmupAmount1Net);
//         vm.startPrank(trader);
//         swapRouter.swapExactTokensForTokens(warmupAmount1, 0, false, poolKey, bytes(""), trader, block.timestamp + 1);
//         vm.stopPrank();

//         (uint160 sqrtBefore,,,) = StateLibrary.getSlot0(poolManager, poolId);
//         int24 virtualTick = TickMath.getTickAtSqrtPrice(sqrtBefore);
//         assertFalse((virtualTick % TEST_TICK_SPACING) == 0, "pre swap tick should not align with spacing");

//         uint256 maxOut = SqrtPriceMath.getAmount0Delta(sqrtBefore, sqrtUpper, liquidity, false);
//         uint256 amountOutNet = maxOut / 2;

//         (uint256 quotedAmount1In, uint160 quotedSqrt) =
//             VirtualPriceLibrary.quoteExactOutputOneForZero(liquidity, sqrtBefore, sqrtUpper, amountOutNet);

//         uint256 amountInMax = _grossAmountForNet(quotedAmount1In);
//         vm.startPrank(trader);
//         BalanceDelta delta = swapRouter.swapTokensForExactTokens(
//             amountOutNet, amountInMax, false, poolKey, bytes(""), trader, block.timestamp + 1
//         );
//         vm.stopPrank();

//         (uint160 sqrtAfter,,,) = StateLibrary.getSlot0(poolManager, poolId);

//         uint256 actualAmount1Net = _netAmountAfterFee(_abs(delta.amount1()));
//         assertEq(_abs(delta.amount0()), amountOutNet, "amount0 out mismatch");
//         assertEq(actualAmount1Net, quotedAmount1In, "amount1 in mismatch (net)");
//         assertEq(quotedSqrt, sqrtAfter, "sqrt price mismatch");
//     }

//     function _assertQuoteExactInputZeroForOne(
//         uint128 liquidity,
//         uint160 sqrtLower,
//         uint160 sqrtBefore,
//         uint160 sqrtAfter,
//         BalanceDelta delta,
//         uint256 amountIn
//     ) private view {
//         uint256 netAmount0In = _netAmountAfterFee(_abs(delta.amount0()));
//         (uint256 quotedAmount1, uint160 quotedSqrt) =
//             VirtualPriceLibrary.quoteExactInputZeroForOne(liquidity, sqrtBefore, sqrtLower, netAmount0In);

//         assertEq(_abs(delta.amount0()), amountIn, "no fees expected");
//         assertEq(quotedSqrt, sqrtAfter, "sqrt price mismatch");
//         assertEq(quotedAmount1, _abs(delta.amount1()), "amount1 mismatch");
//     }
// }
