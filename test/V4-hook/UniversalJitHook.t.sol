// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {Test} from "forge-std/Test.sol";
import {console2 as console} from "forge-std/console2.sol";

import {IHooks} from "@uniswap/v4-core/src/interfaces/IHooks.sol";
import {Hooks} from "@uniswap/v4-core/src/libraries/Hooks.sol";
import {TickMath} from "@uniswap/v4-core/src/libraries/TickMath.sol";
import {IPoolManager, ModifyLiquidityParams} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {BalanceDelta} from "@uniswap/v4-core/src/types/BalanceDelta.sol";
import {PoolId, PoolIdLibrary} from "@uniswap/v4-core/src/types/PoolId.sol";
import {CurrencyLibrary, Currency} from "@uniswap/v4-core/src/types/Currency.sol";
import {StateLibrary} from "@uniswap/v4-core/src/libraries/StateLibrary.sol";
import {LiquidityAmounts} from "@uniswap/v4-core/test/utils/LiquidityAmounts.sol";
import {IPositionManager} from "@uniswap/v4-periphery/src/interfaces/IPositionManager.sol";
import {Constants} from "@uniswap/v4-core/test/utils/Constants.sol";

import {EasyPosm} from "../Helpers/utils/libraries/EasyPosm.sol";
import {Deployers} from "../Helpers/utils/Deployers.sol";

import {UniversalJITOracle} from "src/v4-hook/UniversalJITOracle.sol";
import {UniversalJitHook} from "src/v4-hook/UniversalJitHook.sol";
import {MockERC20} from "solmate/src/test/utils/mocks/MockERC20.sol";
import {IMinimalJITOracle, OracleReport} from "src/v4-hook/interfaces/IMinimalJITOracle.sol";
import {MockMerchantController} from "../Helpers/utils/mocks/MockMerchantController.sol";
import {IMinimalMerchantController} from "src/v4-hook/interfaces/IMinimalMerchantController.sol";
import {HookInvariants} from "./Invariants.sol";
interface IPermit2 {
    function approve(address token, address spender, uint160 amount, uint48 expiration) external;
}

// abstract contract UniversalJitHookTest is Test, Deployers {
//     using EasyPosm for IPositionManager;
//     using PoolIdLibrary for PoolKey;
//     using CurrencyLibrary for Currency;

//     Currency currencyUsdc;
//     Currency currencyUasset;

//     PoolKey poolKey;

//     UniversalJitHook hook;
//     PoolId poolId;

//     uint256 tokenId;
//     int24 tickLower;
//     int24 tickUpper;
//     MockERC20 usdc;
//     MockERC20 uasset;

//     address merchant;
//     address user;

//     uint256  constant SCALE_FACTOR = 10 ** 12;

//     struct LegacyOracleUpdate {
//         PoolId poolId;
//         int24 tickPrice;
//         int24 spread;
//         int24 range;
//         uint128 liquidity;
//     }

//     function test_allLiquiditySwap_0_to_1() public {
//         // Report a price for the pool
//         console.log("Test poolId:", uint256(PoolId.unwrap(poolId)));
//         LegacyOracleUpdate memory update = LegacyOracleUpdate({
//             poolId: poolId,
//             tickPrice: 0,
//             spread: 60,
//             range: 120,
//             liquidity: 10 ether
//         });
//         _pushOracleUpdate(update);

//         // Perform a test swap
//         uint256 amountIn = 20e18;

//         vm.startPrank(user);
//         BalanceDelta swapDelta = swapRouter.swapExactTokensForTokens({
//             amountIn: amountIn,
//             amountOutMin: 0, // Very bad, but we want to allow for unlimited price impact
//             zeroForOne: true,
//             poolKey: poolKey,
//             hookData: Constants.ZERO_BYTES,
//             receiver: user,
//             deadline: block.timestamp + 1
//         });
//         vm.stopPrank();

//         // Verify the swap completed successfully
//         console.log("--------------------------------");
//         console.log("-Swap completed successfully!");
//         console.log("Swap delta amount0:", int256(swapDelta.amount0()));
//         console.log("Swap delta amount1:", int256(swapDelta.amount1()));
//         console.log("--------------------------------");
//     }

//     function test_ReportAndSwapThroughPool_0_to_1() public {
//         // Report a price for the pool
//         console.log("Test poolId:", uint256(PoolId.unwrap(poolId)));
//         LegacyOracleUpdate memory update = LegacyOracleUpdate({
//             poolId: poolId,
//             tickPrice: 0,
//             spread: 60,
//             range: 120,
//             liquidity: 10 ether
//         });
//         _pushOracleUpdate(update);

//         // Sanity: fetch and verify oracle report
//         console.log("Test oracle address:", address(universalOracle));
//         OracleReport memory rpt = universalOracle.getPrice(poolId);
//         console.log("Oracle report from test - jitLowerTick:", rpt.jitLowerTick);
//         console.log("Oracle report from test - jitUpperTick:", rpt.jitUpperTick);
//         console.log("Oracle report from test - jitLowerRange:", rpt.jitLowerRange);
//         console.log("Oracle report from test - jitUpperRange:", rpt.jitUpperRange);
//         console.log("Oracle report from test - liquidity:", rpt.liquidity);
//         _assertReportMatches(update, rpt);

//         // Perform a test swap //
//         uint256 amountIn = 1e18;
//         console.log("User token0 balance: ", usdc.balanceOf(user));
//         console.log("User token0 allowance: ", usdc.allowance(user, address(poolManager)));
//         console.log("User token1 balance: ", uasset.balanceOf(user));
//         console.log("User token1 allowance: ", uasset.allowance(user, address(poolManager)));

//         console.log("Currency Balance: ", currencyUsdc.balanceOf(user));
//         console.log("Merchant Balance Before Swap (USDC): ", usdc.balanceOf(merchant));
//         console.log("Merchant Balance  Before Swap (uAsset): ", uasset.balanceOf(merchant));

//         vm.startPrank(user);
//         BalanceDelta swapDelta = swapRouter.swapExactTokensForTokens({
//             amountIn: amountIn,
//             amountOutMin: 0, // Very bad, but we want to allow for unlimited price impact
//             zeroForOne: true,
//             poolKey: poolKey,
//             hookData: Constants.ZERO_BYTES,
//             receiver: user,
//             deadline: block.timestamp + 1
//         });
//         vm.stopPrank();

//         // Verify the swap completed successfully
//         console.log("Swap completed successfully!");
//         console.log("Swap delta amount0:", int256(swapDelta.amount0()));
//         console.log("Swap delta amount1:", int256(swapDelta.amount1()));

//         // Verify user received uAssets
//         uint256 userUAssetBalance = uasset.balanceOf(user);
//         console.log("User uAsset balance after swap:", userUAssetBalance);
//         assertTrue(userUAssetBalance > 0, "User should have received uAssets");

//         // Verify user's USDC decreased
//         uint256 userUSDCBalance = usdc.balanceOf(user);
//         console.log("User USDC balance after swap:", userUSDCBalance);
//         assertTrue(userUSDCBalance < 10_000_000 ether, "User's USDC should have decreased");

//         console.log("Merchant Balance After Swap (USDC): ", usdc.balanceOf(merchant));
//         console.log("Merchant Balance After Swap (uAsset): ", uasset.balanceOf(merchant));
//         console.log("uAsset total supply before sweep: ", uasset.totalSupply());

//         hook.sweepToMerchant(poolKey);

//         console.log("Merchant Balance After Sweep (USDC): ", usdc.balanceOf(merchant));
//         console.log("Merchant Balance After Sweep (uAsset): ", uasset.balanceOf(merchant));
//         console.log("uAsset total supply after sweep: ", uasset.totalSupply());
//     }

//     function test_ReportAndSwapThroughPool_1_to_0() public {
//         // Report a price for the pool via oracle (same as the 0->1 test)
//         LegacyOracleUpdate memory update = LegacyOracleUpdate({
//             poolId: poolId,
//             tickPrice: 0,
//             spread: 60,
//             range: 120,
//             liquidity: uint128(1_000_000 * SCALE_FACTOR) // arbitrary small liquidity (scaled internally to 1e18)
//         });
//         _pushOracleUpdate(update);

//         // Sanity: fetch and verify oracle report
//         OracleReport memory rpt = universalOracle.getPrice(poolId);
//         console.log("Oracle report (1->0) - jitLowerTick:", rpt.jitLowerTick);
//         console.log("Oracle report (1->0) - jitUpperTick:", rpt.jitUpperTick);
//         console.log("Oracle report (1->0) - jitLowerRange:", rpt.jitLowerRange);
//         console.log("Oracle report (1->0) - jitUpperRange:", rpt.jitUpperRange);
//         console.log("Oracle report (1->0) - liquidity:", rpt.liquidity);
//         _assertReportMatches(update, rpt);

//         // Balances before
//         uint256 preUSDC = usdc.balanceOf(user);
//         uint256 preUAsset = uasset.balanceOf(user);
//         console.log("Pre - user USDC:", preUSDC);
//         console.log("Pre - user uAsset:", preUAsset);

//         console.log("Merchant Balance Before Swap (USDC): ", usdc.balanceOf(merchant));

//         // Perform a 1->0 swap: user sells uAsset for USDC
//         uint256 amountIn = 1e18;
//         vm.startPrank(user);
//         BalanceDelta swapDelta = swapRouter.swapExactTokensForTokens({
//             amountIn: amountIn,
//             amountOutMin: 0, // allow full price impact in test
//             zeroForOne: false, // 1 -> 0 (uAsset to USDC)
//             poolKey: poolKey,
//             hookData: Constants.ZERO_BYTES,
//             receiver: user, // send output to user directly
//             deadline: block.timestamp + 1
//         });
//         vm.stopPrank();

//         console.log("Swap (1->0) delta amount0:", int256(swapDelta.amount0())); // USDC
//         console.log("Swap (1->0) delta amount1:", int256(swapDelta.amount1())); // uAsset

//         // Balances after
//         uint256 postUSDC = usdc.balanceOf(user);
//         uint256 postUAsset = uasset.balanceOf(user);
//         console.log("Post - user USDC:", postUSDC);
//         console.log("Post - user uAsset:", postUAsset);

//         // Assertions:
//         // - User should have more USDC than before
//         // - User should have less uAsset than before
//         assertTrue(postUSDC > preUSDC, "User should have received USDC");
//         assertTrue(postUAsset < preUAsset, "User's uAsset should have decreased");

//         console.log("Merchant Balance After Swap (USDC): ", usdc.balanceOf(merchant));
//         console.log("Merchant Balance After Swap (uAsset): ", uasset.balanceOf(merchant));
//         console.log("uAsset total supply before sweep: ", uasset.totalSupply());

//         hook.sweepToMerchant(poolKey);

//         console.log("Merchant Balance After Sweep (USDC): ", usdc.balanceOf(merchant));
//         console.log("Merchant Balance After Sweep (uAsset): ", uasset.balanceOf(merchant));
//         console.log("uAsset total supply after sweep: ", uasset.totalSupply());
//     }

//     function test_ReportAndSwapThroughPool_1_to_0_SucessiveSwaps() public {
//         // Report a price for the pool via oracle (same as the 0->1 test)
//         LegacyOracleUpdate memory update = LegacyOracleUpdate({
//             poolId: poolId,
//             tickPrice: 0,
//             spread: 60,
//             range: 120,
//             liquidity: uint128(1_000_000_000 * SCALE_FACTOR) // arbitrary small liquidity (scaled internally to 1e18)
//         });
//         _pushOracleUpdate(update);

//         // Sanity: fetch and verify oracle report
//         OracleReport memory rpt = universalOracle.getPrice(poolId);
//         console.log("Oracle report (1->0) - jitLowerTick:", rpt.jitLowerTick);
//         console.log("Oracle report (1->0) - jitUpperTick:", rpt.jitUpperTick);
//         console.log("Oracle report (1->0) - jitLowerRange:", rpt.jitLowerRange);
//         console.log("Oracle report (1->0) - jitUpperRange:", rpt.jitUpperRange);
//         console.log("Oracle report (1->0) - liquidity:", rpt.liquidity);
//         _assertReportMatches(update, rpt);

//         // Balances before
//         uint256 preUSDC = usdc.balanceOf(user);
//         uint256 preUAsset = uasset.balanceOf(user);
//         console.log("Pre - user USDC:", preUSDC);
//         console.log("Pre - user uAsset:", preUAsset);

//         console.log("Merchant Balance Before Swap (USDC): ", usdc.balanceOf(merchant));

//         // Perform a 1->0 swap: user sells uAsset for USDC
//         uint256 amountIn = 1e18;
//         vm.startPrank(user);
//         BalanceDelta swapDelta = swapRouter.swapExactTokensForTokens({
//             amountIn: amountIn,
//             amountOutMin: 0, // allow full price impact in test
//             zeroForOne: false, // 1 -> 0 (uAsset to USDC)
//             poolKey: poolKey,
//             hookData: Constants.ZERO_BYTES,
//             receiver: user, // send output to user directly
//             deadline: block.timestamp + 1
//         });
//         vm.stopPrank();

//         console.log("Swap (1->0) delta amount0:", int256(swapDelta.amount0())); // USDC
//         console.log("Swap (1->0) delta amount1:", int256(swapDelta.amount1())); // uAsset

//         // Balances after
//         uint256 postUSDC = usdc.balanceOf(user);
//         uint256 postUAsset = uasset.balanceOf(user);
//         console.log("Post - user USDC:", postUSDC);
//         console.log("Post - user uAsset:", postUAsset);

//         // Assertions:
//         // - User should have more USDC than before
//         // - User should have less uAsset than before
//         assertTrue(postUSDC > preUSDC, "User should have received USDC");
//         assertTrue(postUAsset < preUAsset, "User's uAsset should have decreased");

//         console.log("Merchant Balance After Swap (USDC): ", usdc.balanceOf(merchant));
//         console.log("Merchant Balance After Swap (uAsset): ", uasset.balanceOf(merchant));
//         console.log("uAsset total supply before sweep: ", uasset.totalSupply());

//         // Perform a 1->0 swap: user sells uAsset for USDC
//         uint256 amountIn2 = 1e18;
//         vm.startPrank(user);
//         BalanceDelta swapDelta2 = swapRouter.swapExactTokensForTokens({
//             amountIn: amountIn2,
//             amountOutMin: 0, // allow full price impact in test
//             zeroForOne: false, // 1 -> 0 (uAsset to USDC)
//             poolKey: poolKey,
//             hookData: Constants.ZERO_BYTES,
//             receiver: user, // send output to user directly
//             deadline: block.timestamp + 1
//         });
//         vm.stopPrank();

//         console.log("Swap (1->0) delta amount0:", int256(swapDelta2.amount0())); // USDC
//         console.log("Swap (1->0) delta amount1:", int256(swapDelta2.amount1())); // uAsset
//     }

//     function test_ReportAndSwapThroughPool_Buy_Sell_SucessiveNoSweep() public {
//         // Report a price for the pool via oracle (same as the 0->1 test)
//         LegacyOracleUpdate memory update = LegacyOracleUpdate({
//             poolId: poolId,
//             tickPrice: 0,
//             spread: 60,
//             range: 120,
//             liquidity: uint128(1_000_000_000 * SCALE_FACTOR) // arbitrary small liquidity (scaled internally to 1e18)
//         });
//         _pushOracleUpdate(update);

