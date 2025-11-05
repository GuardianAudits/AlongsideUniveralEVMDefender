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

import {EasyPosm} from "../utils/libraries/EasyPosm.sol";
import {Deployers} from "../utils/Deployers.sol";

import {UniversalJitHook} from "src/v4-hook/UniversalJitHook.sol";
import {MockERC20} from "solmate/src/test/utils/mocks/MockERC20.sol";
import {IJITOracle} from "src/Oracle/IJITOracle.sol";

contract UniversalJitHookTest is Test, Deployers {
    using EasyPosm for IPositionManager;
    using PoolIdLibrary for PoolKey;
    using CurrencyLibrary for Currency;
    using StateLibrary for IPoolManager;

    Currency currencyUsdc;
    Currency currencyUasset;

    PoolKey poolKey;

    UniversalJitHook hook;
    PoolId poolId;

    uint256 tokenId;
    int24 tickLower;
    int24 tickUpper;
    MockERC20 usdc;
    MockERC20 uasset;

    address merchant;
    address user;

    function setUp() public {
        // Deploys all required artifacts.
        deployArtifacts();

        // Deploy the oracle
        deployUniversalOracle();
        deployMerchantController();

        (currencyUsdc, currencyUasset) = deployCurrencyPair();
        usdc = MockERC20(Currency.unwrap(currencyUsdc));
        uasset = MockERC20(Currency.unwrap(currencyUasset));

        merchant = makeAddr("MERCHANT");
        user = makeAddr("USER");

        usdc.mint(merchant, 10_000_000 ether);
        uasset.mint(merchant, 10_000_000 ether);
        usdc.mint(user, 10_000_000 ether);
        uasset.mint(user, 10_000_000 ether);

        vm.startPrank(merchant);
        usdc.approve(address(poolManager), type(uint256).max);
        uasset.approve(address(poolManager), type(uint256).max);
        vm.stopPrank();

        vm.startPrank(user);
        usdc.approve(address(poolManager), type(uint256).max);
        uasset.approve(address(poolManager), type(uint256).max);
        usdc.approve(address(swapRouter), type(uint256).max);
        uasset.approve(address(swapRouter), type(uint256).max);
        vm.stopPrank();

        // Deploy the hook to an address with the correct flags
        address flags = address(
            uint160(Hooks.BEFORE_SWAP_FLAG | Hooks.AFTER_SWAP_FLAG) ^ (0x4444 << 144) // Namespace the hook to avoid collisions
        );
        bytes memory constructorArgs = abi.encode(poolManager, universalOracle, merchantController, usdc, merchant); // Add all the necessary constructor arguments from the hook
        deployCodeTo("UniversalJitHook.sol:UniversalJitHook", constructorArgs, flags);
        hook = UniversalJitHook(flags);

        vm.startPrank(merchant);
        usdc.approve(address(hook), type(uint256).max);
        uasset.approve(address(hook), type(uint256).max);
        vm.stopPrank();

        // Create the pool
        poolKey = PoolKey(currencyUsdc, currencyUasset, 3000, 60, IHooks(hook));
        poolId = poolKey.toId();
        poolManager.initialize(poolKey, Constants.SQRT_PRICE_1_1);
    }

    function test_ReportAndSwapThroughPool_0_to_1() public {
        // Report a price for the pool
        console.log("Test poolId:", uint256(PoolId.unwrap(poolId)));
        IJITOracle.OracleUpdate memory update = IJITOracle.OracleUpdate({
            poolId: poolId,
            tickPrice: 0,
            spread: 60,
            range: 120,
            liquidity: 1_000_000 // arbitrary small liquidity
        });
        vm.prank(ORACLE_REPORTER_ADDRESS);
        universalOracle.setPrice(update);

        // Sanity: fetch and verify oracle report
        console.log("Test oracle address:", address(universalOracle));
        IJITOracle.OracleReport memory rpt = universalOracle.getPrice(poolId);
        console.log("Oracle report from test - tickPrice:", rpt.tickPrice);
        console.log("Oracle report from test - spread:", rpt.spread);
        console.log("Oracle report from test - range:", rpt.range);
        console.log("Oracle report from test - liquidity:", rpt.liquidity);
        assertEq(rpt.tickPrice, update.tickPrice, "tickPrice mismatch");
        assertEq(rpt.spread, update.spread, "spread mismatch");
        assertEq(rpt.range, update.range, "range mismatch");
        assertEq(rpt.liquidity, uint256(update.liquidity) * 1e12, "liquidity scaled mismatch");

        // Perform a test swap //
        uint256 amountIn = 1e18;
        console.log("User token0 balance: ", usdc.balanceOf(user));
        console.log("User token0 allowance: ", usdc.allowance(user, address(poolManager)));
        console.log("User token1 balance: ", uasset.balanceOf(user));
        console.log("User token1 allowance: ", uasset.allowance(user, address(poolManager)));

        console.log("Currency Balance: ", currencyUsdc.balanceOf(user));
        console.log("Merchant Balance Before Swap (USDC): ", usdc.balanceOf(merchant));
        console.log("Merchant Balance  Before Swap (uAsset): ", uasset.balanceOf(merchant));

        vm.startPrank(user);
        BalanceDelta swapDelta = swapRouter.swapExactTokensForTokens({
            amountIn: amountIn,
            amountOutMin: 0, // Very bad, but we want to allow for unlimited price impact
            zeroForOne: true,
            poolKey: poolKey,
            hookData: Constants.ZERO_BYTES,
            receiver: user,
            deadline: block.timestamp + 1
        });
        vm.stopPrank();

        // Verify the swap completed successfully
        console.log("Swap completed successfully!");
        console.log("Swap delta amount0:", int256(swapDelta.amount0()));
        console.log("Swap delta amount1:", int256(swapDelta.amount1()));

        // Verify user received uAssets
        uint256 userUAssetBalance = uasset.balanceOf(user);
        console.log("User uAsset balance after swap:", userUAssetBalance);
        assertTrue(userUAssetBalance > 0, "User should have received uAssets");

        // Verify user's USDC decreased
        uint256 userUSDCBalance = usdc.balanceOf(user);
        console.log("User USDC balance after swap:", userUSDCBalance);
        assertTrue(userUSDCBalance < 10_000_000 ether, "User's USDC should have decreased");

        console.log("Merchant Balance After Swap (USDC): ", usdc.balanceOf(merchant));
        console.log("Merchant Balance After Swap (uAsset): ", uasset.balanceOf(merchant));
        console.log("uAsset total supply before sweep: ", uasset.totalSupply());

        hook.sweepToMerchant(poolKey);

        console.log("Merchant Balance After Sweep (USDC): ", usdc.balanceOf(merchant));
        console.log("Merchant Balance After Sweep (uAsset): ", uasset.balanceOf(merchant));
        console.log("uAsset total supply after sweep: ", uasset.totalSupply());
    }

    function test_ReportAndSwapThroughPool_1_to_0() public {
        // Report a price for the pool via oracle (same as the 0->1 test)
        IJITOracle.OracleUpdate memory update = IJITOracle.OracleUpdate({
            poolId: poolId,
            tickPrice: 0,
            spread: 60,
            range: 120,
            liquidity: 1_000_000 // arbitrary small liquidity (scaled internally to 1e18)
        });
        vm.prank(ORACLE_REPORTER_ADDRESS);
        universalOracle.setPrice(update);

        // Sanity: fetch and verify oracle report
        IJITOracle.OracleReport memory rpt = universalOracle.getPrice(poolId);
        console.log("Oracle report (1->0) - tickPrice:", rpt.tickPrice);
        console.log("Oracle report (1->0) - spread:", rpt.spread);
        console.log("Oracle report (1->0) - range:", rpt.range);
        console.log("Oracle report (1->0) - liquidity:", rpt.liquidity);
        assertEq(rpt.tickPrice, update.tickPrice, "tickPrice mismatch");
        assertEq(rpt.spread, update.spread, "spread mismatch");
        assertEq(rpt.range, update.range, "range mismatch");
        assertEq(rpt.liquidity, uint256(update.liquidity) * 1e12, "liquidity scaled mismatch");

        // Balances before
        uint256 preUSDC = usdc.balanceOf(user);
        uint256 preUAsset = uasset.balanceOf(user);
        console.log("Pre - user USDC:", preUSDC);
        console.log("Pre - user uAsset:", preUAsset);

        console.log("Merchant Balance Before Swap (USDC): ", usdc.balanceOf(merchant));

        // Perform a 1->0 swap: user sells uAsset for USDC
        uint256 amountIn = 1e18;
        vm.startPrank(user);
        BalanceDelta swapDelta = swapRouter.swapExactTokensForTokens({
            amountIn: amountIn,
            amountOutMin: 0, // allow full price impact in test
            zeroForOne: false, // 1 -> 0 (uAsset to USDC)
            poolKey: poolKey,
            hookData: Constants.ZERO_BYTES,
            receiver: user, // send output to user directly
            deadline: block.timestamp + 1
        });
        vm.stopPrank();

        console.log("Swap (1->0) delta amount0:", int256(swapDelta.amount0())); // USDC
        console.log("Swap (1->0) delta amount1:", int256(swapDelta.amount1())); // uAsset

        // Balances after
        uint256 postUSDC = usdc.balanceOf(user);
        uint256 postUAsset = uasset.balanceOf(user);
        console.log("Post - user USDC:", postUSDC);
        console.log("Post - user uAsset:", postUAsset);

        // Assertions:
        // - User should have more USDC than before
        // - User should have less uAsset than before
        assertTrue(postUSDC > preUSDC, "User should have received USDC");
        assertTrue(postUAsset < preUAsset, "User's uAsset should have decreased");

        console.log("Merchant Balance After Swap (USDC): ", usdc.balanceOf(merchant));
        console.log("Merchant Balance After Swap (uAsset): ", uasset.balanceOf(merchant));
        console.log("uAsset total supply before sweep: ", uasset.totalSupply());

        hook.sweepToMerchant(poolKey);

        console.log("Merchant Balance After Sweep (USDC): ", usdc.balanceOf(merchant));
        console.log("Merchant Balance After Sweep (uAsset): ", uasset.balanceOf(merchant));
        console.log("uAsset total supply after sweep: ", uasset.totalSupply());
    }

    function test_ReportAndSwapThroughPool_1_to_0_SucessiveSwaps() public {
        // Report a price for the pool via oracle (same as the 0->1 test)
        IJITOracle.OracleUpdate memory update = IJITOracle.OracleUpdate({
            poolId: poolId,
            tickPrice: 0,
            spread: 60,
            range: 120,
            liquidity: 1_000_000_000 // arbitrary small liquidity (scaled internally to 1e18)
        });
        vm.prank(ORACLE_REPORTER_ADDRESS);
        universalOracle.setPrice(update);

        // Sanity: fetch and verify oracle report
        IJITOracle.OracleReport memory rpt = universalOracle.getPrice(poolId);
        console.log("Oracle report (1->0) - tickPrice:", rpt.tickPrice);
        console.log("Oracle report (1->0) - spread:", rpt.spread);
        console.log("Oracle report (1->0) - range:", rpt.range);
        console.log("Oracle report (1->0) - liquidity:", rpt.liquidity);
        assertEq(rpt.tickPrice, update.tickPrice, "tickPrice mismatch");
        assertEq(rpt.spread, update.spread, "spread mismatch");
        assertEq(rpt.range, update.range, "range mismatch");
        assertEq(rpt.liquidity, uint256(update.liquidity) * 1e12, "liquidity scaled mismatch");

        // Balances before
        uint256 preUSDC = usdc.balanceOf(user);
        uint256 preUAsset = uasset.balanceOf(user);
        console.log("Pre - user USDC:", preUSDC);
        console.log("Pre - user uAsset:", preUAsset);

        console.log("Merchant Balance Before Swap (USDC): ", usdc.balanceOf(merchant));

        // Perform a 1->0 swap: user sells uAsset for USDC
        uint256 amountIn = 1e18;
        vm.startPrank(user);
        BalanceDelta swapDelta = swapRouter.swapExactTokensForTokens({
            amountIn: amountIn,
            amountOutMin: 0, // allow full price impact in test
            zeroForOne: false, // 1 -> 0 (uAsset to USDC)
            poolKey: poolKey,
            hookData: Constants.ZERO_BYTES,
            receiver: user, // send output to user directly
            deadline: block.timestamp + 1
        });
        vm.stopPrank();

        console.log("Swap (1->0) delta amount0:", int256(swapDelta.amount0())); // USDC
        console.log("Swap (1->0) delta amount1:", int256(swapDelta.amount1())); // uAsset

        // Balances after
        uint256 postUSDC = usdc.balanceOf(user);
        uint256 postUAsset = uasset.balanceOf(user);
        console.log("Post - user USDC:", postUSDC);
        console.log("Post - user uAsset:", postUAsset);

        // Assertions:
        // - User should have more USDC than before
        // - User should have less uAsset than before
        assertTrue(postUSDC > preUSDC, "User should have received USDC");
        assertTrue(postUAsset < preUAsset, "User's uAsset should have decreased");

        console.log("Merchant Balance After Swap (USDC): ", usdc.balanceOf(merchant));
        console.log("Merchant Balance After Swap (uAsset): ", uasset.balanceOf(merchant));
        console.log("uAsset total supply before sweep: ", uasset.totalSupply());

        // Perform a 1->0 swap: user sells uAsset for USDC
        uint256 amountIn2 = 1e18;
        vm.startPrank(user);
        BalanceDelta swapDelta2 = swapRouter.swapExactTokensForTokens({
            amountIn: amountIn2,
            amountOutMin: 0, // allow full price impact in test
            zeroForOne: false, // 1 -> 0 (uAsset to USDC)
            poolKey: poolKey,
            hookData: Constants.ZERO_BYTES,
            receiver: user, // send output to user directly
            deadline: block.timestamp + 1
        });
        vm.stopPrank();

        console.log("Swap (1->0) delta amount0:", int256(swapDelta2.amount0())); // USDC
        console.log("Swap (1->0) delta amount1:", int256(swapDelta2.amount1())); // uAsset
    }

    function test_ReportAndSwapThroughPool_Buy_Sell_SucessiveNoSweep() public {
        // Report a price for the pool via oracle (same as the 0->1 test)
        IJITOracle.OracleUpdate memory update = IJITOracle.OracleUpdate({
            poolId: poolId,
            tickPrice: 0,
            spread: 60,
            range: 120,
            liquidity: 1_000_000_000 // arbitrary small liquidity (scaled internally to 1e18)
        });
        vm.prank(ORACLE_REPORTER_ADDRESS);
        universalOracle.setPrice(update);

        // Sanity: fetch and verify oracle report
        IJITOracle.OracleReport memory rpt = universalOracle.getPrice(poolId);
        console.log("Oracle report (Buy->Sell) - tickPrice:", rpt.tickPrice);
        console.log("Oracle report (Buy->Sell) - spread:", rpt.spread);
        console.log("Oracle report (Buy->Sell) - range:", rpt.range);
        console.log("Oracle report (Buy->Sell) - liquidity:", rpt.liquidity);
        assertEq(rpt.tickPrice, update.tickPrice, "tickPrice mismatch");
        assertEq(rpt.spread, update.spread, "spread mismatch");
        assertEq(rpt.range, update.range, "range mismatch");
        assertEq(rpt.liquidity, uint256(update.liquidity) * 1e12, "liquidity scaled mismatch");

        // Balances before
        uint256 preUSDC = usdc.balanceOf(user);
        uint256 preUAsset = uasset.balanceOf(user);
        console.log("Pre - user USDC:", preUSDC);
        console.log("Pre - user uAsset:", preUAsset);

        console.log("Merchant Balance Before Swap (USDC): ", usdc.balanceOf(merchant));

        // Perform a 1->0 swap: user sells uAsset for USDC
        uint256 amountIn = 1e18;
        vm.startPrank(user);
        BalanceDelta swapDelta = swapRouter.swapExactTokensForTokens({
            amountIn: amountIn,
            amountOutMin: 0, // allow full price impact in test
            zeroForOne: true, // 0 -> 1 (USDC to uAsset)
            poolKey: poolKey,
            hookData: Constants.ZERO_BYTES,
            receiver: user, // send output to user directly
            deadline: block.timestamp + 1
        });
        vm.stopPrank();

        console.log("Swap (Buy->Sell) delta amount0:", int256(swapDelta.amount0())); // USDC
        console.log("Swap (Buy->Sell) delta amount1:", int256(swapDelta.amount1())); // uAsset

        // Balances after
        uint256 postUSDC = usdc.balanceOf(user);
        uint256 postUAsset = uasset.balanceOf(user);
        console.log("Post - user USDC:", postUSDC);
        console.log("Post - user uAsset:", postUAsset);

        // Assertions:
        // - User should have less USDC than before
        // - User should have more uAsset than before
        assertTrue(postUSDC < preUSDC, "User should have received less USDC");
        assertTrue(postUAsset > preUAsset, "User's uAsset should have increased");

        console.log("Merchant Balance After Swap (USDC): ", usdc.balanceOf(merchant));
        console.log("Merchant Balance After Swap (uAsset): ", uasset.balanceOf(merchant));
        console.log("uAsset total supply before sweep: ", uasset.totalSupply());

        // Perform a 1->0 swap: user sells uAsset for USDC
        uint256 amountIn2 = 2e18;
        vm.startPrank(user);
        BalanceDelta swapDelta2 = swapRouter.swapExactTokensForTokens({
            amountIn: amountIn2,
            amountOutMin: 0, // allow full price impact in test
            zeroForOne: false, // 1 -> 0 (uAsset to USDC)
            poolKey: poolKey,
            hookData: Constants.ZERO_BYTES,
            receiver: user, // send output to user directly
            deadline: block.timestamp + 1
        });
        vm.stopPrank();

        console.log("Swap (1->0) delta amount0:", int256(swapDelta2.amount0())); // USDC
        console.log("Swap (1->0) delta amount1:", int256(swapDelta2.amount1())); // uAsset
    }

    function test_ReportAndSwapThroughPool_Sell_Buy_SucessiveSwaps() public {
        // Report a price for the pool via oracle (same as the 0->1 test)
        IJITOracle.OracleUpdate memory update = IJITOracle.OracleUpdate({
            poolId: poolId,
            tickPrice: 0,
            spread: 60,
            range: 120,
            liquidity: 1_000_000_000 // arbitrary small liquidity (scaled internally to 1e18)
        });
        vm.prank(ORACLE_REPORTER_ADDRESS);
        universalOracle.setPrice(update);

        // Sanity: fetch and verify oracle report
        IJITOracle.OracleReport memory rpt = universalOracle.getPrice(poolId);
        console.log("Oracle report (1->0) - tickPrice:", rpt.tickPrice);
        console.log("Oracle report (1->0) - spread:", rpt.spread);
        console.log("Oracle report (1->0) - range:", rpt.range);
        console.log("Oracle report (1->0) - liquidity:", rpt.liquidity);
        assertEq(rpt.tickPrice, update.tickPrice, "tickPrice mismatch");
        assertEq(rpt.spread, update.spread, "spread mismatch");
        assertEq(rpt.range, update.range, "range mismatch");
        assertEq(rpt.liquidity, uint256(update.liquidity) * 1e12, "liquidity scaled mismatch");

        // Balances before
        uint256 preUSDC = usdc.balanceOf(user);
        uint256 preUAsset = uasset.balanceOf(user);
        console.log("Pre - user USDC:", preUSDC);
        console.log("Pre - user uAsset:", preUAsset);

        console.log("Merchant Balance Before Swap (USDC): ", usdc.balanceOf(merchant));

        // Perform a 1->0 swap: user sells uAsset for USDC
        uint256 amountIn = 1e18;
        vm.startPrank(user);
        BalanceDelta swapDelta = swapRouter.swapExactTokensForTokens({
            amountIn: amountIn,
            amountOutMin: 0, // allow full price impact in test
            zeroForOne: false, // 1 -> 0 (uAsset to USDC)
            poolKey: poolKey,
            hookData: Constants.ZERO_BYTES,
            receiver: user, // send output to user directly
            deadline: block.timestamp + 1
        });
        vm.stopPrank();

        console.log("Swap (1->0) delta amount0:", int256(swapDelta.amount0())); // USDC
        console.log("Swap (1->0) delta amount1:", int256(swapDelta.amount1())); // uAsset

        // Balances after
        uint256 postUSDC = usdc.balanceOf(user);
        uint256 postUAsset = uasset.balanceOf(user);
        console.log("Post - user USDC:", postUSDC);
        console.log("Post - user uAsset:", postUAsset);

        // Assertions:
        // - User should have more USDC than before
        // - User should have less uAsset than before
        assertTrue(postUSDC > preUSDC, "User should have received USDC");
        assertTrue(postUAsset < preUAsset, "User's uAsset should have decreased");

        console.log("Merchant Balance After Swap (USDC): ", usdc.balanceOf(merchant));
        console.log("Merchant Balance After Swap (uAsset): ", uasset.balanceOf(merchant));
        console.log("uAsset total supply before sweep: ", uasset.totalSupply());

        // Perform a 1->0 swap: user sells uAsset for USDC
        uint256 amountIn2 = 2e18;
        vm.startPrank(user);
        BalanceDelta swapDelta2 = swapRouter.swapExactTokensForTokens({
            amountIn: amountIn2,
            amountOutMin: 0, // allow full price impact in test
            zeroForOne: true, // 0 -> 1 (USDC to uAsset)
            poolKey: poolKey,
            hookData: Constants.ZERO_BYTES,
            receiver: user, // send output to user directly
            deadline: block.timestamp + 1
        });
        vm.stopPrank();

        console.log("Swap (1->0) delta amount0:", int256(swapDelta2.amount0())); // USDC
        console.log("Swap (1->0) delta amount1:", int256(swapDelta2.amount1())); // uAsset
    }

    // function test_ReportAndSwapThroughPool_1_to_0() public {
    //     // Report a price for the pool
    //     IJITOracle.OracleUpdate memory update = IJITOracle.OracleUpdate({
    //         poolId: poolId,
    //         tickPrice: 0,
    //         spread: 60,
    //         range: 120,
    //         liquidity: 1_000_000 // arbitrary small liquidity
    //     });
    //     vm.prank(ORACLE_REPORTER_ADDRESS);
    //     universalOracle.setPrice(update);

    //     // Sanity: fetch and verify oracle report
    //     IJITOracle.OracleReport memory rpt = universalOracle.getPrice(poolId);
    //     assertEq(rpt.tickPrice, update.tickPrice, "tickPrice mismatch");
    //     assertEq(rpt.spread, update.spread, "spread mismatch");
    //     assertEq(rpt.range, update.range, "range mismatch");
    //     assertEq(rpt.liquidity, uint256(update.liquidity) * 1e12, "liquidity scaled mismatch");

    //     // Perform a test swap //
    //     uint256 amountIn = 1e18;
    //     BalanceDelta swapDelta = swapRouter.swapExactTokensForTokens({
    //         amountIn: amountIn,
    //         amountOutMin: 0, // Very bad, but we want to allow for unlimited price impact
    //         zeroForOne: false,
    //         poolKey: poolKey,
    //         hookData: Constants.ZERO_BYTES,
    //         receiver: address(this),
    //         deadline: block.timestamp + 1
    //     });
    // }

    // function testUniversalJitHookHooks() public {
    //     // positions were created in setup()
    //     assertEq(hook.beforeAddLiquidityCount(poolId), 1);
    //     assertEq(hook.beforeRemoveLiquidityCount(poolId), 0);

    //     assertEq(hook.beforeSwapCount(poolId), 0);
    //     assertEq(hook.afterSwapCount(poolId), 0);

    //     // Perform a test swap //
    //     uint256 amountIn = 1e18;
    //     BalanceDelta swapDelta = swapRouter.swapExactTokensForTokens({
    //         amountIn: amountIn,
    //         amountOutMin: 0, // Very bad, but we want to allow for unlimited price impact
    //         zeroForOne: true,
    //         poolKey: poolKey,
    //         hookData: Constants.ZERO_BYTES,
    //         receiver: address(this),
    //         deadline: block.timestamp + 1
    //     });
    //     // ------------------- //

    //     assertEq(int256(swapDelta.amount0()), -int256(amountIn));

    //     assertEq(hook.beforeSwapCount(poolId), 1);
    //     assertEq(hook.afterSwapCount(poolId), 1);
    // }

    // function testLiquidityHooks() public {
    //     // positions were created in setup()
    //     assertEq(hook.beforeAddLiquidityCount(poolId), 1);
    //     assertEq(hook.beforeRemoveLiquidityCount(poolId), 0);

    //     // remove liquidity
    //     uint256 liquidityToRemove = 1e18;
    //     positionManager.decreaseLiquidity(
    //         tokenId,
    //         liquidityToRemove,
    //         0, // Max slippage, token0
    //         0, // Max slippage, token1
    //         address(this),
    //         block.timestamp,
    //         Constants.ZERO_BYTES
    //     );

    //     assertEq(hook.beforeAddLiquidityCount(poolId), 1);
    //     assertEq(hook.beforeRemoveLiquidityCount(poolId), 1);
    // }
}
