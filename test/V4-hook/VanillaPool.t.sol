// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {Test, console} from "forge-std/Test.sol";

import {Deployers} from "../Helpers/utils/Deployers.sol";
import {EasyPosm} from "../Helpers/utils/libraries/EasyPosm.sol";

import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {PoolId, PoolIdLibrary} from "@uniswap/v4-core/src/types/PoolId.sol";
import {Currency} from "@uniswap/v4-core/src/types/Currency.sol";
import {IHooks} from "@uniswap/v4-core/src/interfaces/IHooks.sol";
import {IPoolManager} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {StateLibrary} from "@uniswap/v4-core/src/libraries/StateLibrary.sol";
import {TickMath} from "@uniswap/v4-core/src/libraries/TickMath.sol";
import {FullMath} from "@uniswap/v4-core/src/libraries/FullMath.sol";
import {LiquidityAmounts} from "@uniswap/v4-core/test/utils/LiquidityAmounts.sol";
import {BalanceDelta} from "@uniswap/v4-core/src/types/BalanceDelta.sol";

import {MockERC20} from "solmate/src/test/utils/mocks/MockERC20.sol";
import {Constants} from "@uniswap/v4-core/test/utils/Constants.sol";

import {IPositionManager} from "@uniswap/v4-periphery/src/interfaces/IPositionManager.sol";