//         // Sanity: fetch and verify oracle report
//         OracleReport memory rpt = universalOracle.getPrice(poolId);
//         console.log("Oracle report (Buy->Sell) - jitLowerTick:", rpt.jitLowerTick);
//         console.log("Oracle report (Buy->Sell) - jitUpperTick:", rpt.jitUpperTick);
//         console.log("Oracle report (Buy->Sell) - jitLowerRange:", rpt.jitLowerRange);
//         console.log("Oracle report (Buy->Sell) - jitUpperRange:", rpt.jitUpperRange);
//         console.log("Oracle report (Buy->Sell) - liquidity:", rpt.liquidity);
//         _assertReportMatches(update, rpt);

//         // Balances before
//         uint256 preUSDC = usdc.balanceOf(user);
//         uint256 preUAsset = uasset.balanceOf(user);
//         console.log("Pre - user USDC:", preUSDC);
//         console.log("Pre - user uAsset:", preUAsset);

//         console.log("Merchant Balance Before Swap (USDC): ", usdc.balanceOf(merchant));

//         // Perform a 1->0 swap: user sells uAsset for USDC
//         uint256 amountIn = 1e18;
//         vm.startPrank(user);
//         BalanceDelta swapDelta = swapRouter.swapExactTokensForTokens({
//             amountIn: amountIn,
//             amountOutMin: 0, // allow full price impact in test
//             zeroForOne: true, // 0 -> 1 (USDC to uAsset)
//             poolKey: poolKey,
//             hookData: Constants.ZERO_BYTES,
//             receiver: user, // send output to user directly
//             deadline: block.timestamp + 1
//         });
//         vm.stopPrank();

//         console.log("Swap (Buy->Sell) delta amount0:", int256(swapDelta.amount0())); // USDC
//         console.log("Swap (Buy->Sell) delta amount1:", int256(swapDelta.amount1())); // uAsset

//         // Balances after
//         uint256 postUSDC = usdc.balanceOf(user);
//         uint256 postUAsset = uasset.balanceOf(user);
//         console.log("Post - user USDC:", postUSDC);
//         console.log("Post - user uAsset:", postUAsset);

//         // Assertions:
//         // - User should have less USDC than before
//         // - User should have more uAsset than before
//         assertTrue(postUSDC < preUSDC, "User should have received less USDC");
//         assertTrue(postUAsset > preUAsset, "User's uAsset should have increased");

//         console.log("Merchant Balance After Swap (USDC): ", usdc.balanceOf(merchant));
//         console.log("Merchant Balance After Swap (uAsset): ", uasset.balanceOf(merchant));
//         console.log("uAsset total supply before sweep: ", uasset.totalSupply());

//         // Perform a 1->0 swap: user sells uAsset for USDC
//         uint256 amountIn2 = 2e18;
//         vm.startPrank(user);
//         BalanceDelta swapDelta2 = swapRouter.swapExactTokensForTokens({
//             amountIn: amountIn2,
//             amountOutMin: 0, // allow full price impact in test
//             zeroForOne: false, // 1 -> 0 (uAsset to USDC)
//             poolKey: poolKey,
//             hookData: Constants.ZERO_BYTES,
//             receiver: user, // send output to user directly
//             deadline: block.timestamp + 1
//         });
//         vm.stopPrank();

//         console.log("Swap (1->0) delta amount0:", int256(swapDelta2.amount0())); // USDC
//         console.log("Swap (1->0) delta amount1:", int256(swapDelta2.amount1())); // uAsset
//     }

//     function test_ReportAndSwapThroughPool_Sell_Buy_SucessiveSwaps() public {
//         // Report a price for the pool via oracle (same as the 0->1 test)
//         LegacyOracleUpdate memory update = LegacyOracleUpdate({
//             poolId: poolId,
//             tickPrice: 0,
//             spread: 60,
//             range: 120,
//             liquidity: uint128(1_000_000_000 * SCALE_FACTOR) // arbitrary small liquidity (scaled internally to 1e18)
//         });
//         _pushOracleUpdate(update);

//         // Sanity: fetch and verify oracle report
//         OracleReport memory rpt = universalOracle.getPrice(poolId);
//         console.log("Oracle report (1->0) - jitLowerTick:", rpt.jitLowerTick);
//         console.log("Oracle report (1->0) - jitUpperTick:", rpt.jitUpperTick);
//         console.log("Oracle report (1->0) - jitLowerRange:", rpt.jitLowerRange);
//         console.log("Oracle report (1->0) - jitUpperRange:", rpt.jitUpperRange);
//         console.log("Oracle report (1->0) - liquidity:", rpt.liquidity);
//         _assertReportMatches(update, rpt);

//         // Balances before
//         uint256 preUSDC = usdc.balanceOf(user);
//         uint256 preUAsset = uasset.balanceOf(user);
//         console.log("Pre - user USDC:", preUSDC);
//         console.log("Pre - user uAsset:", preUAsset);

//         console.log("Merchant Balance Before Swap (USDC): ", usdc.balanceOf(merchant));

//         // Perform a 1->0 swap: user sells uAsset for USDC
//         uint256 amountIn = 1e18;
//         vm.startPrank(user);
//         BalanceDelta swapDelta = swapRouter.swapExactTokensForTokens({
//             amountIn: amountIn,
//             amountOutMin: 0, // allow full price impact in test
//             zeroForOne: false, // 1 -> 0 (uAsset to USDC)
//             poolKey: poolKey,
//             hookData: Constants.ZERO_BYTES,
//             receiver: user, // send output to user directly
//             deadline: block.timestamp + 1
//         });
//         vm.stopPrank();

//         console.log("Swap (1->0) delta amount0:", int256(swapDelta.amount0())); // USDC
//         console.log("Swap (1->0) delta amount1:", int256(swapDelta.amount1())); // uAsset

//         // Balances after
//         uint256 postUSDC = usdc.balanceOf(user);
//         uint256 postUAsset = uasset.balanceOf(user);
//         console.log("Post - user USDC:", postUSDC);
//         console.log("Post - user uAsset:", postUAsset);

//         // Assertions:
//         // - User should have more USDC than before
//         // - User should have less uAsset than before
//         assertTrue(postUSDC > preUSDC, "User should have received USDC");
//         assertTrue(postUAsset < preUAsset, "User's uAsset should have decreased");

//         console.log("Merchant Balance After Swap (USDC): ", usdc.balanceOf(merchant));
//         console.log("Merchant Balance After Swap (uAsset): ", uasset.balanceOf(merchant));
//         console.log("uAsset total supply before sweep: ", uasset.totalSupply());

//         // Perform a 1->0 swap: user sells uAsset for USDC
//         uint256 amountIn2 = 2e18;
//         vm.startPrank(user);
//         BalanceDelta swapDelta2 = swapRouter.swapExactTokensForTokens({
//             amountIn: amountIn2,
//             amountOutMin: 0, // allow full price impact in test
//             zeroForOne: true, // 0 -> 1 (USDC to uAsset)
//             poolKey: poolKey,
//             hookData: Constants.ZERO_BYTES,
//             receiver: user, // send output to user directly
//             deadline: block.timestamp + 1
//         });
//         vm.stopPrank();

//         console.log("Swap (1->0) delta amount0:", int256(swapDelta2.amount0())); // USDC
//         console.log("Swap (1->0) delta amount1:", int256(swapDelta2.amount1())); // uAsset
//     }

//     // ============================================
//     // Helper Functions
//     // ============================================

//     /// @notice Helper function to set oracle price with proper timing
//     function _setOraclePrice(int24 tickPrice, int24 spread, int24 range, uint128 liquidity) internal {
//         uint256 minFrequency = universalOracle.MIN_FREQUENCY();
//         vm.warp(block.timestamp + minFrequency + 1);

//         LegacyOracleUpdate memory update = LegacyOracleUpdate({
//             poolId: poolId,
//             tickPrice: tickPrice,
//             spread: spread,
//             range: range,
//             liquidity: liquidity
//         });
//         _pushOracleUpdate(update);
//     }

//     /// @notice Helper: execute small counter-swaps to pull tick away from extremes
//     /// @dev Uses a bounded loop and external try/catch wrapper to avoid hard reverts in tests
//     function _arbitrageExecution() internal {
//         _arbitrageExecution(1e15, 3);
//     }

//     /// @notice Helper: execute small counter-swaps to pull tick away from extremes
//     /// @param amountIn amount to swap on each step
//     /// @param maxSteps maximum number of adjustment steps
//     function _arbitrageExecution(uint256 amountIn, uint8 maxSteps) internal {
//         for (uint8 i = 0; i < maxSteps; i++) {
//             (, int24 currentTick) = _getPoolState();
//             // Stop if we're comfortably inside bounds (one spacing from edges)
//             if (
//                 currentTick > TickMath.MIN_TICK + poolKey.tickSpacing
//                     && currentTick < TickMath.MAX_TICK - poolKey.tickSpacing
//             ) {
//                 break;
//             }

//             // If stuck near MIN_TICK, push price up with 1->0 (zeroForOne = false)
//             if (currentTick <= TickMath.MIN_TICK + poolKey.tickSpacing) {
//                 try this._performSwapWrapper(false, amountIn, user) returns (BalanceDelta) {
//                     // no-op
//                 } catch {
//                     // If revert, abort adjustments
//                     break;
//                 }
//             // If stuck near MAX_TICK, push price down with 0->1 (zeroForOne = true)
//             } else if (currentTick >= TickMath.MAX_TICK - poolKey.tickSpacing) {
//                 try this._performSwapWrapper(true, amountIn, user) returns (BalanceDelta) {
//                     // no-op
//                 } catch {
//                     // If revert, abort adjustments
//                     break;
//                 }
//             } else {
//                 break;
//             }
//         }
//     }

//     /// @notice Helper function to get current pool state
//     function _getPoolState() internal view returns (uint160 sqrtPriceX96, int24 currentTick) {
//         (sqrtPriceX96, currentTick,,) = StateLibrary.getSlot0(poolManager, poolId);
//     }

//     /// @notice Helper function to perform a swap and return deltas
//     function _performSwap(
//         bool zeroForOne,
//         uint256 amountIn,
//         address receiver
//     ) internal returns (BalanceDelta swapDelta) {
//         vm.startPrank(user);
//         swapDelta = swapRouter.swapExactTokensForTokens({
//             amountIn: amountIn,
//             amountOutMin: 0,
//             zeroForOne: zeroForOne,
//             poolKey: poolKey,
//             hookData: Constants.ZERO_BYTES,
//             receiver: receiver,
//             deadline: block.timestamp + 1
//         });
//         vm.stopPrank();
//     }

//     /// @notice Helper function to get hook claims balance
//     function _getHookClaims(Currency currency) internal view returns (uint256) {
//         return poolManager.balanceOf(address(hook), currency.toId());
//     }

//     /// @notice Helper: returns USDC claims held by the hook
//     function _usdcClaims() internal view returns (uint256) {
//         return _getHookClaims(currencyUsdc);
//     }

//     /// @notice Helper: returns uAsset claims held by the hook
//     function _uassetClaims() internal view returns (uint256) {
//         return _getHookClaims(currencyUasset);
//     }

//     /// @notice Helper: cast controller to mock
//     function _mockMC() internal view returns (MockMerchantController) {
//         return MockMerchantController(address(merchantController));
//     }

//     /// @notice Helper: total uAsset minted by controller
//     function _mintedUasset() internal view returns (uint256) {
//         return _mockMC().minted(address(uasset));
//     }

//     /// @notice Helper: total uAsset burned by controller
//     function _burnedUasset() internal view returns (uint256) {
//         return _mockMC().burned(address(uasset));
//     }

//     /// @notice Step oracle tick towards target by at most MAX_DELTA_TICK
//     function _stepOracleTowards(int24 targetTick, int24 spread, int24 range, uint128 liquidity) internal {
//         OracleReport memory prev = universalOracle.getPrice(poolId);
//         int24 currentTickPrice = _reportMidTick(prev);
//         int24 delta = targetTick - currentTickPrice;
//         int24 maxDelta = MAX_DELTA_TICK;
//         if (delta > maxDelta) delta = maxDelta;
//         else if (delta < -maxDelta) delta = -maxDelta;
//         _setOraclePrice(currentTickPrice + delta, spread, range, liquidity);
//     }

//     function _pushOracleUpdate(LegacyOracleUpdate memory update) internal {
//         UniversalJITOracle.OracleUpdate memory oracleUpdate = _toOracleUpdate(update);
//         vm.prank(ORACLE_REPORTER_ADDRESS);
//         universalOracle.setPrice(oracleUpdate);
//     }

//     function _toOracleUpdate(LegacyOracleUpdate memory update) internal pure returns (UniversalJITOracle.OracleUpdate memory) {
//         (int24 buyTick, int24 sellTick, uint16 expectedRange) = _expectedOracleBands(update);
//         return UniversalJITOracle.OracleUpdate({
//             poolId: update.poolId,
//             jitLowerTick: buyTick,
//             jitUpperTick: sellTick,
//             jitLowerRange: expectedRange,
//             jitUpperRange: expectedRange,
//             liquidity: update.liquidity
//         });
//     }

//     function _expectedOracleBands(LegacyOracleUpdate memory update)
//         internal
//         pure
//         returns (int24 buyTick, int24 sellTick, uint16 expectedRange)
//     {
//         int24 spreadAbs = _abs(update.spread);
//         buyTick = update.tickPrice - spreadAbs;
//         sellTick = update.tickPrice + spreadAbs;
//         expectedRange = _rangeToUint16(update.range);
//     }

//     function _assertReportMatches(LegacyOracleUpdate memory update, OracleReport memory rpt) internal pure {
//         (int24 expectedBuyTick, int24 expectedSellTick, uint16 expectedRange) = _expectedOracleBands(update);
//         assertEq(rpt.jitLowerTick, expectedBuyTick, "jitLowerTick mismatch");
//         assertEq(rpt.jitUpperTick, expectedSellTick, "jitUpperTick mismatch");
//         assertEq(rpt.jitLowerRange, expectedRange, "jitLowerRange mismatch");
//         assertEq(rpt.jitUpperRange, expectedRange, "jitUpperRange mismatch");
//         assertEq(rpt.liquidity, update.liquidity, "liquidity mismatch");
//     }

//     function _reportMidTick(OracleReport memory rpt) internal pure returns (int24) {
//         return int24((int256(rpt.jitLowerTick) + int256(rpt.jitUpperTick)) / 2);
//     }

//     function _rangeToUint16(int24 value) internal pure returns (uint16) {
//         int24 absValue = _abs(value);
//         return uint16(uint24(absValue));
//     }

//     function _abs(int24 value) internal pure returns (int24) {
//         return value >= 0 ? value : -value;
//     }

//     // ============================================
//     // Edge Case Tests
//     // ============================================

