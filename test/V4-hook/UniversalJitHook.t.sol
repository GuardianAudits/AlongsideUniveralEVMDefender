// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {Test} from "forge-std/Test.sol";
import {console2 as console} from "forge-std/console2.sol";

import {IHooks} from "@uniswap/v4-core/src/interfaces/IHooks.sol";
import {Hooks} from "@uniswap/v4-core/src/libraries/Hooks.sol";
import {TickMath} from "@uniswap/v4-core/src/libraries/TickMath.sol";
import {IPoolManager, ModifyLiquidityParams, SwapParams} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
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
import {BlacklistWrappedAssetMock} from "../Mocks/BlacklistWrappedAssetMock.sol";
import {IMinimalJITOracle, OracleReport} from "src/v4-hook/interfaces/IMinimalJITOracle.sol";
import {MockMerchantController} from "../Helpers/utils/mocks/MockMerchantController.sol";
import {IMinimalMerchantController} from "src/v4-hook/interfaces/IMinimalMerchantController.sol";
import {HookInvariants} from "./Invariants.sol";
interface IPermit2 {
    function approve(address token, address spender, uint160 amount, uint48 expiration) external;
}

abstract contract UniversalJitHookTest is Test, Deployers {
    using StateLibrary for IPoolManager;

    address immutable MERCHANT;
    address immutable USER;
    
    Currency currencyUsdc;
    Currency currencyUasset;

    PoolKey poolKey;

    UniversalJitHook hook;
    PoolId poolId;

    BlacklistWrappedAssetMock usdc;
    BlacklistWrappedAssetMock uasset;

    Unlocker unlocker;

    constructor() {
        MERCHANT = makeAddr("MERCHANT");
        USER = makeAddr("USER");
    }

    function test_blacklisted_user_cannot_swap_zero_for_one() public {
        // Blacklist the USER on the uAsset token (non-pair token)
        uasset.setUserBlacklist(USER, true);
        console.log("User blacklisted:", USER);
        uint256 amountIn = _getNominalAmountIn(1e18, true);

        vm.startPrank(USER, USER);
        vm.expectRevert();
        swapRouter.swapExactTokensForTokens({
            amountIn: amountIn,
            amountOutMin: 0,
            zeroForOne: true,
            poolKey: poolKey,
            hookData: Constants.ZERO_BYTES,
            receiver: USER,
            deadline: block.timestamp + 1
        });
        vm.stopPrank();
    }

    function test_blacklisted_user_cannot_swap_one_for_zero() public {
        // Blacklist the USER on the uAsset token (non-pair token)
        uasset.setUserBlacklist(USER, true);

        uint256 amountIn = _getNominalAmountIn(1e18, false);

        vm.startPrank(USER, USER);
        vm.expectRevert();
        swapRouter.swapExactTokensForTokens({
            amountIn: amountIn,
            amountOutMin: 0,
            zeroForOne: false,
            poolKey: poolKey,
            hookData: Constants.ZERO_BYTES,
            receiver: USER,
            deadline: block.timestamp + 1
        });
        vm.stopPrank();
    }


    function test_normalSwap_0_to_1_exactInput() public returns (uint256 output) {
        // Perform a test swap
        uint256 amountIn = _getNominalAmountIn(1e18, true);

        console.log("Amount in:", amountIn);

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

    function test_normalSwap_0_to_1_exactOutput() public {
        // Perform a test swap
        uint256 amountOut = _getNominalAmountOut(1e18, true);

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

    function test_normalSwap_1_to_0_exactInput() public returns (uint256) {
        // Perform a test swap
        uint256 amountIn = _getNominalAmountIn(1e18, false);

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

        return uint256(int256(swapDelta.amount0()));
    }

    function test_normalSwap_1_to_0_exactOutput() public {
        // Perform a test swap
        uint256 amountOut = _getNominalAmountOut(1e18, false);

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
        BlacklistWrappedAssetMock token0 = BlacklistWrappedAssetMock(Currency.unwrap(poolKey.currency0));
        BlacklistWrappedAssetMock token1 = BlacklistWrappedAssetMock(Currency.unwrap(poolKey.currency1));

        uint256 bal0Before = token0.balanceOf(USER);
        uint256 bal1Before = token1.balanceOf(USER);

        vm.startPrank(USER);
        BalanceDelta swap01 = swapRouter.swapExactTokensForTokens({
            amountIn: _getNominalAmountIn(1e18, true),
            amountOutMin: 0,
            zeroForOne: true,
            poolKey: poolKey,
            hookData: Constants.ZERO_BYTES,
            receiver: USER,
            deadline: block.timestamp + 1
        });
        BalanceDelta swap10 = swapRouter.swapExactTokensForTokens({
            amountIn: _getNominalAmountIn(2e18, false),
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
        BlacklistWrappedAssetMock token0 = BlacklistWrappedAssetMock(Currency.unwrap(poolKey.currency0));
        BlacklistWrappedAssetMock token1 = BlacklistWrappedAssetMock(Currency.unwrap(poolKey.currency1));

        uint256 bal0Before = token0.balanceOf(USER);
        uint256 bal1Before = token1.balanceOf(USER);

        vm.startPrank(USER);
        BalanceDelta swap10 = swapRouter.swapExactTokensForTokens({
            amountIn: _getNominalAmountIn(1e18, false),
            amountOutMin: 0,
            zeroForOne: false,
            poolKey: poolKey,
            hookData: Constants.ZERO_BYTES,
            receiver: USER,
            deadline: block.timestamp + 1
        });
        BalanceDelta swap01 = swapRouter.swapExactTokensForTokens({
            amountIn: _getNominalAmountIn(2e18, true),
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
        bool pairIsToken0 = _token0isPairToken();
        uint256 uClaimsBefore = poolManager.balanceOf(address(hook), currencyUasset.toId());
        uint256 pClaimsBefore = poolManager.balanceOf(address(hook), currencyUsdc.toId());

        vm.startPrank(USER);
        swapRouter.swapExactTokensForTokens({
            amountIn: _getNominalAmountIn(1e18, true),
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
        uint256 merchantPairBefore = usdc.balanceOf(MERCHANT);
        uint256 pairClaims = pClaimsAfterSwap;

        hook.sweepToMerchant(poolKey);

        assertEq(poolManager.balanceOf(address(hook), currencyUasset.toId()), 0, "uAsset claims cleared");
        assertEq(poolManager.balanceOf(address(hook), currencyUsdc.toId()), 0, "USDC claims cleared");
        // uAssets are burned via merchant controller
        assertEq(uasset.balanceOf(address(hook)), 0, "hook should not retain uAsset");
        // Claims burned, so poolManager should not hold uAsset for hook
        assertEq(uasset.balanceOf(address(poolManager)), 0, "pool manager should not retain uAsset for hook");
        uint256 supplyAfterSweep = uasset.totalSupply();

        if (pairIsToken0) {
            // Pair is currency0 (USDC). zeroForOne pays USDC -> claims in USDC, expect transfer to merchant
            assertEq(supplyAfterSweep, supplyBeforeSweep, "uAsset supply should not change when paying pair token");
            assertEq(
                usdc.balanceOf(MERCHANT),
                merchantPairBefore + pairClaims,
                "merchant should receive swept pair claims"
            );
        } else {
            // Pair is currency1 (USDC). zeroForOne pays uAsset -> claims in uAsset, expect burn
            if (uClaimsAfterSwap > 0) {
                assertLt(supplyAfterSweep, supplyBeforeSweep, "total supply should decrease after burn");
            } else {
                assertEq(supplyAfterSweep, supplyBeforeSweep, "supply unchanged when no uAsset claims");
            }
            assertEq(usdc.balanceOf(MERCHANT), merchantPairBefore, "merchant USDC should not change on burn");
        }
    }

    function test_sweepAfterSwap_1_to_0_clearsPairClaims() public {
        bool pairIsToken0 = _token0isPairToken();
        uint256 pairClaimsBefore = poolManager.balanceOf(address(hook), currencyUsdc.toId());
        uint256 uClaimsBefore = poolManager.balanceOf(address(hook), currencyUasset.toId());

        vm.startPrank(USER);
        swapRouter.swapExactTokensForTokens({
            amountIn: _getNominalAmountIn(1e18, false),
            amountOutMin: 0,
            zeroForOne: false,
            poolKey: poolKey,
            hookData: Constants.ZERO_BYTES,
            receiver: USER,
            deadline: block.timestamp + 1
        });
        vm.stopPrank();

        uint256 pairClaimsAfterSwap = poolManager.balanceOf(address(hook), currencyUsdc.toId());
        uint256 uClaimsAfterSwap = poolManager.balanceOf(address(hook), currencyUasset.toId());
        uint256 merchantAfterSwap = usdc.balanceOf(MERCHANT);
        uint256 supplyBefore = uasset.totalSupply();
        assertGe(pairClaimsAfterSwap, pairClaimsBefore, "pair claims should not decrease after swap");

        hook.sweepToMerchant(poolKey);

        uint256 merchantAfterSweep = usdc.balanceOf(MERCHANT);
        assertEq(poolManager.balanceOf(address(hook), currencyUsdc.toId()), 0, "pair claims cleared");
        assertEq(poolManager.balanceOf(address(hook), currencyUasset.toId()), 0, "uAsset claims cleared");
        assertEq(usdc.balanceOf(address(hook)), 0, "hook should not retain USDC");
        uint256 supplyAfter = uasset.totalSupply();

        if (pairIsToken0) {
            // Pair is currency0 (USDC). Swap 1->0 pays uAsset, so claims are uAsset and should burn.
            assertGe(uClaimsAfterSwap, uClaimsBefore, "uAsset claims should not decrease after swap");
            if (uClaimsAfterSwap > 0) {
                assertLt(supplyAfter, supplyBefore, "uAsset supply should decrease after burn");
            } else {
                assertEq(supplyAfter, supplyBefore, "uAsset supply unchanged when no claims");
            }
            assertEq(merchantAfterSweep, merchantAfterSwap, "merchant USDC should not change on burn sweep");
        } else {
            // Pair is currency1 (USDC). Swap 1->0 pays USDC, so claims are USDC and should transfer to merchant.
            assertEq(supplyAfter, supplyBefore, "uAsset supply should not change when sweeping pair claims");
            assertEq(
                merchantAfterSweep,
                merchantAfterSwap + pairClaimsAfterSwap,
                "merchant should receive the swept pair claims"
            );
        }
    }

    function test_sweepAlternatingSwaps_clearsAllClaims() public {
        vm.startPrank(USER);
        swapRouter.swapExactTokensForTokens({
            amountIn: _getNominalAmountIn(5e17, true),
            amountOutMin: 0,
            zeroForOne: true,
            poolKey: poolKey,
            hookData: Constants.ZERO_BYTES,
            receiver: USER,
            deadline: block.timestamp + 1
        });
        swapRouter.swapExactTokensForTokens({
            amountIn: _getNominalAmountIn(5e17, false),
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

    function test_clearCurrencyClaims_pairClaims_are_cleared_and_sent() public {
        bool pairIsToken0 = _token0isPairToken();

        // First swap: create a large amount of pair-token (USDC) claims on the hook
        uint256 createAmount = _getNominalAmountIn(5e18, pairIsToken0 ? true : false);
        vm.startPrank(USER);
        swapRouter.swapExactTokensForTokens({
            amountIn: createAmount,
            amountOutMin: 0,
            zeroForOne: pairIsToken0, // zero-for-one when pair is token0, one-for-zero otherwise
            poolKey: poolKey,
            hookData: Constants.ZERO_BYTES,
            receiver: USER,
            deadline: block.timestamp + 1
        });
        vm.stopPrank();

        uint256 pairClaimsBefore = poolManager.balanceOf(address(hook), currencyUsdc.toId());
        assertGt(pairClaimsBefore, 0, "pair claims should accrue after first swap");

        // Second swap: require the hook to settle a smaller USDC amount, forcing _clearCurrencyClaims to clean leftovers
        bool consumeZeroForOne = !pairIsToken0; // opposite direction so hook pays out pair token
        uint256 consumeAmount = _getNominalAmountIn(5e17, consumeZeroForOne);
        uint256 expectedPairOut = _expectedSwapOut(consumeZeroForOne, consumeAmount);
        assertLt(expectedPairOut, pairClaimsBefore, "expected payout should be below existing claims to trigger clearing");

        uint256 merchantBefore = usdc.balanceOf(MERCHANT);

        vm.startPrank(USER);
        swapRouter.swapExactTokensForTokens({
            amountIn: consumeAmount,
            amountOutMin: 0,
            zeroForOne: consumeZeroForOne,
            poolKey: poolKey,
            hookData: Constants.ZERO_BYTES,
            receiver: USER,
            deadline: block.timestamp + 1
        });
        vm.stopPrank();

        assertEq(
            poolManager.balanceOf(address(hook), currencyUsdc.toId()),
            0,
            "pair claims should be cleared immediately"
        );
        assertGt(usdc.balanceOf(MERCHANT), merchantBefore, "merchant should receive cleared pair claims");
    }

    function test_clearCurrencyClaims_uassetClaims_are_cleared_and_burned() public {
        bool pairIsToken0 = _token0isPairToken();

        // First swap: create a large amount of uAsset claims on the hook
        bool createZeroForOne = !pairIsToken0; // mint uAsset claims: one-for-zero when pair is token0, zero-for-one otherwise
        uint256 createAmount = _getNominalAmountIn(5e18, createZeroForOne);
        vm.startPrank(USER);
        swapRouter.swapExactTokensForTokens({
            amountIn: createAmount,
            amountOutMin: 0,
            zeroForOne: createZeroForOne,
            poolKey: poolKey,
            hookData: Constants.ZERO_BYTES,
            receiver: USER,
            deadline: block.timestamp + 1
        });
        vm.stopPrank();

        uint256 uClaimsBefore = poolManager.balanceOf(address(hook), currencyUasset.toId());
        assertGt(uClaimsBefore, 0, "uAsset claims should accrue after first swap");

        // Second swap: require the hook to pay out fewer uAssets than outstanding claims to trigger clearing and burn
        bool settleZeroForOne = pairIsToken0; // pay out uAsset: zero-for-one when pair is token0, one-for-zero otherwise
        uint256 consumeAmount = _getNominalAmountIn(5e17, settleZeroForOne);
        uint256 expectedUOut = _expectedSwapOut(settleZeroForOne, consumeAmount);
        assertLt(expectedUOut, uClaimsBefore, "expected uAsset payout should be below claims to trigger clearing");

        uint256 supplyBefore = uasset.totalSupply();

        vm.startPrank(USER);
        swapRouter.swapExactTokensForTokens({
            amountIn: consumeAmount,
            amountOutMin: 0,
            zeroForOne: settleZeroForOne,
            poolKey: poolKey,
            hookData: Constants.ZERO_BYTES,
            receiver: USER,
            deadline: block.timestamp + 1
        });
        vm.stopPrank();

        assertEq(
            poolManager.balanceOf(address(hook), currencyUasset.toId()),
            0,
            "uAsset claims should be cleared immediately"
        );
        assertLt(uasset.totalSupply(), supplyBefore, "clearing uAsset claims should burn supply");
    }

    function test_doubleSwap_0_to_1() public returns (uint256 output) {
        // Perform a test swap
        uint256 amountIn = _getNominalAmount(0.5e18, true);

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

    function test_doubleSwap_1_to_0() public returns (uint256 output) {
        // Perform a test swap
        uint256 amountIn = _getNominalAmount(0.5e18, false);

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

        output += uint256(int256(swapDelta.amount0()));

        vm.startPrank(USER);
        swapDelta = swapRouter.swapExactTokensForTokens({
            amountIn: amountIn,
            amountOutMin: 0, // Very bad, but we want to allow for unlimited price impact
            zeroForOne: false,
            poolKey: poolKey,
            hookData: Constants.ZERO_BYTES,
            receiver: USER,
            deadline: block.timestamp + 1
        });
        vm.stopPrank();

        console.log("Merchant balance of USDC:", usdc.balanceOf(MERCHANT));

        // Verify the swap completed successfully
        console.log("--------------------------------");
        console.log("Swap 2 completed successfully!");
        console.log("Swap delta amount0:", int256(swapDelta.amount0()));
        console.log("Swap delta amount1:", int256(swapDelta.amount1()));
        console.log("--------------------------------");

        output += uint256(int256(swapDelta.amount0()));
        
    }

    function test_single_and_double_match_zero_to_one() public {
        uint256 snapshotId = vm.snapshot();
        uint256 singleOutput = test_normalSwap_0_to_1_exactInput();

        console.log("Single output:", singleOutput);
        vm.revertTo(snapshotId);
        uint256 doubleOutput = test_doubleSwap_0_to_1();
        console.log("Double output:", doubleOutput);
        assertApproxEqAbs(singleOutput, doubleOutput, 2, "Single and double swaps should yield the same amount of token1");
    }

    function test_single_and_double_match_one_to_zero() public {
        uint256 snapshotId = vm.snapshot();
        uint256 singleOutput = test_normalSwap_1_to_0_exactInput();
        vm.revertTo(snapshotId);
        uint256 doubleOutput = test_doubleSwap_1_to_0();
        assertApproxEqAbs(singleOutput, doubleOutput, 1e3, "Single and double swaps should yield the same amount of token1");
    }

    function test_swapSlippage_0_to_1_succeeds() public {
        uint256 amountIn = _getNominalAmountIn(1e18, true);
        uint256 expectedOut = _expectedSwapOut(true, amountIn);
        require(expectedOut > 0, "expectedOut should be > 0");
        uint256 minOut = expectedOut - expectedOut / 20; // 5% slippage buffer

        vm.startPrank(USER);
        swapRouter.swapExactTokensForTokens({
            amountIn: amountIn,
            amountOutMin: minOut,
            zeroForOne: true,
            poolKey: poolKey,
            hookData: Constants.ZERO_BYTES,
            receiver: USER,
            deadline: block.timestamp + 1
        });
        vm.stopPrank();
    }

    function test_swapSlippage_0_to_1_revertsOnTooHighMin() public {
        uint256 amountIn = _getNominalAmountIn(1e18, true);
        uint256 expectedOut = _expectedSwapOut(true, amountIn);
        uint256 minOut = expectedOut + 1;

        vm.startPrank(USER);
        vm.expectRevert();
        swapRouter.swapExactTokensForTokens({
            amountIn: amountIn,
            amountOutMin: minOut,
            zeroForOne: true,
            poolKey: poolKey,
            hookData: Constants.ZERO_BYTES,
            receiver: USER,
            deadline: block.timestamp + 1
        });
        vm.stopPrank();
    }

    function test_swapSlippage_1_to_0_succeeds() public {
        uint256 amountIn = _getNominalAmountIn(1e18, false);
        uint256 expectedOut = _expectedSwapOut(false, amountIn);
        require(expectedOut > 0, "expectedOut should be > 0");
        uint256 minOut = expectedOut - expectedOut / 20; // 5% slippage buffer

        vm.startPrank(USER);
        swapRouter.swapExactTokensForTokens({
            amountIn: amountIn,
            amountOutMin: minOut,
            zeroForOne: false,
            poolKey: poolKey,
            hookData: Constants.ZERO_BYTES,
            receiver: USER,
            deadline: block.timestamp + 1
        });
        vm.stopPrank();
    }

    function test_swapSlippage_1_to_0_revertsOnTooHighMin() public {
        uint256 amountIn = _getNominalAmountIn(1e18, false);
        uint256 expectedOut = _expectedSwapOut(false, amountIn);
        uint256 minOut = expectedOut + 1;

        vm.startPrank(USER);
        vm.expectRevert();
        swapRouter.swapExactTokensForTokens({
            amountIn: amountIn,
            amountOutMin: minOut,
            zeroForOne: false,
            poolKey: poolKey,
            hookData: Constants.ZERO_BYTES,
            receiver: USER,
            deadline: block.timestamp + 1
        });
        vm.stopPrank();
    }

    function test_swapDeadline_0_to_1_succeeds() public {
        vm.startPrank(USER);
        swapRouter.swapExactTokensForTokens({
            amountIn: _getNominalAmountIn(1e18, true),
            amountOutMin: 0,
            zeroForOne: true,
            poolKey: poolKey,
            hookData: Constants.ZERO_BYTES,
            receiver: USER,
            deadline: block.timestamp + 100
        });
        vm.stopPrank();
    }

    function test_swapDeadline_0_to_1_revertsExpired() public {
        vm.startPrank(USER);
        vm.expectRevert();
        swapRouter.swapExactTokensForTokens({
            amountIn: _getNominalAmountIn(1e18, true),
            amountOutMin: 0,
            zeroForOne: true,
            poolKey: poolKey,
            hookData: Constants.ZERO_BYTES,
            receiver: USER,
            deadline: block.timestamp - 1
        });
        vm.stopPrank();
    }

    function test_swapDeadline_1_to_0_succeeds() public {
        vm.startPrank(USER);
        swapRouter.swapExactTokensForTokens({
            amountIn: _getNominalAmountIn(1e18, false),
            amountOutMin: 0,
            zeroForOne: false,
            poolKey: poolKey,
            hookData: Constants.ZERO_BYTES,
            receiver: USER,
            deadline: block.timestamp + 100
        });
        vm.stopPrank();
    }

    function test_swapDeadline_1_to_0_revertsExpired() public {
        vm.startPrank(USER);
        vm.expectRevert();
        swapRouter.swapExactTokensForTokens({
            amountIn: _getNominalAmountIn(1e18, false),
            amountOutMin: 0,
            zeroForOne: false,
            poolKey: poolKey,
            hookData: Constants.ZERO_BYTES,
            receiver: USER,
            deadline: block.timestamp - 1
        });
        vm.stopPrank();
    }

    function test_fiveSmallSwaps_vs_twoLargerSwaps_0_to_1() public {
        uint256 snap = vm.snapshot();

        BlacklistWrappedAssetMock token0 = BlacklistWrappedAssetMock(Currency.unwrap(poolKey.currency0));
        BlacklistWrappedAssetMock token1 = BlacklistWrappedAssetMock(Currency.unwrap(poolKey.currency1));

        console.log("token0:", address(token0));
        console.log("token1:", address(token1));

        uint256 token0Before = token0.balanceOf(USER);
        uint256 token1Before = token1.balanceOf(USER);

        vm.startPrank(USER);
        for (uint256 i = 0; i < 5; i++) {
            swapRouter.swapExactTokensForTokens({
                amountIn: _getNominalAmountIn(1e18, true),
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
            amountIn: _getNominalAmountIn(3e18, true),
            amountOutMin: 0,
            zeroForOne: true,
            poolKey: poolKey,
            hookData: Constants.ZERO_BYTES,
            receiver: USER,
            deadline: block.timestamp + 1
        });
        swapRouter.swapExactTokensForTokens({
            amountIn: _getNominalAmountIn(2e18, true),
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

        assertEq(spentFive, _getNominalAmountIn(5e18, true), "Five swaps should spend 5e18 of token0");
        assertEq(spentTwo, _getNominalAmountIn(5e18, true), "Two swaps should spend 5e18 of token0");
        assertGt(gainedFive, 0, "Five swaps should yield token1");
        assertGt(gainedTwo, 0, "Two swaps should yield token1");
        assertApproxEqAbs(gainedFive, gainedTwo, 5, "Five swaps should yield the same amount of token1 as two swaps");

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

    function test_beforeAddLiquidity_reverts() public {
        ModifyLiquidityParams memory params =
            ModifyLiquidityParams({tickLower: -10, tickUpper: 10, liquidityDelta: 1, salt: 0});

        vm.expectRevert();  // Returns WrappedError with UnsupportedOperation selector
        unlocker.unlockModify(poolKey, params, Constants.ZERO_BYTES);
    }

    function test_beforeRemoveLiquidity_reverts() public {
        ModifyLiquidityParams memory params =
            ModifyLiquidityParams({tickLower: -10, tickUpper: 10, liquidityDelta: -1, salt: 0});

        vm.expectRevert();  // Returns WrappedError with UnsupportedOperation selector
        unlocker.unlockModify(poolKey, params, Constants.ZERO_BYTES);
    }

    function test_beforeDonate_reverts() public {
        vm.expectRevert();  // Returns WrappedError with UnsupportedOperation selector
        unlocker.unlockDonate(poolKey, 1, 1, Constants.ZERO_BYTES);
    }

    function test_fiveSmallSwaps_vs_twoLargerSwaps_1_to_0() public {
        uint256 snap = vm.snapshot();

        BlacklistWrappedAssetMock token0 = BlacklistWrappedAssetMock(Currency.unwrap(poolKey.currency0));
        BlacklistWrappedAssetMock token1 = BlacklistWrappedAssetMock(Currency.unwrap(poolKey.currency1));

        console.log("token0:", address(token0));
        console.log("token1:", address(token1));

        uint256 token0Before = token0.balanceOf(USER);
        uint256 token1Before = token1.balanceOf(USER);

        vm.startPrank(USER);
        for (uint256 i = 0; i < 5; i++) {
            swapRouter.swapExactTokensForTokens({
                amountIn: _getNominalAmountIn(1e18, false),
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
            amountIn: _getNominalAmountIn(2e18, false),
            amountOutMin: 0,
            zeroForOne: false,
            poolKey: poolKey,
            hookData: Constants.ZERO_BYTES,
            receiver: USER,
            deadline: block.timestamp + 1
        });
        swapRouter.swapExactTokensForTokens({
            amountIn: _getNominalAmountIn(3e18, false),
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

        assertEq(spentFive, _getNominalAmountIn(5e18, false), "Five swaps should spend 5e18 of token1");
        assertEq(spentTwo, _getNominalAmountIn(5e18, false), "Two swaps should spend 5e18 of token1");
        assertGt(gainedFive, 0, "Five swaps should yield token0");
        assertGt(gainedTwo, 0, "Two swaps should yield token0");
        assertApproxEqAbs(gainedFive, gainedTwo, 3e3, "Five swaps should yield the same amount of token0 as two swaps");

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

    function test_tenSmallSwaps_vs_oneLargeSwap_0_to_1() public {
        uint256 snap = vm.snapshot();

        BlacklistWrappedAssetMock token0 = BlacklistWrappedAssetMock(Currency.unwrap(poolKey.currency0));
        BlacklistWrappedAssetMock token1 = BlacklistWrappedAssetMock(Currency.unwrap(poolKey.currency1));

        console.log("token0:", address(token0));
        console.log("token1:", address(token1));

        uint256 token0Before = token0.balanceOf(USER);
        uint256 token1Before = token1.balanceOf(USER);

        vm.startPrank(USER);
        for (uint256 i = 0; i < 10; i++) {
            swapRouter.swapExactTokensForTokens({
                amountIn: _getNominalAmountIn((i + 1) * 500e18, true),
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
            amountIn: _getNominalAmountIn(27_500e18, true),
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

        assertEq(spentFive, _getNominalAmountIn(27_500e18, true), "Five swaps should spend 27_500e18 of token0");
        assertEq(spentTwo, _getNominalAmountIn(27_500e18, true), "Two swaps should spend 27_500e18 of token0");
        assertGt(gainedFive, 0, "Ten swaps should yield token1");
        assertGt(gainedTwo, 0, "One large swap should yield token1");
        assertApproxEqAbs(gainedFive, gainedTwo, 5, "Ten swaps should yield the same amount of token1 as one large swap");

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
        console.log("token0 spent (10 swaps):", spentFive);
        console.log("token0 spent (1 large swap):", spentTwo);
        console.log("token1 gained (10 swaps):", gainedFive);
        console.log("token1 gained (1 large swap):", gainedTwo);
    }

    function test_tenSmallSwaps_vs_oneLargerSwaps_1_to_0() public {
        uint256 snap = vm.snapshot();

        BlacklistWrappedAssetMock token0 = BlacklistWrappedAssetMock(Currency.unwrap(poolKey.currency0));
        BlacklistWrappedAssetMock token1 = BlacklistWrappedAssetMock(Currency.unwrap(poolKey.currency1));

        console.log("token0:", address(token0));
        console.log("token1:", address(token1));

        uint256 token0Before = token0.balanceOf(USER);
        uint256 token1Before = token1.balanceOf(USER);

        vm.startPrank(USER);
        for (uint256 i = 0; i < 10; i++) {
            swapRouter.swapExactTokensForTokens({
                amountIn: _getNominalAmountIn((i + 1) * 500e18, false),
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
            amountIn: _getNominalAmountIn(27_500e18, false),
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

        assertEq(spentFive, _getNominalAmountIn(27_500e18, false), "Ten swaps should spend 27_500e18 of token1");
        assertEq(spentTwo, _getNominalAmountIn(27_500e18, false), "One large swap should spend 27_500e18 of token1");
        assertGt(gainedFive, 0, "Ten swaps should yield token0");
        assertGt(gainedTwo, 0, "One large swap should yield token0");
        assertApproxEqAbs(gainedFive, gainedTwo, 5e3, "Ten swaps should yield the same amount of token0 as one large swap");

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
        console.log("token1 spent (10 swaps):", spentFive);
        console.log("token1 spent (1 large swap):", spentTwo);
        console.log("token0 gained (10 swaps):", gainedFive);
        console.log("token0 gained (1 large swap):", gainedTwo);
    }

    function _pushOracleUpdate(UniversalJITOracle.OracleUpdate memory oracleUpdate) internal {

        if (_token0isPairToken()) {
            oracleUpdate.jitLowerTick = 276_300;
            oracleUpdate.jitUpperTick = 276_440;
        } else {
            oracleUpdate.jitLowerTick = -276_440;
            oracleUpdate.jitUpperTick = -276_300;
        }
        
        vm.prank(ORACLE_REPORTER_ADDRESS);
        universalOracle.setPrice(oracleUpdate);
    }

    function _getNominalAmountIn(uint256 amount, bool zeroForOne) internal pure returns (uint256) {
        return _getNominalAmount(amount, zeroForOne);
    }

    function _getNominalAmountOut(uint256 amount, bool zeroForOne) internal pure returns (uint256) {
        return _getNominalAmount(amount, !zeroForOne);
    }
    
    function _getNominalAmount(uint256 amount, bool zeroForOne) internal pure returns (uint256 nominalAmount) {
        if (_token0isPairToken()) {
            if (zeroForOne) {
                nominalAmount = amount / 1e12;
            } else {
                nominalAmount = amount;
            }
        } else {
            if (zeroForOne) {
                nominalAmount = amount;
            } else {
                nominalAmount = amount / 1e12;
            }
        }

        console.log("Nominal amount:", nominalAmount);
    }

    function _expectedSwapOut(bool zeroForOne, uint256 amountIn) internal returns (uint256) {
        uint256 snap = vm.snapshot();
        BlacklistWrappedAssetMock token0 = BlacklistWrappedAssetMock(Currency.unwrap(poolKey.currency0));
        BlacklistWrappedAssetMock token1 = BlacklistWrappedAssetMock(Currency.unwrap(poolKey.currency1));

        uint256 before0 = token0.balanceOf(USER);
        uint256 before1 = token1.balanceOf(USER);

        vm.startPrank(USER);
        swapRouter.swapExactTokensForTokens({
            amountIn: amountIn,
            amountOutMin: 0,
            zeroForOne: zeroForOne,
            poolKey: poolKey,
            hookData: Constants.ZERO_BYTES,
            receiver: USER,
            deadline: block.timestamp + 1
        });
        vm.stopPrank();

        uint256 outAmount = zeroForOne
            ? token1.balanceOf(USER) - before1
            : token0.balanceOf(USER) - before0;

        bool ok = vm.revertTo(snap);
        require(ok, "snapshot revert failed");
        return outAmount;
    }

    // ============ sqrtPriceLimit Tests ============

    function test_swapWithSqrtPriceLimit_zeroForOne_exactInput_respectsLimit() public {
        uint256 amountIn = _getNominalAmountIn(1e18, true);
        (uint160 sqrtPriceBefore,,,) = poolManager.getSlot0(poolKey.toId());
        
        // Set a price limit that's lower than current price (for zeroForOne, price decreases)
        // Use a price that's about 5% lower
        uint160 sqrtPriceLimit = uint160((uint256(sqrtPriceBefore) * 95) / 100);
        
        // Ensure limit is valid (must be > MIN_SQRT_PRICE for zeroForOne)
        if (sqrtPriceLimit <= TickMath.MIN_SQRT_PRICE) {
            sqrtPriceLimit = TickMath.MIN_SQRT_PRICE + 1;
        }

        vm.startPrank(USER);
        unlocker.unlockSwap(
            poolKey,
            SwapParams({
                zeroForOne: true,
                amountSpecified: -int256(amountIn),
                sqrtPriceLimitX96: sqrtPriceLimit
            }),
            ""
        );
        vm.stopPrank();

        (uint160 sqrtPriceAfter,,,) = poolManager.getSlot0(poolKey.toId());
        
        // Price should not go below the limit
        assertGe(sqrtPriceAfter, sqrtPriceLimit, "Price should respect limit");
        assertLt(sqrtPriceAfter, sqrtPriceBefore, "Price should decrease for zeroForOne");
        
        console.log("SqrtPrice before:", uint256(sqrtPriceBefore));
        console.log("SqrtPrice limit:", uint256(sqrtPriceLimit));
        console.log("SqrtPrice after:", uint256(sqrtPriceAfter));
    }

    function test_swapWithSqrtPriceLimit_oneForZero_exactInput_respectsLimit() public {
        uint256 amountIn = _getNominalAmountIn(1e18, false);
        (uint160 sqrtPriceBefore,,,) = poolManager.getSlot0(poolKey.toId());
        
        // Set a price limit that's higher than current price (for oneForZero, price increases)
        // Use a price that's about 5% higher
        uint160 sqrtPriceLimit = uint160((uint256(sqrtPriceBefore) * 105) / 100);
        
        // Ensure limit is valid (must be < MAX_SQRT_PRICE for oneForZero)
        if (sqrtPriceLimit >= TickMath.MAX_SQRT_PRICE) {
            sqrtPriceLimit = TickMath.MAX_SQRT_PRICE - 1;
        }

        vm.startPrank(USER);
        unlocker.unlockSwap(
            poolKey,
            SwapParams({
                zeroForOne: false,
                amountSpecified: -int256(amountIn),
                sqrtPriceLimitX96: sqrtPriceLimit
            }),
            ""
        );
        vm.stopPrank();

        (uint160 sqrtPriceAfter,,,) = poolManager.getSlot0(poolKey.toId());
        
        // Price should not go above the limit
        assertLe(sqrtPriceAfter, sqrtPriceLimit, "Price should respect limit");
        assertGt(sqrtPriceAfter, sqrtPriceBefore, "Price should increase for oneForZero");
        
        console.log("SqrtPrice before:", uint256(sqrtPriceBefore));
        console.log("SqrtPrice limit:", uint256(sqrtPriceLimit));
        console.log("SqrtPrice after:", uint256(sqrtPriceAfter));
    }

    function test_swapWithSqrtPriceLimit_zeroForOne_exactOutput_respectsLimit() public {
        uint256 amountOut = _getNominalAmountOut(1e18, true);
        (uint160 sqrtPriceBefore,,,) = poolManager.getSlot0(poolKey.toId());
        
        // Set a price limit that's lower than current price
        uint160 sqrtPriceLimit = uint160((uint256(sqrtPriceBefore) * 95) / 100);
        if (sqrtPriceLimit <= TickMath.MIN_SQRT_PRICE) {
            sqrtPriceLimit = TickMath.MIN_SQRT_PRICE + 1;
        }

        vm.startPrank(USER);
        unlocker.unlockSwap(
            poolKey,
            SwapParams({
                zeroForOne: true,
                amountSpecified: int256(amountOut),
                sqrtPriceLimitX96: sqrtPriceLimit
            }),
            ""
        );
        vm.stopPrank();

        (uint160 sqrtPriceAfter,,,) = poolManager.getSlot0(poolKey.toId());
        
        assertGe(sqrtPriceAfter, sqrtPriceLimit, "Price should respect limit");
        assertLt(sqrtPriceAfter, sqrtPriceBefore, "Price should decrease for zeroForOne");
        
        console.log("SqrtPrice before:", uint256(sqrtPriceBefore));
        console.log("SqrtPrice limit:", uint256(sqrtPriceLimit));
        console.log("SqrtPrice after:", uint256(sqrtPriceAfter));
    }

    function test_swapWithSqrtPriceLimit_oneForZero_exactOutput_respectsLimit() public {
        uint256 amountOut = _getNominalAmountOut(1e18, false);
        (uint160 sqrtPriceBefore,,,) = poolManager.getSlot0(poolKey.toId());
        
        // Set a price limit that's higher than current price
        uint160 sqrtPriceLimit = uint160((uint256(sqrtPriceBefore) * 105) / 100);
        if (sqrtPriceLimit >= TickMath.MAX_SQRT_PRICE) {
            sqrtPriceLimit = TickMath.MAX_SQRT_PRICE - 1;
        }

        vm.startPrank(USER);
        unlocker.unlockSwap(
            poolKey,
            SwapParams({
                zeroForOne: false,
                amountSpecified: int256(amountOut),
                sqrtPriceLimitX96: sqrtPriceLimit
            }),
            ""
        );
        vm.stopPrank();

        (uint160 sqrtPriceAfter,,,) = poolManager.getSlot0(poolKey.toId());
        
        assertLe(sqrtPriceAfter, sqrtPriceLimit, "Price should respect limit");
        assertGt(sqrtPriceAfter, sqrtPriceBefore, "Price should increase for oneForZero");
        
        console.log("SqrtPrice before:", uint256(sqrtPriceBefore));
        console.log("SqrtPrice limit:", uint256(sqrtPriceLimit));
        console.log("SqrtPrice after:", uint256(sqrtPriceAfter));
    }

    function test_swapWithSqrtPriceLimit_zeroForOne_hitsLimit() public {
        uint256 amountIn = _getNominalAmountIn(10e18, true); // Large amount to hit limit
        (uint160 sqrtPriceBefore,,,) = poolManager.getSlot0(poolKey.toId());
        
        // Set a restrictive price limit
        uint160 sqrtPriceLimit = uint160((uint256(sqrtPriceBefore) * 90) / 100);
        if (sqrtPriceLimit <= TickMath.MIN_SQRT_PRICE) {
            sqrtPriceLimit = TickMath.MIN_SQRT_PRICE + 1;
        }

        vm.startPrank(USER);
        unlocker.unlockSwap(
            poolKey,
            SwapParams({
                zeroForOne: true,
                amountSpecified: -int256(amountIn),
                sqrtPriceLimitX96: sqrtPriceLimit
            }),
            ""
        );
        vm.stopPrank();

        (uint160 sqrtPriceAfter,,,) = poolManager.getSlot0(poolKey.toId());
        
        // Price should be at or very close to the limit
        assertGe(sqrtPriceAfter, sqrtPriceLimit, "Price should be at or above limit");
        // Allow small rounding differences
        assertLe(sqrtPriceAfter, sqrtPriceLimit + 100, "Price should be close to limit");
        
        console.log("SqrtPrice before:", uint256(sqrtPriceBefore));
        console.log("SqrtPrice limit:", uint256(sqrtPriceLimit));
        console.log("SqrtPrice after:", uint256(sqrtPriceAfter));
    }

    function test_swapWithSqrtPriceLimit_oneForZero_hitsLimit() public {
        uint256 amountIn = _getNominalAmountIn(10e18, false); // Large amount to hit limit
        (uint160 sqrtPriceBefore,,,) = poolManager.getSlot0(poolKey.toId());
        
        // Set a restrictive price limit
        uint160 sqrtPriceLimit = uint160((uint256(sqrtPriceBefore) * 110) / 100);
        if (sqrtPriceLimit >= TickMath.MAX_SQRT_PRICE) {
            sqrtPriceLimit = TickMath.MAX_SQRT_PRICE - 1;
        }

        vm.startPrank(USER);
        unlocker.unlockSwap(
            poolKey,
            SwapParams({
                zeroForOne: false,
                amountSpecified: -int256(amountIn),
                sqrtPriceLimitX96: sqrtPriceLimit
            }),
            ""
        );
        vm.stopPrank();

        (uint160 sqrtPriceAfter,,,) = poolManager.getSlot0(poolKey.toId());
        
        // Price should be at or very close to the limit
        assertLe(sqrtPriceAfter, sqrtPriceLimit, "Price should be at or below limit");
        // Allow small rounding differences
        assertGe(sqrtPriceAfter, sqrtPriceLimit - 100, "Price should be close to limit");
        
        console.log("SqrtPrice before:", uint256(sqrtPriceBefore));
        console.log("SqrtPrice limit:", uint256(sqrtPriceLimit));
        console.log("SqrtPrice after:", uint256(sqrtPriceAfter));
    }

    function test_swapWithSqrtPriceLimit_zeroForOne_noLimit_vs_withLimit() public {
        uint256 amountIn = _getNominalAmountIn(1e18, true);
        (uint160 sqrtPriceBefore,,,) = poolManager.getSlot0(poolKey.toId());
        
        // Take snapshot before first swap
        uint256 snapshot = vm.snapshot();
        
        // First swap without limit (using very low limit that won't be hit)
        vm.startPrank(USER);
        unlocker.unlockSwap(
            poolKey,
            SwapParams({
                zeroForOne: true,
                amountSpecified: -int256(amountIn),
                sqrtPriceLimitX96: TickMath.MIN_SQRT_PRICE + 1 // Effectively no limit
            }),
            ""
        );
        vm.stopPrank();
        
        (uint160 sqrtPriceAfterNoLimit,,,) = poolManager.getSlot0(poolKey.toId());
        
        // Reset pool state for second swap using snapshot
        bool ok = vm.revertTo(snapshot);
        require(ok, "snapshot revert failed");
        
        // Second swap with restrictive limit
        uint160 sqrtPriceLimit = uint160((uint256(sqrtPriceBefore) * 98) / 100);
        if (sqrtPriceLimit <= TickMath.MIN_SQRT_PRICE) {
            sqrtPriceLimit = TickMath.MIN_SQRT_PRICE + 1;
        }
        
        vm.startPrank(USER);
        unlocker.unlockSwap(
            poolKey,
            SwapParams({
                zeroForOne: true,
                amountSpecified: -int256(amountIn),
                sqrtPriceLimitX96: sqrtPriceLimit
            }),
            ""
        );
        vm.stopPrank();
        
        (uint160 sqrtPriceAfterWithLimit,,,) = poolManager.getSlot0(poolKey.toId());
        
        // With limit, price should be higher (less movement)
        assertGt(sqrtPriceAfterWithLimit, sqrtPriceAfterNoLimit, "Price with limit should be higher");
        assertGe(sqrtPriceAfterWithLimit, sqrtPriceLimit, "Price should respect limit");
        
        console.log("SqrtPrice after no limit:", uint256(sqrtPriceAfterNoLimit));
        console.log("SqrtPrice limit:", uint256(sqrtPriceLimit));
        console.log("SqrtPrice after with limit:", uint256(sqrtPriceAfterWithLimit));
    }

    function test_swapWithSqrtPriceLimit_disabledLimit() public {
        uint256 amountIn = _getNominalAmountIn(1e18, true);
        (uint160 sqrtPriceBefore,,,) = poolManager.getSlot0(poolKey.toId());
        
        // Swap with limit set to 0 (disabled)
        vm.startPrank(USER);
        unlocker.unlockSwap(
            poolKey,
            SwapParams({
                zeroForOne: true,
                amountSpecified: -int256(amountIn),
                sqrtPriceLimitX96: 0 // Disabled limit
            }),
            ""
        );
        vm.stopPrank();

        (uint160 sqrtPriceAfter,,,) = poolManager.getSlot0(poolKey.toId());
        
        // Should execute normally without limit constraint
        assertLt(sqrtPriceAfter, sqrtPriceBefore, "Price should decrease");
        assertGt(sqrtPriceAfter, TickMath.MIN_SQRT_PRICE, "Price should be valid");
        
        console.log("SqrtPrice before:", uint256(sqrtPriceBefore));
        console.log("SqrtPrice after (no limit):", uint256(sqrtPriceAfter));
    }

    function _token0isPairToken() internal virtual pure returns (bool);
}

contract UniversalJitHookZeroPair is Deployers, UniversalJitHookTest {
    function _token0isPairToken() internal override pure returns (bool) {
        return true;
    }

    function setUp() public {
        // Deploys all required artifacts.
        deployArtifacts();
        address flags = address(
            uint160(Hooks.BEFORE_INITIALIZE_FLAG | Hooks.BEFORE_SWAP_FLAG | Hooks.BEFORE_SWAP_RETURNS_DELTA_FLAG | Hooks.BEFORE_ADD_LIQUIDITY_FLAG | Hooks.BEFORE_REMOVE_LIQUIDITY_FLAG | Hooks.BEFORE_DONATE_FLAG) ^ (0x4444 << 144) // Namespace the hook to avoid collisions
        );

        // Deploy the oracle
        deployUniversalOracle(flags);
        deployMerchantController();

        (currencyUsdc, currencyUasset) = deployCurrencyPair();
        usdc = BlacklistWrappedAssetMock(Currency.unwrap(currencyUsdc));
        uasset = BlacklistWrappedAssetMock(Currency.unwrap(currencyUasset));

        vm.label(address(usdc), "Currency0 (USDC)");
        vm.label(address(uasset), "Currency1 (uAsset)");

        usdc.mint(MERCHANT, 55_000 * 1e6);
        usdc.mint(USER, 500_000 * 1e6);
        uasset.mint(USER, 500_000 * 1e18);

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

        unlocker = new Unlocker(poolManager);

        // Deploy the hook to an address with the correct flags
        bytes memory constructorArgs =
            abi.encode(poolManager, _oracleInterface(), merchantController, usdc, msg.sender, MERCHANT); // Add all the necessary constructor arguments from the hook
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
            uAssetLiquidity: 100_000 * 1e6,
            usdcLiquidity: 50_000 * 1e6
        }));
        
        poolManager.initialize(poolKey, Constants.SQRT_PRICE_1_1);
    }
}

contract UniversalJitHookOnePair is Deployers, UniversalJitHookTest {
    function _token0isPairToken() internal override pure returns (bool) {
        return false;
    }

    function setUp() public {
        // Deploys all required artifacts.
        deployArtifacts();
        address flags = address(
            uint160(Hooks.BEFORE_INITIALIZE_FLAG | Hooks.BEFORE_SWAP_FLAG | Hooks.BEFORE_SWAP_RETURNS_DELTA_FLAG | Hooks.BEFORE_ADD_LIQUIDITY_FLAG | Hooks.BEFORE_REMOVE_LIQUIDITY_FLAG | Hooks.BEFORE_DONATE_FLAG) ^ (0x4444 << 144) // Namespace the hook to avoid collisions
        );

        // Deploy the oracle
        deployUniversalOracle(flags);
        deployMerchantController();

        (currencyUasset, currencyUsdc) = deployCurrencyPair();
        uasset = BlacklistWrappedAssetMock(Currency.unwrap(currencyUasset));
        usdc = BlacklistWrappedAssetMock(Currency.unwrap(currencyUsdc));

        vm.label(address(uasset), "Currency0 (uAsset)");
        vm.label(address(usdc), "Currency1 (USDC)");

        usdc.mint(MERCHANT, 55_000 * 1e6);
        usdc.mint(USER, 500_000 * 1e6);
        uasset.mint(USER, 500_000 * 1e18);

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

        unlocker = new Unlocker(poolManager);

        // Deploy the hook to an address with the correct flags
        bytes memory constructorArgs =
            abi.encode(poolManager, _oracleInterface(), merchantController, usdc, msg.sender, MERCHANT); // Add all the necessary constructor arguments from the hook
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
            uAssetLiquidity: 100_000 * 1e6,
            usdcLiquidity: 50_000 * 1e6
        }));
        
        poolManager.initialize(poolKey, Constants.SQRT_PRICE_1_1);
    }
}

contract Unlocker {
    IPoolManager public immutable pm;

    enum Action {
        Modify,
        Donate,
        Swap
    }

    struct Cmd {
        Action action;
        PoolKey key;
        ModifyLiquidityParams params;
        SwapParams swapParams;
        uint256 amount0;
        uint256 amount1;
        bytes hookData;
    }

    constructor(IPoolManager _pm) {
        pm = _pm;
    }

    function unlockModify(PoolKey calldata key, ModifyLiquidityParams calldata params, bytes calldata hookData) external {
        pm.unlock(abi.encode(Cmd({action: Action.Modify, key: key, params: params, swapParams: SwapParams({zeroForOne: false, amountSpecified: 0, sqrtPriceLimitX96: 0}), amount0: 0, amount1: 0, hookData: hookData})));
    }

    function unlockDonate(PoolKey calldata key, uint256 amount0, uint256 amount1, bytes calldata hookData) external {
        ModifyLiquidityParams memory emptyParams =
            ModifyLiquidityParams({tickLower: 0, tickUpper: 0, liquidityDelta: 0, salt: 0});
        pm.unlock(abi.encode(Cmd({action: Action.Donate, key: key, params: emptyParams, swapParams: SwapParams({zeroForOne: false, amountSpecified: 0, sqrtPriceLimitX96: 0}), amount0: amount0, amount1: amount1, hookData: hookData})));
    }

    function unlockSwap(PoolKey calldata key, SwapParams calldata swapParams, bytes calldata hookData) external returns (BalanceDelta) {
        bytes memory data = abi.encode(Cmd({action: Action.Swap, key: key, params: ModifyLiquidityParams({tickLower: 0, tickUpper: 0, liquidityDelta: 0, salt: 0}), swapParams: swapParams, amount0: 0, amount1: 0, hookData: hookData}));
        pm.unlock(data);
        // Note: BalanceDelta is returned via the hook's beforeSwap hook, but we can't easily retrieve it here
        // The caller should check balances or use events if needed
        return BalanceDelta.wrap(0);
    }

    function unlockCallback(bytes calldata data) external returns (bytes memory) {
        require(msg.sender == address(pm), "only poolManager");
        Cmd memory cmd = abi.decode(data, (Cmd));
        if (cmd.action == Action.Modify) {
            pm.modifyLiquidity(cmd.key, cmd.params, cmd.hookData);
        } else if (cmd.action == Action.Donate) {
            pm.donate(cmd.key, cmd.amount0, cmd.amount1, cmd.hookData);
        } else if (cmd.action == Action.Swap) {
            pm.swap(cmd.key, cmd.swapParams, cmd.hookData);
        } else {
            revert("unknown action");
        }
        return "";
    }
}