contract VanillaPoolTest is Test, Deployers {
    using EasyPosm for IPositionManager;
    using PoolIdLibrary for PoolKey;
    using StateLibrary for IPoolManager;

    uint24 internal constant FEE = 3000; // 0.3%
    int24 internal constant CUSTOM_TICK_SPACING = 60;
    int24 internal constant LOWER_TICK = 0;
    int24 internal constant UPPER_TICK = 900;
    uint128 internal constant LIQUIDITY = 1e18;
    uint256 internal constant FEE_DENOMINATOR = 1_000_000;

    PoolKey internal poolKey;
    PoolId internal poolId;
    Currency internal currency0;
    Currency internal currency1;
    MockERC20 internal token0;
    MockERC20 internal token1;
    address internal trader;
    uint160 internal sqrtLowerX96;
    uint160 internal sqrtUpperX96;

    function setUp() public {
        deployArtifacts();
        (currency0, currency1) = deployCurrencyPair();
        token0 = MockERC20(Currency.unwrap(currency0));
        token1 = MockERC20(Currency.unwrap(currency1));

        token0.approve(address(positionManager), type(uint256).max);
        token1.approve(address(positionManager), type(uint256).max);
        token0.approve(address(poolManager), type(uint256).max);
        token1.approve(address(poolManager), type(uint256).max);
        token0.approve(address(swapRouter), type(uint256).max);
        token1.approve(address(swapRouter), type(uint256).max);

        poolKey = PoolKey(currency0, currency1, FEE, CUSTOM_TICK_SPACING, IHooks(address(0)));
        poolId = poolKey.toId();

        sqrtLowerX96 = TickMath.getSqrtPriceAtTick(LOWER_TICK);
        sqrtUpperX96 = TickMath.getSqrtPriceAtTick(UPPER_TICK);
        poolManager.initialize(poolKey, sqrtLowerX96);

        trader = makeAddr("TRADER");
        token0.mint(trader, 10_000_000 ether);
        token1.mint(trader, 10_000_000 ether);
        vm.startPrank(trader);
        token0.approve(address(swapRouter), type(uint256).max);
        token1.approve(address(swapRouter), type(uint256).max);
        token0.approve(address(poolManager), type(uint256).max);
        token1.approve(address(poolManager), type(uint256).max);
        vm.stopPrank();
    }

    function test_SwapAcrossRangeConsumesLiquidityAndReportsCost() public {
        uint256 seededToken0 = _addLiquidity(LIQUIDITY);
        assertGt(seededToken0, 0, "liquidity mint should deposit token0");

        uint256 netToken1Needed = LiquidityAmounts.getAmount1ForLiquidity(
            sqrtLowerX96,
            sqrtUpperX96,
            LIQUIDITY
        );
        assertGt(netToken1Needed, 0, "expected non-zero token1 requirement");

        uint256 grossToken1Input = _grossUpForFee(netToken1Needed, FEE);

        (uint160 sqrtBefore, int24 tickBefore,,) = StateLibrary.getSlot0(poolManager, poolId);
        uint256 traderToken0Before = token0.balanceOf(trader);
        uint256 traderToken1Before = token1.balanceOf(trader);

        vm.startPrank(trader);
        vm.startSnapshotGas("swap");
        BalanceDelta swapDelta = swapRouter.swapExactTokensForTokens({
            amountIn: grossToken1Input,
            amountOutMin: 0,
            zeroForOne: false,
            poolKey: poolKey,
            hookData: Constants.ZERO_BYTES,
            receiver: trader,
            deadline: block.timestamp + 1
        });
        uint256 gasUsed = vm.stopSnapshotGas();
        console.log("Gas used:", gasUsed);
        vm.stopPrank();

        // BalanceDelta is expressed from the trader's perspective when calling the router
        assertGt(swapDelta.amount0(), 0, "trader should receive token0");
        assertLt(swapDelta.amount1(), 0, "trader should spend token1");

        uint256 traderToken1Spent = traderToken1Before - token1.balanceOf(trader);
        uint256 traderToken0Received = token0.balanceOf(trader) - traderToken0Before;
        assertEq(traderToken1Spent, grossToken1Input, "trader should spend the requested input");
        assertGt(traderToken0Received, 0, "swap should yield token0");
        assertApproxEqAbs(traderToken0Received, seededToken0, 10, "swap should drain all seeded token0");

        uint256 swapCost = traderToken1Spent - netToken1Needed;
        assertGt(swapCost, 0, "swap cost equals the fee paid in token1");

        (uint160 sqrtPriceX96, int24 currentTick,, uint24 lpFee) = StateLibrary.getSlot0(poolManager, poolId);
        assertEq(lpFee, FEE, "pool fee should remain 0.3%");
        assertGe(currentTick, UPPER_TICK - 1, "price should approach upper tick");
        assertApproxEqAbs(sqrtPriceX96, sqrtUpperX96, 1e12, "sqrt price should reach the upper boundary");

        emit log_named_uint("Trader token0 before", traderToken0Before);
        emit log_named_uint("Trader token0 after", token0.balanceOf(trader));
        emit log_named_uint("Trader token1 before", traderToken1Before);
        emit log_named_uint("Trader token1 after", token1.balanceOf(trader));
        emit log_named_int("Pool tick before", tickBefore);
        emit log_named_int("Pool tick after", currentTick);
        emit log_named_uint("Pool sqrt price before", sqrtBefore);
        emit log_named_uint("Pool sqrt price after", sqrtPriceX96);
    }

    function _addLiquidity(uint128 liquidity) internal returns (uint256 amount0Deposited) {
        (, BalanceDelta delta) = positionManager.mint(
            poolKey,
            LOWER_TICK,
            UPPER_TICK,
            liquidity,
            type(uint256).max,
            type(uint256).max,
            address(this),
            block.timestamp + 1,
            Constants.ZERO_BYTES
        );

        amount0Deposited = _abs(delta.amount0());
        uint256 amount1Deposited = _abs(delta.amount1());
        assertEq(amount1Deposited, 0, "price at lower tick should not require token1");
    }

    function _grossUpForFee(uint256 netAmount, uint24 fee) internal pure returns (uint256) {
        uint256 denominator = FEE_DENOMINATOR - fee;
        return FullMath.mulDivRoundingUp(netAmount, FEE_DENOMINATOR, denominator);
    }

    function _abs(int128 value) internal pure returns (uint256) {
        return value >= 0 ? uint256(uint128(value)) : uint256(uint128(-value));
    }
}