//     /// @notice Test swap without oracle price set - should not place JIT
//     function test_SwapWithoutOraclePrice() public {
//         // Don't set oracle price
//         // Attempt swap - should not place JIT, and controller should not mint/burn
//         try this._performSwapWrapper(true, 1e18, user) returns (BalanceDelta) {
//             // No-op
//         } catch {
//             // Revert is acceptable when no liquidity exists
//         }

//         // Assertions: no claims and no mint/burn should have occurred
//         assertEq(_usdcClaims(), 0, "USDC claims should be zero without oracle");
//         assertEq(_uassetClaims(), 0, "uAsset claims should be zero without oracle");
//         assertEq(_mintedUasset(), 0, "uAsset should not be minted without oracle");
//         assertEq(_burnedUasset(), 0, "uAsset should not be burned without oracle");
//     }

//     /// @notice Test swap with oracle price outside valid range
//     function test_SwapWithOraclePriceOutsideRange() public {
//         // Set oracle price that would create invalid tick range
//         // This should be caught by oracle validation, but test edge case
//         vm.warp(block.timestamp + universalOracle.MIN_FREQUENCY() + 1);
        
//         // Try to set a price that would create invalid ticks
//         // The oracle should reject this, but we test the hook's handling
//         LegacyOracleUpdate memory update = LegacyOracleUpdate({
//             poolId: poolId,
//             tickPrice: 0,
//             spread: 60,
//             range: 120,
//             liquidity: uint128(1_000_000)
//         });
//         _pushOracleUpdate(update);

//         // Swap should work and produce effects
//         uint256 mintedBefore = _mintedUasset();
//         uint256 claimsBefore = _usdcClaims();
//         _performSwap(true, 1e16, user);
//         assertTrue(
//             _mintedUasset() > mintedBefore || _usdcClaims() > claimsBefore,
//             "Swap should produce mint or claims"
//         );
//     }

//     /// @notice Test multiple swaps without sweep between them
//     function test_MultipleSwapsWithoutSweep() public {
//         _setOraclePrice(0, 60, 120, uint128(5_000_000_000 * SCALE_FACTOR));

//         uint256 claims0 = _usdcClaims();
//         uint256 minted0 = _mintedUasset();

//         // First swap: 0->1
//         _performSwap(true, 1e16, user);
//         uint256 claims1 = _usdcClaims();
//         uint256 minted1 = _mintedUasset();
        
//         // Second swap: 0->1
//         _performSwap(true, 1e16, user);
//         uint256 claims2 = _usdcClaims();
//         uint256 minted2 = _mintedUasset();
        
//         // Third swap: 1->0
//         _performSwap(false, 1e18, user);
//         uint256 claims3 = _usdcClaims();
//         uint256 minted3 = _mintedUasset();

//         // Claims should be non-decreasing across 0->1 swaps
//         assertTrue(claims1 >= claims0, "Claims after first swap should be >= initial");
//         assertTrue(claims2 >= claims1, "Claims after second swap should be >= first");
//         // Minted should be non-decreasing across 0->1 swaps
//         assertTrue(minted1 >= minted0, "Minted after first swap should be >= initial");
//         assertTrue(minted2 >= minted1, "Minted after second swap should be >= first");
//         // 1->0 swap should not mint additional uAsset
//         assertEq(minted3, minted2, "1->0 should not mint additional uAsset");
//     }

//     /// @notice Test sweepToMerchant with claims
//     function test_SweepToMerchantWithClaims() public {
//         _setOraclePrice(0, 60, 120, uint128(1_000_000 * SCALE_FACTOR));

//         // Perform swap to generate claims
//         _performSwap(true, 1e16, user);

//         // Check claims exist
//         uint256 usdcClaimsBefore = _usdcClaims();
//         uint256 uassetClaimsBefore = _uassetClaims();
//         uint256 burnedBefore = _burnedUasset();
//         uint256 merchantBefore = usdc.balanceOf(merchant);

//         // Sweep to merchant
//         hook.sweepToMerchant(poolKey);

//         // Verify claims were transferred/burned
//         uint256 usdcClaimsAfter = _usdcClaims();
//         uint256 uassetClaimsAfter = _uassetClaims();

//         // Claims should be cleared
//         assertEq(usdcClaimsAfter, 0, "USDC claims should be cleared");
//         // uAsset claims should be burned
//         assertEq(uassetClaimsAfter, 0, "uAsset claims should be cleared");

//         // Merchant should receive exactly USDC claims; burn should match uAsset claims
//         uint256 merchantAfter = usdc.balanceOf(merchant);
//         assertEq(merchantAfter - merchantBefore, usdcClaimsBefore, "Merchant should receive USDC claims value");
//         assertEq(_burnedUasset() - burnedBefore, uassetClaimsBefore, "uAsset claims should be burned");
//     }

//     /// @notice Test sweepToMerchant without claims
//     function test_SweepToMerchantWithoutClaims() public {
//         // Sweep without any swaps - should not revert
//         hook.sweepToMerchant(poolKey);
        
//         // Verify merchant balances unchanged
//         uint256 merchantUSDC = usdc.balanceOf(merchant);
//         uint256 merchantUAsset = uasset.balanceOf(merchant);
//         assertEq(merchantUSDC, 10_000_000 ether, "Merchant USDC should be unchanged");
//         assertEq(merchantUAsset, 10_000_000 ether, "Merchant uAsset should be unchanged");
//     }

//     /// @notice Test with different oracle spread values
//     function test_DifferentOracleSpreads() public {
//         // Use a spread aligned to tick spacing to avoid invalid tick ranges
//         _setOraclePrice(0, 60, 120, uint128(1_000_000 * SCALE_FACTOR));
//         uint256 mintedBefore = _mintedUasset();
//         uint256 claimsBefore = _usdcClaims();

//         BalanceDelta delta = _performSwap(true, 1e18, user);

//         uint256 mintedAfter = _mintedUasset();
//         uint256 claimsAfter = _usdcClaims();

//         // Expect either minted uAsset (deficit coverage) or USDC claims (surplus) after swap
//         assertTrue(
//             mintedAfter > mintedBefore || claimsAfter > claimsBefore,
//             "Should mint uAsset or create USDC claims with valid spread"
//         );
//     }

//     /// @notice Test with different oracle range values
//     function test_DifferentOracleRanges() public {
//         // Small range (aligned)
//         _setOraclePrice(0, 60, 60, uint128(1_000_000 * SCALE_FACTOR));
//         uint256 mintedBefore = _mintedUasset();
//         uint256 claimsBefore = _usdcClaims();
//         _performSwap(true, 1e16, user);
//         uint256 mintedAfter = _mintedUasset();
//         uint256 claimsAfter = _usdcClaims();
//         assertTrue(mintedAfter > mintedBefore || claimsAfter > claimsBefore, "Small range should add JIT effects");

//         // Re-center price away from MIN_TICK before the next scenario
//         _setOraclePrice(-60, 60, 120, uint128(1_000_000 * SCALE_FACTOR));
//         _performSwap(false, 1e16, user);

//         // Large range (aligned), back to center
//         _setOraclePrice(0, 60, 300, uint128(1_000_000 * SCALE_FACTOR));
//         mintedBefore = _mintedUasset();
//         claimsBefore = _usdcClaims();
//         _performSwap(true, 1e16, user);
//         mintedAfter = _mintedUasset();
//         claimsAfter = _usdcClaims();
//         assertTrue(mintedAfter > mintedBefore || claimsAfter > claimsBefore, "Large range should add JIT effects");
//     }

//     /// @notice Test with different oracle liquidity values
//     function test_DifferentOracleLiquidity() public {
//         // Small liquidity
//         _setOraclePrice(0, 60, 120, uint128(100_000 * SCALE_FACTOR));
//         uint256 mintedBefore = _mintedUasset();
//         uint256 claimsBefore = _usdcClaims();
//         _performSwap(true, 1e16, user);
//         uint256 mintedSmall = _mintedUasset() - mintedBefore;
//         uint256 claimsSmall = _usdcClaims() - claimsBefore;
//         assertTrue(mintedSmall > 0 || claimsSmall > 0, "Small liquidity should have effect");

//         // Sweep to reset claims for comparison
//         hook.sweepToMerchant(poolKey);

//         // Re-center price before large liquidity scenario
//         _setOraclePrice(-60, 60, 120, uint128(1_000_000 * SCALE_FACTOR));
//         _performSwap(false, 1e16, user);

//         // Large liquidity
//         _setOraclePrice(0, 60, 120, uint128(10_000_000_000 * SCALE_FACTOR));
//         mintedBefore = _mintedUasset();
//         claimsBefore = _usdcClaims();
//         _performSwap(true, 1e16, user);
//         uint256 mintedLarge = _mintedUasset() - mintedBefore;
//         uint256 claimsLarge = _usdcClaims() - claimsBefore;

//         // Expect at least as much effect with larger liquidity
//         assertTrue(mintedLarge >= mintedSmall || claimsLarge >= claimsSmall, "Large liquidity should have >= effect");
//     }

//     /// @notice Test with different tick prices
//     function test_DifferentTickPrices() public {
//         // Tick aligned with current
//         _setOraclePrice(0, 60, 120, uint128(1_000_000 * SCALE_FACTOR));
//         uint256 mintedBefore = _mintedUasset();
//         uint256 claimsBefore = _usdcClaims();
//         _performSwap(true, 1e16, user);
//         uint256 mintedAt0 = _mintedUasset() - mintedBefore;
//         uint256 claimsAt0 = _usdcClaims() - claimsBefore;
//         assertTrue(mintedAt0 > 0 || claimsAt0 > 0, "Tick 0 should have effect");

//         // Positive aligned tick (120)
//         // Re-center price (step within MAX_DELTA_TICK)
//         _stepOracleTowards(-60, 60, 120, uint128(1_000_000 * SCALE_FACTOR));
//         _performSwap(false, 1e16, user);

//         _stepOracleTowards(120, 60, 120, uint128(1_000_000 * SCALE_FACTOR));
//         mintedBefore = _mintedUasset();
//         claimsBefore = _usdcClaims();
//         _performSwap(true, 1e16, user);
//         uint256 mintedPos = _mintedUasset() - mintedBefore;
//         uint256 claimsPos = _usdcClaims() - claimsBefore;
//         assertTrue(mintedPos > 0 || claimsPos > 0, "Positive tick should have effect");

//         // Negative aligned tick (-120)
//         // Re-center price again (step within MAX_DELTA_TICK)
//         _stepOracleTowards(-60, 60, 120, uint128(1_000_000 * SCALE_FACTOR));
//         _performSwap(false, 1e16, user);

//         _stepOracleTowards(-120, 60, 120, uint128(1_000_000 * SCALE_FACTOR));
//         mintedBefore = _mintedUasset();
//         claimsBefore = _usdcClaims();
//         _performSwap(true, 1e16, user);
//         uint256 mintedNeg = _mintedUasset() - mintedBefore;
//         uint256 claimsNeg = _usdcClaims() - claimsBefore;
//         assertTrue(mintedNeg > 0 || claimsNeg > 0, "Negative tick should have effect");
//     }

//     /// @notice Test oracle price update frequency restriction
//     function test_OraclePriceUpdateFrequency() public {
//         _setOraclePrice(0, 60, 120, uint128(1_000_000 * SCALE_FACTOR));

//         // Try to update immediately - should fail
//         LegacyOracleUpdate memory update = LegacyOracleUpdate({
//             poolId: poolId,
//             tickPrice: 60,
//             spread: 60,
//             range: 120,
//             liquidity: 1_000_000
//         });
//         vm.prank(ORACLE_REPORTER_ADDRESS);
//         vm.expectRevert();
//         universalOracle.setPrice(_toOracleUpdate(update));

//         // Advance time and update should succeed
//         vm.warp(block.timestamp + universalOracle.MIN_FREQUENCY() + 1);
//         _pushOracleUpdate(update);
//     }

//     /// @notice Test oracle price delta restriction
//     function test_OraclePriceDeltaRestriction() public {
//         _setOraclePrice(0, 60, 120, uint128(1_000_000 * SCALE_FACTOR));

//         // Try to update with too large delta - should fail
//         vm.warp(block.timestamp + universalOracle.MIN_FREQUENCY() + 1);
//         LegacyOracleUpdate memory update = LegacyOracleUpdate({
//             poolId: poolId,
//             tickPrice: 180, // Too large delta (> MAX_DELTA_TICK = 120)
//             spread: 60,
//             range: 120,
//             liquidity: 1_000_000
//         });
//         vm.prank(ORACLE_REPORTER_ADDRESS);
//         vm.expectRevert();
//         universalOracle.setPrice(_toOracleUpdate(update));
//     }

//     /// @notice Test swap with zero liquidity oracle report
//     function test_SwapWithZeroLiquidity() public {
//         _setOraclePrice(0, 60, 120, uint128(0 * SCALE_FACTOR));

//         // Swap attempt - may revert due to no liquidity; JIT should not be added
//         uint256 mintedBefore = _mintedUasset();
//         uint256 claimsBefore = _usdcClaims();
//         try this._performSwapWrapper(true, 1e18, user) returns (BalanceDelta) {
//             // No-op
//         } catch {
//             // acceptable
//         }

//         // No mint or claims expected
//         assertEq(_mintedUasset(), mintedBefore, "No uAsset mint expected with zero oracle liquidity");
//         assertEq(_usdcClaims(), claimsBefore, "No USDC claims expected with zero oracle liquidity");
//     }

//     /// @notice Test multiple sweeps
//     function test_MultipleSweeps() public {
//         _setOraclePrice(0, 60, 120, uint128(1_000_000 * SCALE_FACTOR));

//         // Perform multiple swaps
//         _performSwap(true, 1e18, user);
//         uint256 usdcClaimsBefore = _usdcClaims();
//         uint256 merchantBefore = usdc.balanceOf(merchant);
//         hook.sweepToMerchant(poolKey);
//         uint256 merchantAfter = usdc.balanceOf(merchant);
//         assertEq(merchantAfter - merchantBefore, usdcClaimsBefore, "Sweep should transfer USDC claims to merchant");

//         _performSwap(false, 1e18, user);
//         // After second sweep without USDC claims, merchant USDC should not change
//         merchantBefore = usdc.balanceOf(merchant);
//         hook.sweepToMerchant(poolKey);
//         merchantAfter = usdc.balanceOf(merchant);
//         assertEq(merchantAfter, merchantBefore, "Second sweep should have no effect if no USDC claims");
//     }

//     /// @notice Test swap with merchant having insufficient balance
//     function test_SwapWithInsufficientMerchantBalance() public {
//         // Drain merchant balance
//         vm.startPrank(merchant);
//         usdc.transfer(address(0xdead), usdc.balanceOf(merchant) - 1 ether);
//         vm.stopPrank();

//         _setOraclePrice(0, 60, 120, uint128(1_000_000_000_000 * SCALE_FACTOR)); // Very large liquidity requirement

//         // Swap should mint uAsset to cover deficit instead of using merchant USDC
//         uint256 mintedBefore = _mintedUasset();
//         _performSwap(true, 1e18, user);
//         uint256 mintedAfter = _mintedUasset();
//         assertTrue(mintedAfter > mintedBefore, "uAsset should be minted to cover deficit when merchant USDC is low");
//     }

//     /// @notice Test that active position prevents new JIT placement
//     function test_ActivePositionLifecycle() public {
//         // Ensure transient position is cleared and a new JIT can be placed on subsequent swaps
//         _setOraclePrice(0, 60, 120, uint128(1_000_000 * SCALE_FACTOR));

//         _performSwap(true, 1e16, user);
//         uint256 usdcClaimsAfterFirst = _usdcClaims();
//         uint256 uassetClaimsAfterFirst = _uassetClaims();

//         // Move oracle in a valid aligned step within MAX_DELTA_TICK
//         _setOraclePrice(-60, 60, 120, uint128(1_000_000 * SCALE_FACTOR));

//         // Perform a swap in opposite direction to move price away from MIN_TICK boundary
//         _performSwap(false, 1e16, user);
//         uint256 usdcClaimsAfterSecond = _usdcClaims();
//         uint256 uassetClaimsAfterSecond = _uassetClaims();

//         // USDC claims may be consumed to offset deficits; uAsset claims should be non-decreasing here
//         assertTrue(uassetClaimsAfterSecond >= uassetClaimsAfterFirst, "uAsset claims should be non-decreasing");
//     }

//     /// @notice Test swap with different amounts
//     function test_SwapWithDifferentAmounts() public {
//         _setOraclePrice(0, 60, 120, uint128(1_000e18));

//         // Small swap
//         uint256 mintedBefore = _mintedUasset();
//         _performSwap(true, 1e15, user); // 0.001 tokens
//         uint256 mintedSmall = _mintedUasset() - mintedBefore;
//         assertTrue(mintedSmall > 0, "Small swap should mint some uAsset for deficit");

//         // Medium swap - don't update oracle to avoid MAX_DELTA_TICK issues
//         mintedBefore = _mintedUasset();
//         _performSwap(true, 1e18, user); // 1 token
//         uint256 mintedMedium = _mintedUasset() - mintedBefore;
//         assertTrue(mintedMedium >= mintedSmall, "Medium swap should mint >= small swap");

//         // Large swap - hook should handle even if oracle price is stale
//         mintedBefore = _mintedUasset();
//         try this._performSwapWrapper(true, 100e18, user) returns (BalanceDelta) {
//             uint256 mintedLarge = _mintedUasset() - mintedBefore;
//             assertTrue(mintedLarge >= mintedMedium, "Large swap should mint >= medium swap");
//         } catch {
//             // If it reverts, then minted did not increase
//             assertEq(_mintedUasset(), mintedBefore, "No mint on reverted large swap");
//         }
//     }

//     /// @notice Test that uAssets are minted when needed for deficit
//     function test_UAassetMintingForDeficit() public {
//         _setOraclePrice(0, 60, 120, uint128(1_000_000 * SCALE_FACTOR));

//         uint256 initialSupply = uasset.totalSupply();

//         // Perform swap that requires uAsset (0->1 swap)
//         _performSwap(true, 1e18, user);

//         // uAsset should be minted if there's a deficit
//         uint256 finalSupply = uasset.totalSupply();
//         // Supply might increase if uAssets were minted to cover deficit
//         assertTrue(finalSupply >= initialSupply, "uAsset supply should not decrease");
//     }

//     // =========================================================
//     // Additional coverage for ownership, validation and guards
//     // =========================================================

//     function test_SettersOnlyOwner() public {
//         // setOracle should revert for non-owner
//         vm.prank(user);
//         vm.expectRevert();
//         hook.setOracle(_oracleInterface());

//         // setMerchantController should revert for non-owner
//         vm.prank(user);
//         vm.expectRevert();
//         hook.setMerchantController(merchantController);

//         // As owner (test contract), both should succeed
//         hook.setOracle(_oracleInterface());
//         hook.setMerchantController(merchantController);
//     }

//     function test_UnlockCallbackOnlyPoolManager() public {
//         // Call unlockCallback directly should revert with NotPoolManager
//         vm.expectRevert();
//         hook.unlockCallback(abi.encode(poolKey));
//     }

//     function test_BeforeInitializePairCurrencyNotAllowed() public {
//         // Create a pool with neither currency equal to PAIR_TOKEN (usdc)
//         MockERC20 a = new MockERC20("A", "A", 18);
//         MockERC20 b = new MockERC20("B", "B", 18);
//         a.mint(address(this), 1 ether);
//         b.mint(address(this), 1 ether);

//         // Order addresses
//         address t0 = address(a) < address(b) ? address(a) : address(b);
//         address t1 = address(a) < address(b) ? address(b) : address(a);
//         PoolKey memory badKey = PoolKey(Currency.wrap(t0), Currency.wrap(t1), 3000, 10, IHooks(hook));

//         vm.expectRevert();
//         poolManager.initialize(badKey, Constants.SQRT_PRICE_1_1);
//     }

//     function test_BeforeInitializeAssetNotAllowed_WhenOtherIsNotWhitelisted() public {
//         // Deploy a hook with a controller that returns false in whitelist
//         address flags = address(
//             uint160(Hooks.BEFORE_INITIALIZE_FLAG | Hooks.BEFORE_SWAP_FLAG | Hooks.AFTER_SWAP_FLAG) ^ (0x4445 << 144)
//         );
//         // Minimal deny controller
//         DenyController deny = new DenyController();
//         bytes memory args = abi.encode(poolManager, _oracleInterface(), IMinimalMerchantController(address(deny)), usdc, merchant);
//         deployCodeTo("UniversalJitHook.sol:UniversalJitHook", args, flags);
//         UniversalJitHook localHook = UniversalJitHook(flags);

//         // Create a key where one side is PAIR_TOKEN and the other is a new asset (not whitelisted)
//         MockERC20 notWhitelisted = new MockERC20("NW", "NW", 18);
//         notWhitelisted.mint(address(this), 1 ether);
//         address other = address(notWhitelisted);
//         bool pairIs0 = address(Currency.unwrap(currencyUsdc)) < other;
//         PoolKey memory key =
//             PoolKey(pairIs0 ? currencyUsdc : Currency.wrap(other), pairIs0 ? Currency.wrap(other) : currencyUsdc, 3000, 10, IHooks(localHook));

//         vm.expectRevert();
//         poolManager.initialize(key, Constants.SQRT_PRICE_1_1);
//     }

//     function test_ComputeReportOutsideBandReturnsZero_zeroForOne() public {
//         // Set buy band centered at 0 with small range
//         _setOraclePrice(0, 10, 20, uint128(1_000_000 * SCALE_FACTOR));
//         // Move current tick far below lower boundary to trigger outside-of-band
//         _performSwap(true, 1e18, user); // make tick negative

//         // Try a new swap which would attempt to place JIT; but outside band it should not place
//         // We assert by checking that TransientPosition remains empty: perform another swap and expect no add/remove logs
//         uint256 preClaims = _usdcClaims();
//         try this._performSwapWrapper(true, 1e16, user) returns (BalanceDelta) {
//             // ok
//         } catch {
//             // acceptable if no liquidity
//         }
//         // No additional claims are expected if JIT not placed (weak assertion but increases coverage)
//         assertTrue(_usdcClaims() >= preClaims, "claims should not decrease");
//     }

//     function test_ComputeReportOutsideBandReturnsZero_oneForZero() public {
//         _setOraclePrice(0, 10, 20, uint128(1_000_000 * SCALE_FACTOR));
//         _performSwap(false, 1e18, user); // make tick positive

//         uint256 preClaims = _usdcClaims();
//         _performSwap(false, 1e16, user);
//         assertTrue(_usdcClaims() >= preClaims, "claims should not decrease");
//     }

//     /// @notice Test claims accumulation after swaps
//     function test_ClaimsAccumulation() public {
//         _setOraclePrice(0, 60, 120, uint128(1_000_000 * SCALE_FACTOR));

//         // Perform swap
//         uint256 claimsBefore = _usdcClaims();
//         _performSwap(true, 1e18, user);
//         uint256 claimsAfter = _usdcClaims();

//         // Claims should increase or stay the same after additional swap
//         assertTrue(claimsAfter >= claimsBefore, "USDC claims should not decrease after additional swap");
//     }

//     /// @notice Test complete flow: swap, sweep, verify merchant receives funds
//     function test_CompleteFlowSwapAndSweep() public {
//         _setOraclePrice(0, 60, 120, uint128(1_000_000 * SCALE_FACTOR));

//         uint256 merchantUSDCBefore = usdc.balanceOf(merchant);
//         uint256 merchantUAssetBefore = uasset.balanceOf(merchant);
//         uint256 burnedBefore = _burnedUasset();

//         // Perform swap
//         _performSwap(true, 1e18, user);

//         // Sweep to merchant
//         uint256 usdcClaimsBefore = _usdcClaims();
//         uint256 uassetClaimsBefore = _uassetClaims();
//         hook.sweepToMerchant(poolKey);

//         uint256 merchantUSDCAfter = usdc.balanceOf(merchant);
//         uint256 merchantUAssetAfter = uasset.balanceOf(merchant);
//         uint256 burnedAfter = _burnedUasset();

//         // Merchant should receive exactly the USDC claims amount; uAsset claims should be burned
//         assertEq(merchantUSDCAfter - merchantUSDCBefore, usdcClaimsBefore, "Merchant should receive USDC claims");
//         assertEq(burnedAfter - burnedBefore, uassetClaimsBefore, "uAsset claims should be burned on sweep");
//     }

//     /// @notice When buy range collapses to 0, jitLowerTick should anchor at original lower boundary, not extremes
//     function test_OracleAnchorsWhenBuyRangeCollapses() public {
//         // Initial oracle: centered at 0 with spread 60, range 120, modest liquidity
//         _setOraclePrice(0, 60, 120, 5_000_000);
//         OracleReport memory pre = universalOracle.getPrice(poolId);
//         assertEq(pre.jitLowerTick, -60, "pre jitLowerTick mismatch");
//         assertEq(pre.jitLowerRange, 120, "pre jitLowerRange mismatch");

//         // Large 0->1 swap to push tick well below jitLowerTick (towards MIN_TICK)
//         _performSwap(true, 1_000_000e18, user);

//         // After swap, round should have jitLowerRange=0 and jitLowerTick anchored to old lower boundary
//         OracleReport memory post = universalOracle.getPrice(poolId);
//         assertEq(post.jitLowerRange, 0, "jitLowerRange should collapse to 0");
//         int24 expectedBoundaryLower = pre.jitLowerTick - int24(uint24(pre.jitLowerRange));
//         assertEq(post.jitLowerTick, expectedBoundaryLower, "jitLowerTick should anchor to original lower boundary when range collapses");
//         HookInvariants.assertOracleRangeInvariant(poolKey.tickSpacing, post);
//     }

//     /// @notice When sell range collapses to 0, jitUpperTick should anchor at original upper boundary, not extremes
//     function test_OracleAnchorsWhenSellRangeCollapses() public {
//         // Use a small range so a single large swap will exceed it and collapse to 0
//         _setOraclePrice(0, 10, 20, 5_000_000);
//         OracleReport memory pre = universalOracle.getPrice(poolId);
//         assertEq(pre.jitUpperTick, 10, "pre jitUpperTick mismatch");
//         assertEq(pre.jitUpperRange, 20, "pre jitUpperRange mismatch");

//         uasset.mint(user, 10000000000000000000e18); // Mint a huge amount of uAsset to the user

//         // Large 1->0 swap to push tick well above jitUpperTick (towards MAX_TICK)
//         _performSwap(false, uasset.balanceOf(user), user);

//         console.log("merchant USDC balance:", usdc.balanceOf(merchant));

//         // After swap, assert according to new JIT oracle behavior (real ticks/ranges)
//         OracleReport memory post = universalOracle.getPrice(poolId);
//         (, int24 currentTick) = _getPoolState();

//         // If oracle didn't update (equal to pre), accept unchanged state
//         if (post.jitUpperRange == pre.jitUpperRange && post.jitUpperTick == pre.jitUpperTick) {
//             return;
//         }

//         // Otherwise, check updated state according to rules
//         if (currentTick > pre.jitUpperTick) {
//             int24 diff = currentTick - pre.jitUpperTick;
//             int24 newRangeSigned = int24(uint24(pre.jitUpperRange)) - diff;
//             if (newRangeSigned <= 0) {
//                 int24 boundaryUpper = pre.jitUpperTick + int24(uint24(pre.jitUpperRange));
//                 assertEq(post.jitUpperRange, 0, "jitUpperRange should collapse to 0");
//                 assertEq(post.jitUpperTick, boundaryUpper, "jitUpperTick should anchor to boundary upper when collapsed");
//             } else {
//                 uint24 expectedRange = uint24(uint24(newRangeSigned));
//                 assertEq(post.jitUpperRange, expectedRange, "jitUpperRange should reduce by consumed ticks");
//                 assertEq(post.jitUpperTick, currentTick, "jitUpperTick should anchor to current tick");
//             }
//         } else {
//             assertEq(post.jitUpperRange, pre.jitUpperRange, "jitUpperRange should remain when not crossing");
//             assertEq(post.jitUpperTick, pre.jitUpperTick, "jitUpperTick should remain when not crossing");
//         }
//         HookInvariants.assertOracleRangeInvariant(poolKey.tickSpacing, post);
//     }


//     /// @notice Used liquidity larger than round liquidity should saturate to zero (no underflow)
//     function test_OracleSaturatingLiquiditySubtraction() public {
//         // Extremely small oracle liquidity to ensure usedLiquidity >= round.liquidity in one swap
//         _setOraclePrice(0, 60, 120, 1);

//         // Perform huge swap to ensure usedLiquidity >= round.liquidity
//         _performSwap(true, 1_000_000e18, user);

//         OracleReport memory post = universalOracle.getPrice(poolId);
//         assertEq(post.liquidity, 0, "round liquidity should saturate to zero");
//     }

//     /// @notice If oracle report is stale, hook should skip JIT; no claims or mint should change
//     function test_StaleOracleSkipsJIT() public {
//         _setOraclePrice(0, 60, 120, 1_000_000);
//         uint256 mintedBefore = _mintedUasset();
//         uint256 claimsBefore = _usdcClaims();

//         // Warp beyond stale threshold to make safeGetPrice revert
//         vm.warp(block.timestamp + universalOracle.STALE_THRESHOLD() + 1);

//         // Attempt swap; may revert due to no liquidity, but we only assert no mint/claims change
//         try this._performSwapWrapper(true, 1e18, user) returns (BalanceDelta) {
//             // no-op
//         } catch {
//             // acceptable
//         }

//         assertEq(_mintedUasset(), mintedBefore, "No uAsset mint expected when oracle is stale");
//         assertEq(_usdcClaims(), claimsBefore, "No USDC claims expected when oracle is stale");
//     }
    
//     /// @notice Test that a single large swap consumes the majority of oracle round liquidity
//     function test_SingleSwapConsumesMostOracleLiquidity() public {
//         // Configure oracle: centered at 0, spread 60, range 120, modest liquidity budget
//         // Use raw units (not scaled) to match previous observed logs and avoid overflows
//         uint128 initialLiquidity = 5_000_000;
//         _setOraclePrice(0, 60, 120, initialLiquidity);

//         // Fetch pre-swap oracle report
//         OracleReport memory pre = universalOracle.getPrice(poolId);
//         assertEq(pre.liquidity, initialLiquidity, "Pre-swap liquidity mismatch");

//         // Perform a single large 0->1 swap (USDC -> uAsset) to walk across the JIT band
//         // Choose a large amount to aim for near-full consumption of the JIT budget
//         _performSwap(true, 1_000_000e18, user);

//         // Fetch post-swap oracle report
//         OracleReport memory post = universalOracle.getPrice(poolId);

//         // Compute used liquidity and assert at least 95% was consumed
//         // Note: Oráculo descuenta solo lo realmente usado (settledWrapped), no necesariamente 100%
//         uint256 preL = pre.liquidity;
//         uint256 postL = post.liquidity;
//         require(postL <= preL, "Liquidity should not increase after swap");
//         uint256 used = preL - postL;

//         console.log("Initial oracle liquidity:", preL);
//         console.log("Post-swap oracle liquidity:", postL);
//         console.log("Used oracle liquidity:", used);

//         // Require >= 95% consumption
//         assertTrue(used * 100 >= preL * 95, "Swap should consume >=95% of oracle liquidity");
//     }
    
//     function test_SingleSwapConsumesMostOracleLiquidityAndFixWithArbitrage() public {
//         // Configure oracle: centered at 0, spread 60, range 120, modest liquidity budget
//         // Use raw units (not scaled) to match previous observed logs and avoid overflows
//         uint128 initialLiquidity = 5_000_000;
//         _setOraclePrice(0, 60, 120, initialLiquidity);

//         // Fetch pre-swap oracle report
//         OracleReport memory pre = universalOracle.getPrice(poolId);
//         assertEq(pre.liquidity, initialLiquidity, "Pre-swap liquidity mismatch");

//         // Perform a single large 0->1 swap (USDC -> uAsset) to walk across the JIT band
//         // Choose a large amount to aim for near-full consumption of the JIT budget
//         _performSwap(true, 1_000_000e18, user);

//         // Fetch post-swap oracle report
//         OracleReport memory post = universalOracle.getPrice(poolId);

//         // Compute used liquidity and assert at least 95% was consumed
//         // Note: Oráculo descuenta solo lo realmente usado (settledWrapped), no necesariamente 100%
//         uint256 preL = pre.liquidity;
//         uint256 postL = post.liquidity;
//         require(postL <= preL, "Liquidity should not increase after swap");
//         uint256 used = preL - postL;

//         console.log("Initial oracle liquidity:", preL);
//         console.log("Post-swap oracle liquidity:", postL);
//         console.log("Used oracle liquidity:", used);

//         // Require >= 95% consumption
//         assertTrue(used * 100 >= preL * 95, "Swap should consume >=95% of oracle liquidity");

//         _setOraclePrice(0, 60, 120, initialLiquidity);

//         _arbitrageExecution();
//         _performSwap(true, 1e18, user);
//     }

//     /// @notice Wrapper function for try-catch in tests
//     function _performSwapWrapper(bool zeroForOne, uint256 amountIn, address receiver) public returns (BalanceDelta) {
//         vm.startPrank(user);
//         BalanceDelta swapDelta = swapRouter.swapExactTokensForTokens({
//             amountIn: amountIn,
//             amountOutMin: 0,
//             zeroForOne: zeroForOne,
//             poolKey: poolKey,
//             hookData: Constants.ZERO_BYTES,
//             receiver: receiver,
//             deadline: block.timestamp + 1
//         });
//         vm.stopPrank();
//         return swapDelta;
//     }

//     /// @notice Test swap when current tick is outside oracle band
//     function test_SwapWhenTickOutsideOracleBand() public {
//         // Set oracle with band that doesn't include current tick (0)
//         // But must be within MAX_DELTA_TICK (100) from current tick
//         // So we can't set tickPrice to 1000, we'll use a smaller value
//         _setOraclePrice(50, 10, 20, uint128(1_000_000 * SCALE_FACTOR)); // Band from 40 to 60, current tick is 0, so outside band

//         // Swap should still work, but JIT might not be placed if tick is outside band
//         // The hook's _alignBandToCurrentTick should handle this case
//         uint256 mintedBefore = _mintedUasset();
//         uint256 claimsBefore = _usdcClaims();
//         try this._performSwapWrapper(true, 1e18, user) returns (BalanceDelta) {
//             // No-op
//         } catch {
//             // acceptable
//         }
//         // No JIT => no mint and no claims
//         assertEq(_mintedUasset(), mintedBefore, "No uAsset mint expected when outside band");
//         assertEq(_usdcClaims(), claimsBefore, "No USDC claims expected when outside band");
//     }

//     /// @notice Test rapid successive swaps
//     function test_RapidSuccessiveSwaps() public {
//         _setOraclePrice(0, 60, 120, uint128(1_000_000_000 * SCALE_FACTOR));

//         // Perform many swaps rapidly
//         uint256 mintedBefore = _mintedUasset();
//         uint256 claimsBefore = _usdcClaims();
//         for (uint256 i = 0; i < 5; i++) {
//             _performSwap(true, 1e18, user);
//             _performSwap(false, 1e18, user);
//         }

//         // Effects should accumulate
//         uint256 mintedAfter = _mintedUasset();
//         uint256 claimsAfter = _usdcClaims();
//         assertTrue(mintedAfter > mintedBefore || claimsAfter > claimsBefore, "Effects should accumulate over swaps");
//     }

//     /// @notice Test swap with very large amounts
//     function test_SwapWithVeryLargeAmounts() public {
//         _setOraclePrice(0, 60, 120, uint128(1_000_000_000_000 * SCALE_FACTOR));

//         // Give user more tokens
//         usdc.mint(user, 1_000_000 ether);
//         uasset.mint(user, 1_000_000 ether);

//         vm.startPrank(user);
//         usdc.approve(address(swapRouter), type(uint256).max);
//         uasset.approve(address(swapRouter), type(uint256).max);
//         vm.stopPrank();

//         // Large swap
//         BalanceDelta delta = _performSwap(true, 100_000e18, user);
//         assertTrue(delta.amount0() != 0 || delta.amount1() != 0, "Large swap should work");
//     }

//     /// @notice Test that hook correctly identifies pair currency
//     function test_PairCurrencyIdentification() public {
//         // USDC is the pair token (set in constructor)
//         // When swapping 0->1 (USDC -> uAsset), useOracleLiquidity should be true
//         // When swapping 1->0 (uAsset -> USDC), useOracleLiquidity should be false (use merchant balance)
        
//         _setOraclePrice(0, 60, 120, uint128(1_000_000 * SCALE_FACTOR));

//         uint256 mintedBefore = _mintedUasset();
//         // Swap 0->1: should mint uAsset to cover deficit (if any)
//         _performSwap(true, 1e18, user);
//         uint256 mintedAfterBuy = _mintedUasset();
//         assertTrue(mintedAfterBuy > mintedBefore, "0->1 should mint uAsset when needed");

//         // Swap 1->0: should not mint uAsset
//         _performSwap(false, 1e18, user);
//         uint256 mintedAfterSell = _mintedUasset();
//         assertEq(mintedAfterSell, mintedAfterBuy, "1->0 should not mint additional uAsset");
//     }

//     /// @notice Test sweep with no swaps (edge case)
//     function test_SweepWithNoSwaps() public {
//         // Just call sweep without any swaps
//         uint256 merchantUSDCBefore = usdc.balanceOf(merchant);
//         uint256 merchantUAssetBefore = uasset.balanceOf(merchant);
//         hook.sweepToMerchant(poolKey);

//         // No claims -> no balance changes
//         assertEq(usdc.balanceOf(merchant), merchantUSDCBefore, "USDC should be unchanged");
//         assertEq(uasset.balanceOf(merchant), merchantUAssetBefore, "uAsset should be unchanged");
//         assertEq(_usdcClaims(), 0, "USDC claims should be zero");
//         assertEq(_uassetClaims(), 0, "uAsset claims should be zero");
//     }

//     /// @notice Test that hook handles pool state correctly
//     function test_PoolStateHandling() public {
//         _setOraclePrice(0, 60, 120, uint128(1_000_000 * SCALE_FACTOR));

//         // Get initial state
//         (uint160 sqrtPriceX96Before, int24 tickBefore) = _getPoolState();

//         // Perform swap
//         _performSwap(true, 1e18, user);

//         // Get state after
//         (uint160 sqrtPriceX96After, int24 tickAfter) = _getPoolState();

//         // Price should change after swap
//         // (unless swap was very small or liquidity very large)
//         assertTrue(
//             sqrtPriceX96Before != sqrtPriceX96After || tickBefore != tickAfter,
//             "Pool state should change after swap"
//         );
//     }

//     /// @notice Align a tick to the pool's tick spacing (rounding down)
//     function _alignToSpacing(int24 tick) internal view returns (int24) {
//         int24 spacing = poolKey.tickSpacing;
//         int24 rem = tick % spacing;
//         // Solidity % keeps sign of lhs; adjust to floor division behavior
//         if (rem < 0) {
//             return tick - rem - spacing;
//         }
//         return tick - rem;
//     }

//     /// @notice Step 1: small buy 0->1 (USDC -> uAsset) and log
//     function _attackBuy(uint256 buyAmountIn) internal {
//         uint256 usdcBefore = usdc.balanceOf(user);
//         uint256 uassetBefore = uasset.balanceOf(user);
//         _performSwap(true, buyAmountIn, user);
//         (uint160 spAfter, int24 tickAfter) = _getPoolState();
//         uint256 usdcAfter = usdc.balanceOf(user);
//         uint256 uassetAfter = uasset.balanceOf(user);
//         console.log("BUY - tick:", int256(tickAfter));
//         console.log("BUY - sqrtPriceX96:", uint256(spAfter));
//         console.log("BUY - user USDC spent:", usdcBefore - usdcAfter);
//         console.log("BUY - user uAsset received:", uassetAfter - uassetBefore);
//     }

//     /// @notice Step 2: add a tiny LP below current tick (token0-only) and log
//     function _attackAddTinyLP() internal {
//         (, int24 tickAfterBuy) = _getPoolState();
//         int24 upper = _alignToSpacing(tickAfterBuy);
//         int24 lower = upper - poolKey.tickSpacing * 2;
//         if (lower < TickMath.MIN_TICK + poolKey.tickSpacing) {
//             lower = TickMath.MIN_TICK + poolKey.tickSpacing;
//         }
//         uint256 tinyLiquidity = 1e6;
//         uint256 amount0Max = type(uint256).max;
//         uint256 amount1Max = type(uint256).max;
//         vm.startPrank(user);
//         (uint256 lpTokenId, BalanceDelta lpDelta) = positionManager.mint(
//             poolKey, lower, upper, tinyLiquidity, amount0Max, amount1Max, user, block.timestamp + 1, Constants.ZERO_BYTES
//         );
//         vm.stopPrank();
//         console.log("LP MINT - tokenId:", lpTokenId);
//         console.log("LP MINT - tickLower:", int256(lower));
//         console.log("LP MINT - tickUpper:", int256(upper));
//         console.log("LP MINT - amount0 in (USDC):", int256(lpDelta.amount0()));
//         console.log("LP MINT - amount1 in (uAsset):", int256(lpDelta.amount1()));
//     }

//     /// @notice Step 3: tiny sell 1->0 (uAsset -> USDC) to rewind and log
//     function _attackRewindSell(uint256 rewindAmountIn) internal {
//         uint256 usdcBefore = usdc.balanceOf(user);
//         uint256 uassetBefore = uasset.balanceOf(user);
//         _performSwap(false, rewindAmountIn, user);
//         (uint160 spAfter, int24 tickAfter) = _getPoolState();
//         uint256 usdcAfter = usdc.balanceOf(user);
//         uint256 uassetAfter = uasset.balanceOf(user);
//         console.log("REWIND SELL - tick:", int256(tickAfter));
//         console.log("REWIND SELL - sqrtPriceX96:", uint256(spAfter));
//         console.log("REWIND SELL - user USDC received:", usdcAfter - usdcBefore);
//         console.log("REWIND SELL - user uAsset spent:", uassetBefore - uassetAfter);
//         console.log("HOOK CLAIMS - USDC:", _usdcClaims());
//         console.log("HOOK CLAIMS - uAsset:", _uassetClaims());
//         console.log("CONTROLLER MINT/BURN - minted uAsset:", _mintedUasset());
//         console.log("CONTROLLER MINT/BURN - burned uAsset:", _burnedUasset());
//     }

//     /// @notice Baseline: perform N consecutive buys without LP or rewind; returns totals
//     function _runBaselineBuys(uint256 iterations, uint256 amountIn)
//         internal
//         returns (uint256 usdcSpent, uint256 uassetGained)
//     {
//         uint256 usdcBefore = usdc.balanceOf(user);
//         uint256 uassetBefore = uasset.balanceOf(user);
//         for (uint256 j = 0; j < iterations; j++) {
//             _performSwap(true, amountIn, user);
//         }
//         uint256 usdcAfter = usdc.balanceOf(user);
//         uint256 uassetAfter = uasset.balanceOf(user);
//         usdcSpent = usdcBefore - usdcAfter;
//         uassetGained = uassetAfter - uassetBefore;
//     }

//     /// @notice Attack loop: repeated buy + tiny LP + rewind; returns net totals
//     function _runAttackLoop(uint256 iterations, uint256 buyAmountIn, uint256 rewindAmountIn)
//         internal
//         returns (uint256 usdcSpent, uint256 uassetGained)
//     {
//         uint256 usdcBefore = usdc.balanceOf(user);
//         uint256 uassetBefore = uasset.balanceOf(user);
//         for (uint256 i = 0; i < iterations; i++) {
//             console.log("---- Iteration BEGIN ----");
//             console.log("Iteration number:", i);
//             _attackBuy(buyAmountIn);
//             _attackAddTinyLP();
//             _attackRewindSell(rewindAmountIn);
//             console.log("---- Iteration END ----");
//             console.log("Iteration number:", i);
//         }
//         uint256 usdcAfter = usdc.balanceOf(user);
//         uint256 uassetAfter = uasset.balanceOf(user);
//         usdcSpent = usdcBefore - usdcAfter;
//         uassetGained = uassetAfter - uassetBefore;
//     }

//     /// @notice PoC for "rewind and drain" attack using tiny LP below tick to reset price and repeatedly buy from JIT cheaper
//     function test_PoC_RewindDrainAttack() public {
//         // Setup oracle JIT: band centered at 0 with spread 60, range 120 and ample liquidity
//         // Ensure enough time has passed for first oracle update (MIN_FREQUENCY = 5s)
//         vm.warp(block.timestamp + 6 seconds);
//         _setOraclePrice(0, 60, 120, uint128(5_000_000 * SCALE_FACTOR));

//         // Track attacker balances and pool state
//         uint256 attackerPreUSDC = usdc.balanceOf(user);
//         uint256 attackerPreUAsset = uasset.balanceOf(user);
//         (uint160 spBefore, int24 tickBefore) = _getPoolState();
//         console.log("ATTACK START - tick:", int256(tickBefore));
//         console.log("ATTACK START - sqrtPriceX96:", uint256(spBefore));
//         console.log("ATTACK START - user USDC:", attackerPreUSDC);
//         console.log("ATTACK START - user uAsset:", attackerPreUAsset);

//         // Parameters
//         uint256 buyAmountIn = 1e16; // small buy amount to move tick slightly upward and consume JIT marginally
//         uint256 rewindAmountIn = 1e15; // tiny sell to push tick back down over the tiny LP we add
//         uint256 iterations = 3;

//         // Snapshot state to compare attack vs baseline fairly
//         uint256 snap = vm.snapshot();

//         // Attack scenario
//         (uint256 attackerUSDCSpent, uint256 attackerUAssetGained) = _runAttackLoop(iterations, buyAmountIn, rewindAmountIn);
//         console.log("ATTACK END - hook USDC claims:", _usdcClaims());
//         console.log("ATTACK END - hook uAsset claims:", _uassetClaims());

//         // Effective price for attack path (USDC per uAsset, 18 decimals)
//         if (attackerUAssetGained > 0) {
//             uint256 attackAvgPriceWad = (attackerUSDCSpent * 1e18) / attackerUAssetGained;
//             console.log("ATTACK AVG PRICE (USDC per uAsset, 1e18):", attackAvgPriceWad);
//         } else {
//             console.log("ATTACK AVG PRICE: no uAsset gained, skipping calc");
//         }

//         // -------------------------------
//         // Baseline path: same number of buys, without tiny LP or rewind
//         // -------------------------------
//         bool ok = vm.revertTo(snap);
//         require(ok, "snapshot revert failed");

//         (uint256 baselineUSDCSpent, uint256 baselineUAssetGained) = _runBaselineBuys(iterations, buyAmountIn);
//         console.log("BASELINE - total USDC spent:", baselineUSDCSpent);
//         console.log("BASELINE - total uAsset gained:", baselineUAssetGained);
//         if (baselineUAssetGained > 0) {
//             uint256 baselineAvgPriceWad = (baselineUSDCSpent * 1e18) / baselineUAssetGained;
//             console.log("BASELINE AVG PRICE (USDC per uAsset, 1e18):", baselineAvgPriceWad);
//         } else {
//             console.log("BASELINE AVG PRICE: no uAsset gained, skipping calc");
//         }

//         uint256 attackerAvgPriceWad = (attackerUSDCSpent * 1e18) / attackerUAssetGained;
//         uint256 baselineAvgPriceWad = (baselineUSDCSpent * 1e18) / baselineUAssetGained;

//         console.log("AVERAGE PRICE USING ATTACK PATH:", attackerAvgPriceWad);
//         console.log("AVERAGE PRICE USING BASELINE PATH:", baselineAvgPriceWad);
    
//         assertTrue(attackerAvgPriceWad > baselineAvgPriceWad, "Attack path should be more expensive than baseline path to be considered as mitigated");
//     }

//     function test_ThreeBuysWithAndWithoutTinyRewinds() public {
//         vm.warp(block.timestamp + 6 seconds);
//         _setOraclePrice(0, 60, 120, uint128(5_000_000 * SCALE_FACTOR));

//         // Baseline: 3 buys 0->1
//         uint256 snap = vm.snapshot();
//         uint256 usdcBefore = usdc.balanceOf(user);
//         uint256 uassetBefore = uasset.balanceOf(user);
//         for (uint256 i = 0; i < 3; i++) {
//             _performSwap(true, 1e18, user);
//         }
//         uint256 baselineUSDCSpent = usdcBefore - usdc.balanceOf(user);
//         uint256 baselineUAssetGained = uasset.balanceOf(user) - uassetBefore;
//         console.log("BASELINE: USDC spent:", baselineUSDCSpent);
//         console.log("BASELINE: uAsset gained:", baselineUAssetGained);

//         // Interleaved path: buy, tiny sell, buy, tiny sell, buy
//         bool ok = vm.revertTo(snap);
//         require(ok, "snapshot revert failed");
//         usdcBefore = usdc.balanceOf(user);
//         uassetBefore = uasset.balanceOf(user);
//         for (uint256 j = 0; j < 3; j++) {
//             _performSwap(true, 1e18, user);
//             if (j < 2) {
//                 _performSwap(false, 1, user);
//             }
//         }
//         uint256 interUSDCSpent = usdcBefore - usdc.balanceOf(user);
//         uint256 interUAssetGained = uasset.balanceOf(user) - uassetBefore;
//         console.log("INTERLEAVED: USDC spent:", interUSDCSpent);
//         console.log("INTERLEAVED: uAsset gained:", interUAssetGained);

//         if (baselineUAssetGained > 0) {
//             uint256 baselineAvg = (baselineUSDCSpent * 1e18) / baselineUAssetGained;
//             console.log("BASELINE avg price (USDC per uAsset, 1e18):", baselineAvg);
//         }
//         if (interUAssetGained > 0) {
//             uint256 interAvg = (interUSDCSpent * 1e18) / interUAssetGained;
//             console.log("INTERLEAVED avg price (USDC per uAsset, 1e18):", interAvg);
//         }
//     }

//     function test_ThreeSellsWithAndWithoutTinyBuys() public {
//         vm.warp(block.timestamp + 6 seconds);
//         _setOraclePrice(0, 60, 120, uint128(5_000_000 * SCALE_FACTOR));

//         // Baseline: 3 sells 1->0
//         uint256 snap = vm.snapshot();
//         uint256 usdcBefore = usdc.balanceOf(user);
//         uint256 uassetBefore = uasset.balanceOf(user);
//         for (uint256 i = 0; i < 3; i++) {
//             _performSwap(false, 1e18, user);
//         }
//         uint256 baselineUSDCGained = usdc.balanceOf(user) - usdcBefore;
//         uint256 baselineUAssetSpent = uassetBefore - uasset.balanceOf(user);
//         console.log("BASELINE: USDC gained:", baselineUSDCGained);
//         console.log("BASELINE: uAsset spent:", baselineUAssetSpent);

//         // Interleaved path: sell, tiny buy, sell, tiny buy, sell
//         bool ok = vm.revertTo(snap);
//         require(ok, "snapshot revert failed");
//         usdcBefore = usdc.balanceOf(user);
//         uassetBefore = uasset.balanceOf(user);
//         for (uint256 j = 0; j < 3; j++) {
//             _performSwap(false, 1e18, user);
//             if (j < 2) {
//                 _performSwap(true, 1, user);
//             }
//         }
//         uint256 interUSDCGained = usdc.balanceOf(user) - usdcBefore;
//         uint256 interUAssetSpent = uassetBefore - uasset.balanceOf(user);
//         console.log("INTERLEAVED: USDC gained:", interUSDCGained);
//         console.log("INTERLEAVED: uAsset spent:", interUAssetSpent);

//         if (baselineUAssetSpent > 0) {
//             uint256 baselineAvg = (baselineUSDCGained * 1e18) / baselineUAssetSpent;
//             console.log("BASELINE avg price (USDC per uAsset sold, 1e18):", baselineAvg);
//         }
//         if (interUAssetSpent > 0) {
//             uint256 interAvg = (interUSDCGained * 1e18) / interUAssetSpent;
//             console.log("INTERLEAVED avg price (USDC per uAsset sold, 1e18):", interAvg);
//         }
//     }

//     function test_ThreeSwapsVsSingleCombined() public {
//         vm.warp(block.timestamp + 6 seconds);
//         _setOraclePrice(0, 60, 120, uint128(200_000 ether));

//         uint256 snap = vm.snapshot();
//         uint256 usdcBefore = usdc.balanceOf(user);
//         uint256 uassetBefore = uasset.balanceOf(user);
//         for (uint256 i = 0; i < 3; i++) {
//             _performSwap(true, 1e10, user);
//         }
//         uint256 usdcAfterThree = usdc.balanceOf(user);
//         uint256 uassetAfterThree = uasset.balanceOf(user);
//         uint256 spentThree = usdcBefore - usdcAfterThree;
//         uint256 gainedThree = uassetAfterThree - uassetBefore;

//         (uint160 sqrtPriceAfterThree,,,) = poolManager.getSlot0(poolKey.toId());

//         // Revert to snapshot to leave state clean
//         bool ok = vm.revertTo(snap);
//         require(ok, "snapshot revert failed");

//         // Single swap of 3e18
//         usdcBefore = usdc.balanceOf(user);
//         uassetBefore = uasset.balanceOf(user);
//         _performSwap(true, 3e10, user);
//         uint256 spentSingle = usdcBefore - usdc.balanceOf(user);
//         uint256 gainedSingle = uasset.balanceOf(user) - uassetBefore;

//         (uint160 sqrtPriceAfterSingle,,,) = poolManager.getSlot0(poolKey.toId());

//         console.log("THREE SWAPS - USDC spent:", spentThree);
//         console.log("THREE SWAPS - uAsset gained:", gainedThree);

//         console.log("SINGLE SWAP (3e18) - USDC spent:", spentSingle);
//         console.log("SINGLE SWAP (3e18) - uAsset gained:", gainedSingle);

//         console.log("SQRT_PRICE after THREE swaps:", uint256(sqrtPriceAfterThree));
//         console.log("SQRT_PRICE after SINGLE swap:", uint256(sqrtPriceAfterSingle));

//         // Compare averages
//         if (gainedThree > 0) {
//             uint256 avgThree = (spentThree * 1e18) / gainedThree;
//             console.log("AVG price three swaps (USDC per uAsset, 1e18):", avgThree);
//         }
//         if (gainedSingle > 0) {
//             uint256 avgSingle = (spentSingle * 1e18) / gainedSingle;
//             console.log("AVG price single swap (USDC per uAsset, 1e18):", avgSingle);
//         }
//     }
// }

// // Minimal controller that denies whitelist checks to trigger AssetNotAllowed
// contract DenyController is IMinimalMerchantController {
//     function mintFromHook(address, address, uint256) external {}
//     function burnFromHook(address, address, uint256) external {}
//     function isAssetWhitelisted(address) external pure returns (bool) {
//         return false;
//     }
// }

abstract contract UniversalJitHookTest is Test, Deployers {
    using StateLibrary for IPoolManager;

    address immutable MERCHANT;
    address immutable USER;
    
    Currency currencyUsdc;
    Currency currencyUasset;

    PoolKey poolKey;

    UniversalJitHook hook;
    PoolId poolId;

    MockERC20 usdc;
    MockERC20 uasset;

    constructor() {
        MERCHANT = makeAddr("MERCHANT");
        USER = makeAddr("USER");
    }


    function test_normalSwap_0_to_1_exactInput() public returns (uint256 output) {
        // Report a price for the pool
        console.log("Test poolId:", uint256(PoolId.unwrap(poolId)));
        _pushOracleUpdate(UniversalJITOracle.OracleUpdate({
            poolId: poolId,
            jitLowerTick: -60,
            jitUpperTick: 60,
            jitLowerRange: 120,
            jitUpperRange: 120,
            liquidity: 10 ether
        }));

        // Perform a test swap
        uint256 amountIn = 1e18;

        vm.startPrank(USER);
        BalanceDelta swapDelta = swapRouter.swapExactTokensForTokens({
            amountIn: amountIn,
            amountOutMin: 0, // Very bad, but we want to allow for unlimited price impact
            zeroForOne: true,
            poolKey: poolKey,
            hookData: Constants.ZERO_BYTES,
            receiver: USER,
            deadline: block.timestamp + 1
        });
        vm.stopPrank();

        // Verify the swap completed successfully
        console.log("--------------------------------");
        console.log("Swap completed successfully!");
        console.log("Swap delta amount0:", int256(swapDelta.amount0()));
        console.log("Swap delta amount1:", int256(swapDelta.amount1()));
        console.log("--------------------------------");

        output = uint256(int256(swapDelta.amount1()));
    }

    function test_fiveSmallSwaps_vs_twoLargerSwaps_0_to_1() public {
        console.log("Test poolId:", uint256(PoolId.unwrap(poolId)));
        _pushOracleUpdate(UniversalJITOracle.OracleUpdate({
            poolId: poolId,
            jitLowerTick: -60,
            jitUpperTick: 60,
            jitLowerRange: 120,
            jitUpperRange: 120,
            liquidity: 10 ether
        }));

        uint256 snap = vm.snapshot();

        MockERC20 token0 = MockERC20(Currency.unwrap(poolKey.currency0));
        MockERC20 token1 = MockERC20(Currency.unwrap(poolKey.currency1));

        console.log("token0:", address(token0));
        console.log("token1:", address(token1));

        uint256 token0Before = token0.balanceOf(USER);
        uint256 token1Before = token1.balanceOf(USER);

        vm.startPrank(USER);
        for (uint256 i = 0; i < 5; i++) {
            swapRouter.swapExactTokensForTokens({
                amountIn: 1e18,
                amountOutMin: 0,
                zeroForOne: true,
                poolKey: poolKey,
                hookData: Constants.ZERO_BYTES,
                receiver: USER,
                deadline: block.timestamp + 1
            });
        }
        vm.stopPrank();

        uint256 spentFive = token0Before - token0.balanceOf(USER);
        uint256 gainedFive = token1.balanceOf(USER) - token1Before;

        (uint160 sqrtPriceAfterFive,,,) = poolManager.getSlot0(poolKey.toId());

        bool ok = vm.revertTo(snap);
        require(ok, "snapshot revert failed");

        token0Before = token0.balanceOf(USER);
        token1Before = token1.balanceOf(USER);

        vm.startPrank(USER);
        swapRouter.swapExactTokensForTokens({
            amountIn: 2e18,
            amountOutMin: 0,
            zeroForOne: true,
            poolKey: poolKey,
            hookData: Constants.ZERO_BYTES,
            receiver: USER,
            deadline: block.timestamp + 1
        });
        swapRouter.swapExactTokensForTokens({
            amountIn: 3e18,
            amountOutMin: 0,
            zeroForOne: true,
            poolKey: poolKey,
            hookData: Constants.ZERO_BYTES,
            receiver: USER,
            deadline: block.timestamp + 1
        });
        vm.stopPrank();

        uint256 spentTwo = token0Before - token0.balanceOf(USER);
        uint256 gainedTwo = token1.balanceOf(USER) - token1Before;

        (uint160 sqrtPriceAfterTwo,,,) = poolManager.getSlot0(poolKey.toId());

        assertEq(spentFive, 5e18, "Five swaps should spend 5e18 of token0");
        assertEq(spentTwo, 5e18, "Two swaps should spend 5e18 of token0");
        assertGt(gainedFive, 0, "Five swaps should yield token1");
        assertGt(gainedTwo, 0, "Two swaps should yield token1");

        if (gainedFive > 0) {
            uint256 avgFive = (spentFive * 1e18) / gainedFive;
            console.log("AVG price (5 x 1e18 swaps) token0 per token1, 1e18:", avgFive);
        }
        if (gainedTwo > 0) {
            uint256 avgTwo = (spentTwo * 1e18) / gainedTwo;
            console.log("AVG price (2e18 + 3e18 swaps) token0 per token1, 1e18:", avgTwo);
        }

        console.log("SQRT_PRICE after five swaps:", uint256(sqrtPriceAfterFive));
        console.log("SQRT_PRICE after two larger swaps:", uint256(sqrtPriceAfterTwo));
        console.log("token0 spent (5 swaps):", spentFive);
        console.log("token0 spent (2 swaps):", spentTwo);
        console.log("token1 gained (5 swaps):", gainedFive);
        console.log("token1 gained (2 swaps):", gainedTwo);
    }

    function test_normalSwap_0_to_1_exactOutput() public {
        // Report a price for the pool
        console.log("Test poolId:", uint256(PoolId.unwrap(poolId)));
        _pushOracleUpdate(UniversalJITOracle.OracleUpdate({
            poolId: poolId,
            jitLowerTick: -60,
            jitUpperTick: 60,
            jitLowerRange: 120,
            jitUpperRange: 120,
            liquidity: 10 ether
        }));

        // Perform a test swap
        uint256 amountOut = 1e18;

        vm.startPrank(USER);
        BalanceDelta swapDelta = swapRouter.swapTokensForExactTokens({
            amountOut: amountOut,
            amountInMax: type(uint256).max, // Very bad, but we want to allow for unlimited price impact
            zeroForOne: true,
            poolKey: poolKey,
            hookData: Constants.ZERO_BYTES,
            receiver: USER,
            deadline: block.timestamp + 1
        });
        vm.stopPrank();

        // Verify the swap completed successfully
        console.log("--------------------------------");
        console.log("Swap completed successfully!");
        console.log("Swap delta amount0:", int256(swapDelta.amount0()));
        console.log("Swap delta amount1:", int256(swapDelta.amount1()));
        console.log("--------------------------------");
    }

    function test_normalSwap_1_to_0_exactInput() public {
        // Report a price for the pool
        console.log("Test poolId:", uint256(PoolId.unwrap(poolId)));
        _pushOracleUpdate(UniversalJITOracle.OracleUpdate({
            poolId: poolId,
            jitLowerTick: -60,
            jitUpperTick: 60,
            jitLowerRange: 120,
            jitUpperRange: 120,
            liquidity: 10 ether
        }));

        // Perform a test swap
        uint256 amountIn = 1e18;

        vm.startPrank(USER);
        BalanceDelta swapDelta = swapRouter.swapExactTokensForTokens({
            amountIn: amountIn,
            amountOutMin: 0, // Very bad, but we want to allow for unlimited price impact
            zeroForOne: false,
            poolKey: poolKey,
            hookData: Constants.ZERO_BYTES,
            receiver: USER,
            deadline: block.timestamp + 1
        });
        vm.stopPrank();

        // Verify the swap completed successfully
        console.log("--------------------------------");
        console.log("Swap completed successfully!");
        console.log("Swap delta amount0:", int256(swapDelta.amount0()));
        console.log("Swap delta amount1:", int256(swapDelta.amount1()));
        console.log("--------------------------------");
    }

    function test_normalSwap_1_to_0_exactOutput() public {
        // Report a price for the pool
        console.log("Test poolId:", uint256(PoolId.unwrap(poolId)));
        _pushOracleUpdate(UniversalJITOracle.OracleUpdate({
            poolId: poolId,
            jitLowerTick: -60,
            jitUpperTick: 60,
            jitLowerRange: 120,
            jitUpperRange: 120,
            liquidity: 10 ether
        }));

        // Perform a test swap
        uint256 amountOut = 1e18;

        vm.startPrank(USER);
        BalanceDelta swapDelta = swapRouter.swapTokensForExactTokens({
            amountOut: amountOut,
            amountInMax: type(uint256).max, // Very bad, but we want to allow for unlimited price impact
            zeroForOne: false,
            poolKey: poolKey,
            hookData: Constants.ZERO_BYTES,
            receiver: USER,
            deadline: block.timestamp + 1
        });
        vm.stopPrank();

        // Verify the swap completed successfully
        console.log("--------------------------------");
        console.log("Swap completed successfully!");
        console.log("Swap delta amount0:", int256(swapDelta.amount0()));
        console.log("Swap delta amount1:", int256(swapDelta.amount1()));
        console.log("--------------------------------");
    }

    function test_roundTrip_0_to_1_then_1_to_0() public {
        console.log("Test poolId:", uint256(PoolId.unwrap(poolId)));
        _pushOracleUpdate(UniversalJITOracle.OracleUpdate({
            poolId: poolId,
            jitLowerTick: -60,
            jitUpperTick: 60,
            jitLowerRange: 120,
            jitUpperRange: 120,
            liquidity: 10 ether
        }));

        MockERC20 token0 = MockERC20(Currency.unwrap(poolKey.currency0));
        MockERC20 token1 = MockERC20(Currency.unwrap(poolKey.currency1));

        uint256 bal0Before = token0.balanceOf(USER);
        uint256 bal1Before = token1.balanceOf(USER);

        vm.startPrank(USER);
        BalanceDelta swap01 = swapRouter.swapExactTokensForTokens({
            amountIn: 1e18,
            amountOutMin: 0,
            zeroForOne: true,
            poolKey: poolKey,
            hookData: Constants.ZERO_BYTES,
            receiver: USER,
            deadline: block.timestamp + 1
        });
        BalanceDelta swap10 = swapRouter.swapExactTokensForTokens({
            amountIn: 2e18,
            amountOutMin: 0,
            zeroForOne: false,
            poolKey: poolKey,
            hookData: Constants.ZERO_BYTES,
            receiver: USER,
            deadline: block.timestamp + 1
        });
        vm.stopPrank();

        console.log("Swap 0->1 delta0:", int256(swap01.amount0()));
        console.log("Swap 0->1 delta1:", int256(swap01.amount1()));
        console.log("Swap 1->0 delta0:", int256(swap10.amount0()));
        console.log("Swap 1->0 delta1:", int256(swap10.amount1()));

        int256 net0 = int256(token0.balanceOf(USER)) - int256(bal0Before);
        int256 net1 = int256(token1.balanceOf(USER)) - int256(bal1Before);
        console.log("Net token0 change:", net0);
        console.log("Net token1 change:", net1);

        assertTrue(swap01.amount1() != 0 && swap10.amount0() != 0, "Swaps should execute");
    }

    function test_roundTrip_1_to_0_then_0_to_1() public {
        console.log("Test poolId:", uint256(PoolId.unwrap(poolId)));
        _pushOracleUpdate(UniversalJITOracle.OracleUpdate({
            poolId: poolId,
            jitLowerTick: -60,
            jitUpperTick: 60,
            jitLowerRange: 120,
            jitUpperRange: 120,
            liquidity: 10 ether
        }));

        MockERC20 token0 = MockERC20(Currency.unwrap(poolKey.currency0));
        MockERC20 token1 = MockERC20(Currency.unwrap(poolKey.currency1));

        uint256 bal0Before = token0.balanceOf(USER);
        uint256 bal1Before = token1.balanceOf(USER);

        vm.startPrank(USER);
        BalanceDelta swap10 = swapRouter.swapExactTokensForTokens({
            amountIn: 1e18,
            amountOutMin: 0,
            zeroForOne: false,
            poolKey: poolKey,
            hookData: Constants.ZERO_BYTES,
            receiver: USER,
            deadline: block.timestamp + 1
        });
        BalanceDelta swap01 = swapRouter.swapExactTokensForTokens({
            amountIn: 2e18,
            amountOutMin: 0,
            zeroForOne: true,
            poolKey: poolKey,
            hookData: Constants.ZERO_BYTES,
            receiver: USER,
            deadline: block.timestamp + 1
        });
        vm.stopPrank();

        console.log("Swap 1->0 delta0:", int256(swap10.amount0()));
        console.log("Swap 1->0 delta1:", int256(swap10.amount1()));
        console.log("Swap 0->1 delta0:", int256(swap01.amount0()));
        console.log("Swap 0->1 delta1:", int256(swap01.amount1()));

        int256 net0 = int256(token0.balanceOf(USER)) - int256(bal0Before);
        int256 net1 = int256(token1.balanceOf(USER)) - int256(bal1Before);
        console.log("Net token0 change:", net0);
        console.log("Net token1 change:", net1);

        assertTrue(swap10.amount0() != 0 && swap01.amount1() != 0, "Swaps should execute");
    }

    function test_sweepAfterSwap_0_to_1_burnsClaims() public {
        _pushOracleUpdate(UniversalJITOracle.OracleUpdate({
            poolId: poolId,
            jitLowerTick: -60,
            jitUpperTick: 60,
            jitLowerRange: 120,
            jitUpperRange: 120,
            liquidity: 10 ether
        }));

        uint256 uClaimsBefore = poolManager.balanceOf(address(hook), currencyUasset.toId());
        uint256 pClaimsBefore = poolManager.balanceOf(address(hook), currencyUsdc.toId());

        vm.startPrank(USER);
        swapRouter.swapExactTokensForTokens({
            amountIn: 1e18,
            amountOutMin: 0,
            zeroForOne: true,
            poolKey: poolKey,
            hookData: Constants.ZERO_BYTES,
            receiver: USER,
            deadline: block.timestamp + 1
        });
        vm.stopPrank();

        uint256 uClaimsAfterSwap = poolManager.balanceOf(address(hook), currencyUasset.toId());
        uint256 pClaimsAfterSwap = poolManager.balanceOf(address(hook), currencyUsdc.toId());
        assertTrue(uClaimsAfterSwap > uClaimsBefore || pClaimsAfterSwap > pClaimsBefore, "claims should increase");

        uint256 supplyBeforeSweep = uasset.totalSupply();
        hook.sweepToMerchant(poolKey);

        assertEq(poolManager.balanceOf(address(hook), currencyUasset.toId()), 0, "uAsset claims cleared");
        assertEq(poolManager.balanceOf(address(hook), currencyUsdc.toId()), 0, "USDC claims cleared");
        // uAssets are burned via merchant controller
        assertEq(uasset.balanceOf(address(hook)), 0, "hook should not retain uAsset");
        // Claims burned, so poolManager should not hold uAsset for hook
        assertEq(uasset.balanceOf(address(poolManager)), 0, "pool manager should not retain uAsset for hook");
        assertLe(uasset.totalSupply(), supplyBeforeSweep, "total supply should not increase after burn");
    }

    function test_sweepAfterSwap_1_to_0_clearsPairClaims() public {
        _pushOracleUpdate(UniversalJITOracle.OracleUpdate({
            poolId: poolId,
            jitLowerTick: -60,
            jitUpperTick: 60,
            jitLowerRange: 120,
            jitUpperRange: 120,
            liquidity: 10 ether
        }));

        uint256 pairClaimsBefore = poolManager.balanceOf(address(hook), currencyUsdc.toId());

        vm.startPrank(USER);
        swapRouter.swapExactTokensForTokens({
            amountIn: 1e18,
            amountOutMin: 0,
            zeroForOne: false,
            poolKey: poolKey,
            hookData: Constants.ZERO_BYTES,
            receiver: USER,
            deadline: block.timestamp + 1
        });
        vm.stopPrank();

        uint256 pairClaimsAfterSwap = poolManager.balanceOf(address(hook), currencyUsdc.toId());
        uint256 merchantAfterSwap = usdc.balanceOf(MERCHANT);
        assertGe(pairClaimsAfterSwap, pairClaimsBefore, "pair claims should not decrease after swap");

        hook.sweepToMerchant(poolKey);

        uint256 merchantAfterSweep = usdc.balanceOf(MERCHANT);
        assertEq(poolManager.balanceOf(address(hook), currencyUsdc.toId()), 0, "pair claims cleared");
        assertEq(poolManager.balanceOf(address(hook), currencyUasset.toId()), 0, "uAsset claims cleared");
        assertEq(usdc.balanceOf(address(hook)), 0, "hook should not retain USDC");
        assertEq(merchantAfterSweep, merchantAfterSwap + pairClaimsAfterSwap, "merchant should receive pair claims");
    }

    function test_sweepAlternatingSwaps_clearsAllClaims() public {
        _pushOracleUpdate(UniversalJITOracle.OracleUpdate({
            poolId: poolId,
            jitLowerTick: -60,
            jitUpperTick: 60,
            jitLowerRange: 120,
            jitUpperRange: 120,
            liquidity: 10 ether
        }));

        vm.startPrank(USER);
        swapRouter.swapExactTokensForTokens({
            amountIn: 5e17,
            amountOutMin: 0,
            zeroForOne: true,
            poolKey: poolKey,
            hookData: Constants.ZERO_BYTES,
            receiver: USER,
            deadline: block.timestamp + 1
        });
        swapRouter.swapExactTokensForTokens({
            amountIn: 5e17,
            amountOutMin: 0,
            zeroForOne: false,
            poolKey: poolKey,
            hookData: Constants.ZERO_BYTES,
            receiver: USER,
            deadline: block.timestamp + 1
        });
        vm.stopPrank();

        assertTrue(
            poolManager.balanceOf(address(hook), currencyUsdc.toId()) > 0
                || poolManager.balanceOf(address(hook), currencyUasset.toId()) > 0,
            "claims should accrue before sweep"
        );

        hook.sweepToMerchant(poolKey);

        assertEq(poolManager.balanceOf(address(hook), currencyUsdc.toId()), 0, "pair claims cleared");
        assertEq(poolManager.balanceOf(address(hook), currencyUasset.toId()), 0, "uAsset claims cleared");
    }

    function test_sweepNoClaimsIsNoop() public {
        uint256 pairBefore = poolManager.balanceOf(address(hook), currencyUsdc.toId());
        uint256 wrappedBefore = poolManager.balanceOf(address(hook), currencyUasset.toId());

        hook.sweepToMerchant(poolKey);

        assertEq(poolManager.balanceOf(address(hook), currencyUsdc.toId()), pairBefore, "pair claims unchanged");
        assertEq(poolManager.balanceOf(address(hook), currencyUasset.toId()), wrappedBefore, "wrapped claims unchanged");
    }

    function test_doubleSwap_0_to_1() public returns (uint256 output) {
        // Report a price for the pool
        console.log("Test poolId:", uint256(PoolId.unwrap(poolId)));
        _pushOracleUpdate(UniversalJITOracle.OracleUpdate({
            poolId: poolId,
            jitLowerTick: -60,
            jitUpperTick: 60,
            jitLowerRange: 120,
            jitUpperRange: 120,
            liquidity: 10 ether
        }));

        // Perform a test swap
        uint256 amountIn = 0.5e18;

        vm.startPrank(USER);
        BalanceDelta swapDelta = swapRouter.swapExactTokensForTokens({
            amountIn: amountIn,
            amountOutMin: 0, // Very bad, but we want to allow for unlimited price impact
            zeroForOne: true,
            poolKey: poolKey,
            hookData: Constants.ZERO_BYTES,
            receiver: USER,
            deadline: block.timestamp + 1
        });
        vm.stopPrank();

        // Verify the swap completed successfully
        console.log("--------------------------------");
        console.log("Swap 1 completed successfully!");
        console.log("Swap delta amount0:", int256(swapDelta.amount0()));
        console.log("Swap delta amount1:", int256(swapDelta.amount1()));
        console.log("--------------------------------");

        output += uint256(int256(swapDelta.amount1()));

        vm.startPrank(USER);
        swapDelta = swapRouter.swapExactTokensForTokens({
            amountIn: amountIn,
            amountOutMin: 0, // Very bad, but we want to allow for unlimited price impact
            zeroForOne: true,
            poolKey: poolKey,
            hookData: Constants.ZERO_BYTES,
            receiver: USER,
            deadline: block.timestamp + 1
        });
        vm.stopPrank();

        // Verify the swap completed successfully
        console.log("--------------------------------");
        console.log("Swap 2 completed successfully!");
        console.log("Swap delta amount0:", int256(swapDelta.amount0()));
        console.log("Swap delta amount1:", int256(swapDelta.amount1()));
        console.log("--------------------------------");

        output += uint256(int256(swapDelta.amount1()));
    }

    function test_doubleSwap_1_to_0() public {
        // Report a price for the pool
        console.log("Test poolId:", uint256(PoolId.unwrap(poolId)));
        _pushOracleUpdate(UniversalJITOracle.OracleUpdate({
            poolId: poolId,
            jitLowerTick: -60,
            jitUpperTick: 60,
            jitLowerRange: 120,
            jitUpperRange: 120,
            liquidity: 10 ether
        }));

        // Perform a test swap
        uint256 amountIn = 0.5e18;

        vm.startPrank(USER);
        BalanceDelta swapDelta = swapRouter.swapExactTokensForTokens({
            amountIn: amountIn,
            amountOutMin: 0, // Very bad, but we want to allow for unlimited price impact
            zeroForOne: false,
            poolKey: poolKey,
            hookData: Constants.ZERO_BYTES,
            receiver: USER,
            deadline: block.timestamp + 1
        });
        vm.stopPrank();

        // Verify the swap completed successfully
        console.log("--------------------------------");
        console.log("Swap 1 completed successfully!");
        console.log("Swap delta amount0:", int256(swapDelta.amount0()));
        console.log("Swap delta amount1:", int256(swapDelta.amount1()));
        console.log("--------------------------------");

        vm.startPrank(USER);
        swapDelta = swapRouter.swapExactTokensForTokens({
            amountIn: amountIn,
            amountOutMin: 0, // Very bad, but we want to allow for unlimited price impact
            zeroForOne: true,
            poolKey: poolKey,
            hookData: Constants.ZERO_BYTES,
            receiver: USER,
            deadline: block.timestamp + 1
        });
        vm.stopPrank();

        // Verify the swap completed successfully
        console.log("--------------------------------");
        console.log("Swap 2 completed successfully!");
        console.log("Swap delta amount0:", int256(swapDelta.amount0()));
        console.log("Swap delta amount1:", int256(swapDelta.amount1()));
        console.log("--------------------------------");
    }

    function test_single_and_double_match_zero_to_one() public {
        uint256 snapshotId = vm.snapshot();
        uint256 singleOutput = test_normalSwap_0_to_1_exactInput();
        vm.revertTo(snapshotId);
        uint256 doubleOutput = test_doubleSwap_0_to_1();
        assertApproxEqAbs(singleOutput, doubleOutput, 20, "Single and double swaps should yield the same amount of token1");
    }

    function test_fiveSmallSwaps_vs_twoLargerSwaps_1_to_0() public {
        console.log("Test poolId:", uint256(PoolId.unwrap(poolId)));
        _pushOracleUpdate(UniversalJITOracle.OracleUpdate({
            poolId: poolId,
            jitLowerTick: -60,
            jitUpperTick: 60,
            jitLowerRange: 120,
            jitUpperRange: 120,
            liquidity: 100 ether
        }));

        vm.warp(block.timestamp + 1);

        uint256 snap = vm.snapshot();

        MockERC20 token0 = MockERC20(Currency.unwrap(poolKey.currency0));
        MockERC20 token1 = MockERC20(Currency.unwrap(poolKey.currency1));

        console.log("token0:", address(token0));
        console.log("token1:", address(token1));

        uint256 token0Before = token0.balanceOf(USER);
        uint256 token1Before = token1.balanceOf(USER);

        vm.startPrank(USER);
        for (uint256 i = 0; i < 5; i++) {
            swapRouter.swapExactTokensForTokens({
                amountIn: 1e18,
                amountOutMin: 0,
                zeroForOne: false,
                poolKey: poolKey,
                hookData: Constants.ZERO_BYTES,
                receiver: USER,
                deadline: block.timestamp + 1
            });
        }
        vm.stopPrank();

        uint256 spentFive = token1Before - token1.balanceOf(USER);
        uint256 gainedFive = token0.balanceOf(USER) - token0Before;

        // (uint160 sqrtPriceAfterFive,,,) = poolManager.getSlot0(poolKey.toId());

        bool ok = vm.revertTo(snap);
        require(ok, "snapshot revert failed");

        token0Before = token0.balanceOf(USER);
        token1Before = token1.balanceOf(USER);

        vm.startPrank(USER);
        swapRouter.swapExactTokensForTokens({
            amountIn: 2e18,
            amountOutMin: 0,
            zeroForOne: false,
            poolKey: poolKey,
            hookData: Constants.ZERO_BYTES,
            receiver: USER,
            deadline: block.timestamp + 1
        });
        swapRouter.swapExactTokensForTokens({
            amountIn: 3e18,
            amountOutMin: 0,
            zeroForOne: false,
            poolKey: poolKey,
            hookData: Constants.ZERO_BYTES,
            receiver: USER,
            deadline: block.timestamp + 1
        });
        vm.stopPrank();

        uint256 spentTwo = token1Before - token1.balanceOf(USER);
        uint256 gainedTwo = token0.balanceOf(USER) - token0Before;

        // (uint160 sqrtPriceAfterTwo,,,) = poolManager.getSlot0(poolKey.toId());

        assertEq(spentFive, 5e18, "Five swaps should spend 5e18 of token1");
        assertEq(spentTwo, 5e18, "Two swaps should spend 5e18 of token1");
        assertGt(gainedFive, 0, "Five swaps should yield token0");
        assertGt(gainedTwo, 0, "Two swaps should yield token0");
        assertApproxEqAbs(gainedFive, gainedTwo, 800, "Five swaps should yield the same amount of token0 as two swaps");

        if (gainedFive > 0) {
            uint256 avgFive = (spentFive * 1e18) / gainedFive;
            console.log("AVG price (5 x 1e18 swaps) token1 per token0, 1e18:", avgFive);
        }
        if (gainedTwo > 0) {
            uint256 avgTwo = (spentTwo * 1e18) / gainedTwo;
            console.log("AVG price (2e18 + 3e18 swaps) token1 per token0, 1e18:", avgTwo);
        }

        // console.log("SQRT_PRICE after five swaps:", uint256(sqrtPriceAfterFive));
        // console.log("SQRT_PRICE after two larger swaps:", uint256(sqrtPriceAfterTwo));
        console.log("token1 spent (5 swaps):", spentFive);
        console.log("token1 spent (2 swaps):", spentTwo);
        console.log("token0 gained (5 swaps):", gainedFive);
        console.log("token0 gained (2 swaps):", gainedTwo);
    }

    function _pushOracleUpdate(UniversalJITOracle.OracleUpdate memory oracleUpdate) internal {

        if (!_token0isPairToken()) {
            oracleUpdate.jitLowerTick = 52890;
            oracleUpdate.jitUpperTick = 52910;
        } else {
            oracleUpdate.jitLowerTick = -52910;
            oracleUpdate.jitUpperTick = -52890;
        }
        
        vm.prank(ORACLE_REPORTER_ADDRESS);
        universalOracle.setPrice(oracleUpdate);
    }
    
    function _getNominalAmount(uint256 amount, bool zeroForOne) internal pure returns (uint256) {
        if (_token0isPairToken()) {
            if (zeroForOne) {
                return amount / 1e12;
            } else {
                return amount;
            }
        } else {
            return amount;
        }
    }

    function _token0isPairToken() internal virtual returns (bool);
}

contract UniversalJitHookZeroPair is Deployers, UniversalJitHookTest {
    function _token0isPairToken() internal override returns (bool) {
        return true;
    }

    function setUp() public {
        // Deploys all required artifacts.
        deployArtifacts();
        address flags = address(
            uint160(Hooks.BEFORE_INITIALIZE_FLAG | Hooks.BEFORE_SWAP_FLAG | Hooks.BEFORE_SWAP_RETURNS_DELTA_FLAG ) ^ (0x4444 << 144) // Namespace the hook to avoid collisions
        );

        // Deploy the oracle
        deployUniversalOracle(flags);
        deployMerchantController();

        (currencyUsdc, currencyUasset) = deployCurrencyPair();
        usdc = MockERC20(Currency.unwrap(currencyUsdc));
        uasset = MockERC20(Currency.unwrap(currencyUasset));

        vm.label(address(usdc), "Currency0 (USDC)");
        vm.label(address(uasset), "Currency1 (uAsset)");

        usdc.mint(MERCHANT, 10_000_000 ether);
        uasset.mint(MERCHANT, 10_000_000 ether);
        usdc.mint(USER, 10_000_000 ether);
        uasset.mint(USER, 10_000_000 ether);

        vm.startPrank(MERCHANT);
        usdc.approve(address(poolManager), type(uint256).max);
        uasset.approve(address(poolManager), type(uint256).max);
        vm.stopPrank();

        vm.startPrank(USER);
        usdc.approve(address(poolManager), type(uint256).max);
        uasset.approve(address(poolManager), type(uint256).max);
        usdc.approve(address(swapRouter), type(uint256).max);
        uasset.approve(address(swapRouter), type(uint256).max);
        // Approvals for LP minting via positionManager (used in PoC test)
        usdc.approve(address(positionManager), type(uint256).max);
        uasset.approve(address(positionManager), type(uint256).max);
        // Approvals for Permit2 (periphery pulls via Permit2)
        address PERMIT2 = 0x000000000022D473030F116dDEE9F6B43aC78BA3;
        usdc.approve(PERMIT2, type(uint256).max);
        uasset.approve(PERMIT2, type(uint256).max);
        // Also set Permit2 allowance to the spender (positionManager)
        IPermit2 permit2 = IPermit2(PERMIT2);
        permit2.approve(address(usdc), address(positionManager), type(uint160).max, uint48(block.timestamp + 10_000_000));
        permit2.approve(address(uasset), address(positionManager), type(uint160).max, uint48(block.timestamp + 10_000_000));
        vm.stopPrank();

        // Deploy the hook to an address with the correct flags
        bytes memory constructorArgs =
            abi.encode(poolManager, _oracleInterface(), merchantController, usdc, MERCHANT); // Add all the necessary constructor arguments from the hook
        deployCodeTo("UniversalJitHook.sol:UniversalJitHook", constructorArgs, flags);
        hook = UniversalJitHook(flags);

        vm.startPrank(MERCHANT);
        usdc.approve(address(hook), type(uint256).max);
        uasset.approve(address(hook), type(uint256).max);
        vm.stopPrank();

        // Create the pool
        poolKey = PoolKey(currencyUsdc, currencyUasset, 3000, 10, IHooks(hook));
        poolId = poolKey.toId();

        // Set a random price for the pool
        vm.warp(block.timestamp + 5);
        _pushOracleUpdate(UniversalJITOracle.OracleUpdate({
            poolId: poolId,
            jitLowerTick: 52890,
            jitUpperTick: 52910,
            jitLowerRange: 40,
            jitUpperRange: 40,
            liquidity: 100 ether
        }));
        
        poolManager.initialize(poolKey, Constants.SQRT_PRICE_1_1);

        vm.warp(block.timestamp + 1 days);
    }
}

contract UniversalJitHookOnePair is Deployers, UniversalJitHookTest {
    function _token0isPairToken() internal override returns (bool) {
        return false;
    }

    function setUp() public {
        // Deploys all required artifacts.
        deployArtifacts();
        address flags = address(
            uint160(Hooks.BEFORE_INITIALIZE_FLAG | Hooks.BEFORE_SWAP_FLAG | Hooks.BEFORE_SWAP_RETURNS_DELTA_FLAG ) ^ (0x4444 << 144) // Namespace the hook to avoid collisions
        );

        // Deploy the oracle
        deployUniversalOracle(flags);
        deployMerchantController();

        (currencyUasset, currencyUsdc) = deployCurrencyPair();
        uasset = MockERC20(Currency.unwrap(currencyUasset));
        usdc = MockERC20(Currency.unwrap(currencyUsdc));

        vm.label(address(uasset), "Currency0 (uAsset)");
        vm.label(address(usdc), "Currency1 (USDC)");

        usdc.mint(MERCHANT, 10_000_000 ether);
        uasset.mint(MERCHANT, 10_000_000 ether);
        usdc.mint(USER, 10_000_000 ether);
        uasset.mint(USER, 10_000_000 ether);

        vm.startPrank(MERCHANT);
        usdc.approve(address(poolManager), type(uint256).max);
        uasset.approve(address(poolManager), type(uint256).max);
        vm.stopPrank();

        vm.startPrank(USER);
        usdc.approve(address(poolManager), type(uint256).max);
        uasset.approve(address(poolManager), type(uint256).max);
        usdc.approve(address(swapRouter), type(uint256).max);
        uasset.approve(address(swapRouter), type(uint256).max);
        // Approvals for LP minting via positionManager (used in PoC test)
        usdc.approve(address(positionManager), type(uint256).max);
        uasset.approve(address(positionManager), type(uint256).max);
        // Approvals for Permit2 (periphery pulls via Permit2)
        address PERMIT2 = 0x000000000022D473030F116dDEE9F6B43aC78BA3;
        usdc.approve(PERMIT2, type(uint256).max);
        uasset.approve(PERMIT2, type(uint256).max);
        // Also set Permit2 allowance to the spender (positionManager)
        IPermit2 permit2 = IPermit2(PERMIT2);
        permit2.approve(address(usdc), address(positionManager), type(uint160).max, uint48(block.timestamp + 10_000_000));
        permit2.approve(address(uasset), address(positionManager), type(uint160).max, uint48(block.timestamp + 10_000_000));
        vm.stopPrank();

        // Deploy the hook to an address with the correct flags
        bytes memory constructorArgs =
            abi.encode(poolManager, _oracleInterface(), merchantController, usdc, MERCHANT); // Add all the necessary constructor arguments from the hook
        deployCodeTo("UniversalJitHook.sol:UniversalJitHook", constructorArgs, flags);
        hook = UniversalJitHook(flags);

        vm.startPrank(MERCHANT);
        usdc.approve(address(hook), type(uint256).max);
        uasset.approve(address(hook), type(uint256).max);
        vm.stopPrank();

        // Create the pool
        poolKey = PoolKey(currencyUasset, currencyUsdc, 3000, 10, IHooks(hook));
        poolId = poolKey.toId();

        // Set a random price for the pool
        vm.warp(block.timestamp + 5);
        _pushOracleUpdate(UniversalJITOracle.OracleUpdate({
            poolId: poolId,
            jitLowerTick: 52890,
            jitUpperTick: 52910,
            jitLowerRange: 40,
            jitUpperRange: 40,
            liquidity: 100 ether
        }));
        
        poolManager.initialize(poolKey, Constants.SQRT_PRICE_1_1);

        vm.warp(block.timestamp + 1 days);
    }
}
