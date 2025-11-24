// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {console2 as console} from "forge-std/console2.sol";

// OpenZeppelin Uniswap Hooks
import {BaseHook} from "@openzeppelin/uniswap-hooks/src/base/BaseHook.sol";
import {CurrencySettler, IERC20} from "@openzeppelin/uniswap-hooks/src/utils/CurrencySettler.sol";

// Uniswap V4 Core Interfaces
import {IPoolManager, SwapParams, ModifyLiquidityParams} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";

// TODO: This is a utils under the test repo, check if there is any other way to do it and if it's accurate
import {LiquidityAmounts} from "@uniswap/v4-core/test/utils/LiquidityAmounts.sol";

// Uniswap V4 Core Types
import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {PoolId, PoolIdLibrary} from "@uniswap/v4-core/src/types/PoolId.sol";
import {Currency, CurrencyLibrary} from "@uniswap/v4-core/src/types/Currency.sol";
import {BalanceDelta, BalanceDeltaLibrary} from "@uniswap/v4-core/src/types/BalanceDelta.sol";
import {BeforeSwapDelta, BeforeSwapDeltaLibrary, toBeforeSwapDelta} from "@uniswap/v4-core/src/types/BeforeSwapDelta.sol";

// Uniswap V4 Core Libraries
import {Hooks} from "@uniswap/v4-core/src/libraries/Hooks.sol";
import {TickMath} from "@uniswap/v4-core/src/libraries/TickMath.sol";
import {StateLibrary} from "@uniswap/v4-core/src/libraries/StateLibrary.sol";
import {SafeCast} from "@uniswap/v4-core/src/libraries/SafeCast.sol";

// Hook Interfaces
import {IMinimalJITOracle, OracleReport} from "./interfaces/IMinimalJITOracle.sol";
import {IMinimalMerchantController} from "./interfaces/IMinimalMerchantController.sol";

// Hook Libraries
import {TransientPosition, TransientPositionLibrary} from "./lib/TransientPosition.sol";
import {TickAlignment} from "./lib/TickAlignment.sol";
import {VirtualPrice, VirtualPriceLibrary} from "./lib/VirtualPrice.sol";

import {Ownable} from "solady/auth/Ownable.sol";

contract UniversalJitHook is BaseHook, Ownable {
    using PoolIdLibrary for PoolKey;
    using CurrencySettler for Currency;
    using CurrencyLibrary for Currency;
    using BalanceDeltaLibrary for BalanceDelta;
    using VirtualPriceLibrary for VirtualPrice;

    Currency public immutable PAIR_TOKEN;
    address public immutable MERCHANT;

    IMinimalJITOracle public oracle;
    IMinimalMerchantController public merchantController;

    mapping(PoolId => VirtualPrice) public upperVirtualPrice;
    mapping(PoolId => VirtualPrice) public lowerVirtualPrice;
    mapping(PoolId => uint128) public liquidityLeft;

    error AssetNotAllowed();
    error PairCurrencyNotAllowed();
    error ZeroAddress();
    error OracleReportNotAvailable();

    constructor(
        IPoolManager _poolManager,
        IMinimalJITOracle _oracle,
        IMinimalMerchantController _merchantController,
        IERC20 _pairToken,
        address _merchant
    ) BaseHook(_poolManager) {
        // Initialize owner
        _initializeOwner(msg.sender);

        // Set the oracle and merchant controller
        _setOracle(_oracle);
        _setMerchantController(_merchantController);

        // Check for zero addresses
        if (address(_poolManager) == address(0)) revert ZeroAddress();
        if (address(_pairToken) == address(0)) revert ZeroAddress();
        if (_merchant == address(0)) revert ZeroAddress();

        // Initialize the immutable variables
        PAIR_TOKEN = Currency.wrap(address(_pairToken));
        MERCHANT = _merchant;
    }

    function setOracle(IMinimalJITOracle _oracle) external onlyOwner {
        _setOracle(_oracle);
    }

    function setMerchantController(IMinimalMerchantController _merchantController) external onlyOwner {
        _setMerchantController(_merchantController);
    }

    function getHookPermissions() public pure override returns (Hooks.Permissions memory) {
        return Hooks.Permissions({
            beforeInitialize: true,
            afterInitialize: false,
            beforeAddLiquidity: false,
            afterAddLiquidity: false,
            beforeRemoveLiquidity: false,
            afterRemoveLiquidity: false,
            beforeSwap: true,
            afterSwap: true,
            beforeDonate: false,
            afterDonate: false,
            beforeSwapReturnDelta: true,
            afterSwapReturnDelta: true,
            afterAddLiquidityReturnDelta: false,
            afterRemoveLiquidityReturnDelta: false
        });
    }

    // ===================================
    // ===== HOOK INTERNAL FUNCTIONS =====
    // ===================================
    function _beforeInitialize(address, PoolKey calldata key, uint160) internal view override onlyPoolManager returns (bytes4) {
        // Check that at least one currency is PairCurrency and that the other is whitelisted as uAsset in MerchantController
        if (_isPairCurrency(key.currency0)) {
            if (!merchantController.isAssetWhitelisted(address(Currency.unwrap(key.currency1)))) revert AssetNotAllowed();
        } else if (_isPairCurrency(key.currency1)) {
            if (!merchantController.isAssetWhitelisted(address(Currency.unwrap(key.currency0)))) revert AssetNotAllowed();
        } else {
            revert PairCurrencyNotAllowed();
        }

        // Check the pool is whitelisted by trying to retrieve a price from the oracle
        try oracle.safeGetPrice(key.toId()) {
            // If the oracle report is available, continue
        } catch {
            // If the oracle report is not available, revert
            revert OracleReportNotAvailable();
        }

        return (BaseHook.beforeInitialize.selector);
    }
    
     function _beforeSwap(address, PoolKey calldata key, SwapParams calldata swapParams, bytes calldata)
        internal
        override
        returns (bytes4, BeforeSwapDelta, uint24)
    {
        console.log("\n\nENTERING BEFORE SWAP HOOK");
        console.log("Swap params:");
        console.log("Zero for one:", swapParams.zeroForOne);
        console.log("Amount specified:", swapParams.amountSpecified);
        console.log("\n");

        PoolId poolId = key.toId();
        
        // Get the oracle report
        OracleReport memory report;
        try oracle.safeGetPrice(poolId) returns (OracleReport memory _report) {
            report = _report;
            console.log("Oracle report:");
            console.log("Oracle report timestamp:", report.timestamp);
            console.log("Oracle report jitUpperTick:", report.jitUpperTick);
            console.log("Oracle report jitLowerTick:", report.jitLowerTick);
            console.log("Oracle report jitUpperRange:", report.jitUpperRange);
            console.log("Oracle report jitLowerRange:", report.jitLowerRange);
            console.log("Oracle report liquidity:", report.liquidity);
        } catch {
            console.log("Oracle report not available");
            // If the oracle report is not available, return a zero delta and skip JIT
            return (BaseHook.beforeSwap.selector, BeforeSwapDeltaLibrary.ZERO_DELTA, 0);
        }

        // TODO: check this, we want to make sure reports in the same block are also updated, however, if we do >= someone can batch swaps in the same block and keep resetting the virtual price
        // TODO:  Optimize by preventing double calculation of the virtual tick, also maybe pass the virtualPrice on memory and save in transient?
        // If the oracle report is newer or happened in the same block as the last update, update the virtual price
        if (swapParams.zeroForOne && report.timestamp > lowerVirtualPrice[poolId].timestamp) {
            console.log("--------------------------------");
            console.log("Updating lower virtual price");
            console.log("Before Update");
            console.log("Virtual price timestamp:", lowerVirtualPrice[poolId].timestamp);
            console.log("Oracle report timestamp:", report.timestamp);
            lowerVirtualPrice[poolId].update(TickMath.getSqrtPriceAtTick(report.jitLowerTick));
            console.log("After Update");
            console.log("Virtual price timestamp:", upperVirtualPrice[poolId].timestamp);
            console.log("Virtual price sqrtPriceX96:",upperVirtualPrice[poolId].virtualSqrtPriceX96);
            console.log("--------------------------------");
        } else if (!swapParams.zeroForOne && report.timestamp > upperVirtualPrice[poolId].timestamp) {
            console.log("--------------------------------");
            console.log("Updating upper virtual price");
            console.log("Before Update");
            console.log("Virtual price timestamp:", upperVirtualPrice[poolId].timestamp);
            console.log("Oracle report timestamp:", report.timestamp);
            upperVirtualPrice[poolId].update(TickMath.getSqrtPriceAtTick(report.jitUpperTick));
            console.log("After Update");
            console.log("Virtual price timestamp:", upperVirtualPrice[poolId].timestamp);
            console.log("Virtual price sqrtPriceX96:",upperVirtualPrice[poolId].virtualSqrtPriceX96);
            console.log("--------------------------------");
        }

        if (swapParams.zeroForOne) {
            (uint160 sqrtPriceLowerX96, uint160 sqrtPriceUpperX96, uint128 liquidity) = _computeReportZeroForOne(key, report);
            if (swapParams.amountSpecified < 0) {
                BeforeSwapDelta delta = _exactInputZeroToOne(key, sqrtPriceLowerX96, sqrtPriceUpperX96, liquidity, uint256(-swapParams.amountSpecified));
                return (BaseHook.beforeSwap.selector, delta, 0);
            } else {
                BeforeSwapDelta delta = _exactOutputZeroToOne(key, sqrtPriceLowerX96, sqrtPriceUpperX96, liquidity, uint256(swapParams.amountSpecified));
                return (BaseHook.beforeSwap.selector, delta, 0);
            }
        } else {
            (uint160 sqrtPriceLowerX96, uint160 sqrtPriceUpperX96, uint128 liquidity) = _computeReportOneForZero(key, report);
            if (swapParams.amountSpecified < 0) {
                BeforeSwapDelta delta = _exactInputOneToZero(key, sqrtPriceLowerX96, sqrtPriceUpperX96, liquidity, uint256(-swapParams.amountSpecified));
                return (BaseHook.beforeSwap.selector, delta, 0);
            } else {
                BeforeSwapDelta delta = _exactOutputOneToZero(key, sqrtPriceLowerX96, sqrtPriceUpperX96, liquidity, uint256(swapParams.amountSpecified));
                return (BaseHook.beforeSwap.selector, delta, 0);
            }
        }
    }

    function _computeReportZeroForOne(PoolKey calldata key, OracleReport memory report) internal view returns (uint160, uint160, uint128) {
        console.log("Computing report zero for one");
        int24 tickLower = report.jitLowerTick - int24(uint24(report.jitLowerRange));
        int24 tickUpper = report.jitLowerTick;

        console.log("Tick lower:", tickLower);
        console.log("Tick upper:", tickUpper);

        uint160 sqrtPriceLowerX96 = TickMath.getSqrtPriceAtTick(tickLower);
        uint160 sqrtPriceUpperX96 = TickMath.getSqrtPriceAtTick(tickUpper);

        if (key.currency0 == PAIR_TOKEN) {
            // If buying uAssets, use the oracle liquidity
            uint128 liquidity = LiquidityAmounts.getLiquidityForAmount1(sqrtPriceLowerX96, sqrtPriceUpperX96, report.liquidity);
            // TODO: maybe optimize by passing the virtual price on memory
            return (sqrtPriceLowerX96, lowerVirtualPrice[key.toId()].virtualSqrtPriceX96, liquidity);
        } else {
            uint256 globalUSDCBalance = _getGlobalBalance(key.currency1, key.currency1.balanceOf(MERCHANT));
            uint128 liquidity = LiquidityAmounts.getLiquidityForAmount1(sqrtPriceLowerX96, sqrtPriceUpperX96, SafeCast.toUint128(globalUSDCBalance));
            return (sqrtPriceLowerX96, lowerVirtualPrice[key.toId()].virtualSqrtPriceX96, liquidity);
        }
    }

    function _computeReportOneForZero(PoolKey calldata key, OracleReport memory report) internal view returns (uint160, uint160, uint128) {
        console.log("--------------------------------");
        console.log("Computing report one for zero");
        int24 tickLower = report.jitUpperTick;
        int24 tickUpper = report.jitUpperTick + int24(uint24(report.jitUpperRange));

        console.log("Tick lower:", tickLower);
        console.log("Tick upper:", tickUpper);
        console.log("--------------------------------");

        uint160 sqrtPriceLowerX96 = TickMath.getSqrtPriceAtTick(tickLower);
        uint160 sqrtPriceUpperX96 = TickMath.getSqrtPriceAtTick(tickUpper);

        if (key.currency1 == PAIR_TOKEN) {
            // If buying uAssets, use the oracle liquidity
            uint128 liquidity = LiquidityAmounts.getLiquidityForAmount0(sqrtPriceLowerX96, sqrtPriceUpperX96, report.liquidity);
            // TODO: maybe optimize by passing the virtual price on memory
            return (upperVirtualPrice[key.toId()].virtualSqrtPriceX96,  sqrtPriceUpperX96, liquidity);
        } else {
            uint256 globalUSDCBalance = _getGlobalBalance(key.currency0, key.currency0.balanceOf(MERCHANT));
            uint128 liquidity = LiquidityAmounts.getLiquidityForAmount0(sqrtPriceLowerX96, sqrtPriceUpperX96, SafeCast.toUint128(globalUSDCBalance));
            return (upperVirtualPrice[key.toId()].virtualSqrtPriceX96,  sqrtPriceUpperX96, liquidity);
        }
    }


    function _exactInputZeroToOne(PoolKey calldata key, uint160 sqrtPriceLowerX96, uint160 sqrtPriceUpperX96, uint128 liquidity, uint256 amountIn) internal returns (BeforeSwapDelta delta) {
        (uint256 amount1Out, uint160 sqrtPriceAfter) = VirtualPriceLibrary.quoteExactInputZeroForOne(
            liquidity,
            sqrtPriceUpperX96,
            sqrtPriceLowerX96,
            amountIn
        );

        lowerVirtualPrice[key.toId()].update(sqrtPriceAfter);

        delta = toBeforeSwapDelta(
            int128(SafeCast.toInt128(amountIn)), // Specified amount (input delta)
            int128(SafeCast.toInt128(-int256(amount1Out))) // Unspecified amount (output delta)
        );
        console.log("Before swap delta:");
        console.log("Specified delta:", BeforeSwapDeltaLibrary.getSpecifiedDelta(delta));
        console.log("Unspecified delta:", BeforeSwapDeltaLibrary.getUnspecifiedDelta(delta));

        if (key.currency0 == PAIR_TOKEN) {
            console.log("--- Buying uAssets ---");
            _takeUSDC(amountIn);
            _settleUAsset(key.currency1, amount1Out);

        } else {
            console.log("--- Selling uAssets ---");
            _takeUAsset(key.currency0, amountIn);
            _settleUSDC(amount1Out);
        }
    }

    function _exactOutputZeroToOne(
        PoolKey calldata key,
        uint160 sqrtPriceLowerX96,
        uint160 sqrtPriceUpperX96,
        uint128 liquidity,
        uint256 amountOut
    ) internal returns (BeforeSwapDelta delta) {
        (uint256 amount0In, uint160 sqrtPriceAfter) = VirtualPriceLibrary.quoteExactOutputZeroForOne(
            liquidity,
            sqrtPriceUpperX96,
            sqrtPriceLowerX96,
            amountOut
        );

        lowerVirtualPrice[key.toId()].update(sqrtPriceAfter);

        delta = toBeforeSwapDelta(
            -int128(SafeCast.toInt128(amountOut)), // Specified amount (output provided by hook)
            int128(SafeCast.toInt128(amount0In)) // Unspecified amount (input owed to hook)
        );
        console.log("Before swap delta:");
        console.log("Specified delta:", BeforeSwapDeltaLibrary.getSpecifiedDelta(delta));
        console.log("Unspecified delta:", BeforeSwapDeltaLibrary.getUnspecifiedDelta(delta));

        if (key.currency0 == PAIR_TOKEN) {
            console.log("--- Buying uAssets ---");
            _takeUSDC(amount0In);
            _settleUAsset(key.currency1, amountOut);

        } else {
            console.log("--- Selling uAssets ---");
            _takeUAsset(key.currency0, amount0In);
            _settleUSDC(amountOut);
        }
    }

    function _exactInputOneToZero(PoolKey calldata key, uint160 sqrtPriceLowerX96, uint160 sqrtPriceUpperX96, uint128 liquidity, uint256 amountIn) internal returns (BeforeSwapDelta delta) {
        console.log("Quote exact input one for zero");
        (uint256 amount0Out, uint160 sqrtPriceAfter) = VirtualPriceLibrary.quoteExactInputOneForZero(
            liquidity,
            sqrtPriceLowerX96,
            sqrtPriceUpperX96,
            amountIn
        );

        upperVirtualPrice[key.toId()].update(sqrtPriceAfter);

        console.log("Sqrt price after:", sqrtPriceAfter);

        delta = toBeforeSwapDelta(
            int128(SafeCast.toInt128(amountIn)), // Specified amount (input delta)
            int128(SafeCast.toInt128(-int256(amount0Out))) // Unspecified amount (output delta)
        );
        console.log("Before swap delta:");
        console.log("Specified delta:", BeforeSwapDeltaLibrary.getSpecifiedDelta(delta));
        console.log("Unspecified delta:", BeforeSwapDeltaLibrary.getUnspecifiedDelta(delta));

        if (key.currency1 == PAIR_TOKEN) {
            console.log("--- Buying uAssets ---");
            _takeUSDC(amountIn);
            _settleUAsset(key.currency0, amount0Out);

        } else {
            console.log("--- Selling uAssets ---");
            _takeUAsset(key.currency1, amountIn);
            _settleUSDC(amount0Out);
        }
    }

    function _exactOutputOneToZero(
        PoolKey calldata key,
        uint160 sqrtPriceLowerX96,
        uint160 sqrtPriceUpperX96,
        uint128 liquidity,
        uint256 amountOut
    ) internal returns (BeforeSwapDelta delta) {
        console.log("Quote exact output one for zero");
        (uint256 amount1In, uint160 sqrtPriceAfter) = VirtualPriceLibrary.quoteExactOutputOneForZero(
            liquidity,
            sqrtPriceLowerX96,
            sqrtPriceUpperX96,
            amountOut
        );
        console.log("Sqrt price after:", sqrtPriceAfter);
        upperVirtualPrice[key.toId()].update(sqrtPriceAfter);

        delta = toBeforeSwapDelta(
            -int128(SafeCast.toInt128(amountOut)), // Specified amount (output provided by hook)
            int128(SafeCast.toInt128(amount1In)) // Unspecified amount (input owed to hook)
        );
        console.log("Before swap delta:");
        console.log("Specified delta:", BeforeSwapDeltaLibrary.getSpecifiedDelta(delta));
        console.log("Unspecified delta:", BeforeSwapDeltaLibrary.getUnspecifiedDelta(delta));

        if (key.currency1 == PAIR_TOKEN) {
            console.log("--- Buying uAssets ---");
            _takeUSDC(amount1In);
            _settleUAsset(key.currency0, amountOut);

        } else {
            console.log("--- Selling uAssets ---");
            _takeUAsset(key.currency1, amount1In);
            _settleUSDC(amountOut);
        }
    }

    function _takeUSDC(uint256 amount) internal {
        PAIR_TOKEN.take(poolManager, address(this), amount, true);
    }

    function _takeUAsset(Currency asset, uint256 amount) internal {
        asset.take(poolManager, address(this), amount, true);
    }

    // Burns PAIR_TOKEN claims and settles the remainder to the merchant
    function _settleUSDC(uint256 amount) internal {
        uint256 settled = _settleWithClaims(PAIR_TOKEN, amount);
        uint256 remain = amount - settled;

        console.log("Settled USDC:", settled);
        console.log("Remaining USDC:", remain);

        if (remain > 0) {
            PAIR_TOKEN.settle(poolManager, MERCHANT, remain, false);
        }
    }

    function _settleUAsset(Currency asset, uint256 amount) internal {
        uint256 settled = _settleWithClaims(asset, amount);
        uint256 remain = amount - settled;

        console.log("Settled uAsset:", settled);
        console.log("Remaining uAsset:", remain);

        if (remain > 0) {
            address assetAddress = Currency.unwrap(asset);
            merchantController.mintFromHook(assetAddress, address(this), remain);
            // TODO: Can we grant infinite approval to the pool manager whe initializing?
            IERC20(assetAddress).approve(address(poolManager), remain);
            asset.settle(poolManager, address(this), remain, false);
        }
    }

    function _settleWithClaims(Currency currency, uint256 amount) internal returns (uint256) {
        if (amount == 0) return 0;

        // Claims from hook for that currency
        uint256 claims = poolManager.balanceOf(address(this), currency.toId());
        if (claims == 0) return 0;

        // Real ERC20 balance in the PoolManager (what can actually be "withdrawn")
        address token = Currency.unwrap(currency);
        uint256 pmBal = IERC20(token).balanceOf(address(poolManager));
        if (pmBal == 0) return 0;

        uint256 useAmt = _min3(amount, claims, pmBal);
        if (useAmt == 0) return 0;

        console.log("Offset with claims + PM inventory:", useAmt);
        currency.settle(poolManager, address(this), useAmt, true);

        return useAmt;
    }

    function _getGlobalBalance(Currency currency, uint256 extBalance) internal view returns (uint256) {
        address token = Currency.unwrap(currency);
        uint256 claims = poolManager.balanceOf(address(this), currency.toId());
        uint256 pmBal = IERC20(token).balanceOf(address(poolManager));
        uint256 usableClaims = claims < pmBal ? claims : pmBal;

        console.log("Global balance:", extBalance + usableClaims);
        console.log("External balance:", extBalance);
        console.log("Usable claims:", usableClaims);
        console.log("Claims:", claims);
        console.log("PM balance:", pmBal);
    
        return extBalance + usableClaims; 
    }

    function _afterSwap(address sender, PoolKey calldata key, SwapParams calldata params, BalanceDelta, bytes calldata)
        internal
        override
        returns (bytes4, int128)
    {
        // console.log("ENTERING AFTER SWAP HOOK");
        // console.log("Sender:", sender);

        // // Debug log the current tick
        // int24 currentTick = _tickFromSqrtPrice(key);
        // console.log("AFTER SWAP - Current tick:", currentTick);

        // // Read the position from transient storage and return if there is no JIT position
        // PoolId poolId = key.toId();
        // TransientPosition memory transientPosition = TransientPositionLibrary.read(poolId);
        // if (transientPosition.liquidityDelta == 0) return (BaseHook.afterSwap.selector, 0);

        // // Setup position and remove JIT
        // ModifyLiquidityParams memory mlParams = ModifyLiquidityParams({
        //     tickLower: transientPosition.tickLower,
        //     tickUpper: transientPosition.tickUpper,
        //     liquidityDelta: - transientPosition.liquidityDelta,
        //     salt: 0
        // });
        // (BalanceDelta exitDelta, BalanceDelta feesAccrued) = poolManager.modifyLiquidity(key, mlParams, bytes(""));

        // // Clear the position from transient storage
        // TransientPositionLibrary.clear(poolId);

        // console.log("JIT remove - exitDelta0:", exitDelta.amount0());
        // console.log("JIT remove - exitDelta1:", exitDelta.amount1());

        // // Calculate the bonus to apply to the user using VirtualPrice functions,
        // // based on whether swap is exactInput or exactOutput

        // uint256 bonus = 0;
        // uint256 simAmount;
        // int128 hookDeltaUnspecified;

        // int128 net0 = transientPosition.balanceDelta.amount0() + exitDelta.amount0();
        // int128 net1 = transientPosition.balanceDelta.amount1() + exitDelta.amount1();
        // console.log("NET delta0:", net0);
        // console.log("NET delta1:", net1);

        // bool outsideRange = currentTick < transientPosition.tickLower || currentTick > transientPosition.tickUpper;

        // if (params.zeroForOne) {
        //     uint160 sqrtPriceAfter;
        //     if (params.amountSpecified > 0) {
        //         console.log("Zero For One, exact out");
        //         // User receives an exact amount of token1, pays token0 (input).
        //         // Compute the virtual amount of token0 required for that output.
        //         (simAmount, sqrtPriceAfter) = lowerVirtualPrice[poolId].quoteExactOutputZeroForOne(
        //             uint128(uint256(transientPosition.liquidityDelta)), // liquidity used in the position
        //             transientPosition.tickLower,
        //             transientPosition.tickUpper,
        //             uint256(params.amountSpecified)  // amount1Out
        //         );

        //         // net0 is the JIT leg net exposure in token0: should be positive (hook receives token0 from the trader)
        //         require(net0 > 0, "JIT: Net0 should be positive");

        //         uint256 actualIn = uint256(uint128(net0));

        //         // If the simulation says the user should receive more token0 than what the JIT leg actually collected,
        //         // refund the user the difference as a bonus.
        //         if (!outsideRange && simAmount > actualIn) {
        //             bonus = simAmount - actualIn;
        //             console.log("Bonus (0->1 exact out):", bonus);

        //             // Apply the bonus so the user effectively receives more token0 than what the JIT leg actually collected:
        //             // - Decrease the JIT leg token0 intake (net0 decreases -> the hook gets less token0 from the trader)
        //             // - Decrease hookDeltaUnspecified so that the extra token0 is refunded to the trader side
        //             net0 -= SafeCast.toInt128(uint128(bonus));
        //             hookDeltaUnspecified -= SafeCast.toInt128(uint128(bonus));
        //         }
        //     } else {
        //         console.log("Zero For One, exact in");
        //         console.log("Balance delta transient amount1:", transientPosition.balanceDelta.amount1());
        //         console.log("Liquidity delta:", transientPosition.liquidityDelta);

        //         console.log("Transient position tick lower:", transientPosition.tickLower);
        //         console.log("Transient position tick upper:", transientPosition.tickUpper);

        //         uint256 inputNetOfFees = uint256(-params.amountSpecified) - uint256(uint128(feesAccrued.amount0()));

        //         // User gets token1 for exact input token0, calculate virtual token1 out
        //         (simAmount, sqrtPriceAfter) = lowerVirtualPrice[poolId].quoteExactInputZeroForOne(
        //             uint128(uint256(transientPosition.liquidityDelta)), // liquidity used in the position
        //             transientPosition.tickLower,
        //             transientPosition.tickUpper,
        //             inputNetOfFees // amount0In
        //         );

        //         console.log("Sim amount:", simAmount);
        //         console.log("Exit delta amount0:", exitDelta.amount0());
        //         console.log("Exit delta amount1:", exitDelta.amount1());

        //         // net1 is the JIT leg net exposure in token1: should be negative (hook paid token1 to the trader)
        //         require(net1 < 0, "JIT: Net1 should be negative");

        //         // Actual amount of token1 that the JIT leg delivered to the trader
        //         uint256 actualOut = uint256(uint128(-net1));

        //         // If the simulation says the user should get more token1 than what the JIT leg actually delivered,
        //         // refund the user the difference as a bonus.
        //         if (!outsideRange && simAmount > actualOut) {
        //             bonus = simAmount - actualOut;
        //             console.log("Bonus (0->1 exact in):", bonus);

        //             // Apply the bonus so the user effectively receives more token1 than what the JIT leg actually delivered:
        //             // - Decrease the JIT leg token1 intake (net1 decreases -> the hook owes more token1 to the trader)
        //             // - Decrease hookDeltaUnspecified so that the extra token1 is refunded to the trader side
        //             net1 -= SafeCast.toInt128(uint128(bonus));
        //             hookDeltaUnspecified -= SafeCast.toInt128(uint128(bonus));
        //         }
        //     }
        //     console.log("Sqrt price after:", sqrtPriceAfter);
        //     sqrtPriceAfter = _max(sqrtPriceAfter, TickMath.getSqrtPriceAtTick(transientPosition.tickLower));
        //     lowerVirtualPrice[poolId].update(sqrtPriceAfter);
        // } else {
        //     uint160 sqrtPriceAfter;
        //     if (params.amountSpecified > 0) {
        //         console.log("One For Zero, exact out");
        //         // User receives an exact amount of token0, pays token1 (input).
        //         // Compute the virtual amount of token1 required for that output.
        //         (simAmount, sqrtPriceAfter) = upperVirtualPrice[poolId].quoteExactOutputOneForZero(
        //             uint128(uint256(transientPosition.liquidityDelta)), // liquidity used in the position
        //             transientPosition.tickLower,
        //             transientPosition.tickUpper,
        //             uint256(params.amountSpecified) // amount0Out
        //         );

        //         // net1 is the JIT leg net exposure in token1: should be positive (hook receives token1 from the trader)
        //         require(net1 > 0, "JIT: Net1 should be positive");

        //         uint256 actualIn = uint256(uint128(net1));

        //         // If the simulation says the user should pay less token1 than what the JIT leg actually delivered,
        //         // refund the user the difference as a bonus.
        //         if (!outsideRange && simAmount > actualIn) {
        //             bonus = simAmount - actualIn;
        //             console.log("Bonus (1->0 exact out):", bonus);

        //             // Apply the bonus so the user effectively pays less token1 than what the JIT leg actually delivered:
        //             // - Decrease the JIT leg token1 intake (net1 decreases -> the hook gets less token1 from the trader)
        //             // - Decrease hookDeltaUnspecified so that the extra token1 is refunded to the trader side
        //             net1 -= SafeCast.toInt128(uint128(bonus));
        //             hookDeltaUnspecified -= SafeCast.toInt128(uint128(bonus));
        //         }
        //     } else {
        //         console.log("One For Zero, exact in");
        //         console.log("Balance delta transient amount0:", transientPosition.balanceDelta.amount0());
        //         console.log("Liquidity delta:", transientPosition.liquidityDelta);

        //         uint256 inputNetOfFees = uint256(-params.amountSpecified) - uint256(uint128(feesAccrued.amount1()));

        //         // User gets token0 for exact input token1, calculate virtual token0 out
        //         (simAmount, sqrtPriceAfter) = upperVirtualPrice[poolId].quoteExactInputOneForZero(
        //             uint128(uint256(transientPosition.liquidityDelta)), // liquidity used in the position
        //             transientPosition.tickLower,
        //             transientPosition.tickUpper,
        //             inputNetOfFees // amount1In
        //         );

        //         console.log("Sim amount:", simAmount);
        //         console.log("Exit delta amount0:", exitDelta.amount0());
        //         console.log("Exit delta amount1:", exitDelta.amount1());
                
        //         // net0 is the JIT leg net exposure in token0: should be negative (hook paid token0 to the trader)
        //         require(net0 < 0, "JIT: Net0 should be negative");

        //         // Actual amount of token0 that the JIT leg delivered to the trader
        //         uint256 actualOut = uint256(uint128(-net0));

        //         // If the simulation says the user should get more token0 than what the JIT leg actually delivered,
        //         // refund the user the difference as a bonus.
        //         if (!outsideRange && simAmount > actualOut) {
        //             bonus = simAmount - actualOut;
        //             console.log("Bonus (1->0 exact in):", bonus);

        //             // Apply the bonus so the user effectively gets more token0 than what the JIT leg actually delivered:
        //             // - Decrease the JIT leg token0 intake (net0 decreases -> the hook owes more token0 to the trader)
        //             // - Decrease hookDeltaUnspecified so that the extra token0 is refunded to the trader side
        //             net0 -= SafeCast.toInt128(uint128(bonus));
        //             hookDeltaUnspecified -= SafeCast.toInt128(uint128(bonus));
        //         }
        //     }
        //     console.log("Sqrt price after:", sqrtPriceAfter);
        //     sqrtPriceAfter = _min(sqrtPriceAfter, TickMath.getSqrtPriceAtTick(transientPosition.tickUpper));


        //     console.log("Current sqrt price:", uint256(TickMath.getSqrtPriceAtTick(_tickFromSqrtPrice(key))));
            
        //     upperVirtualPrice[poolId].update(sqrtPriceAfter);
        //     require(upperVirtualPrice[poolId].virtualSqrtPriceX96 == sqrtPriceAfter, "Virtual price is not equal to sqrt price after");
        // }

        // console.log("Hook delta unspecified:", hookDeltaUnspecified);

        // console.log("Net0:", net0);
        // console.log("Net1:", net1);

        // // Cover deficits prioritizing claims and ERC20 balance of PM (INVENTORY)
        // _settleDeficits(key, net0, net1);

        // // Positive net -> claims (mint claims to hook on behalf of MERCHANT)
        // _takeSurplusToClaims(key, net0, net1);

        // return (BaseHook.afterSwap.selector, hookDeltaUnspecified);

        return (BaseHook.afterSwap.selector, 0);
    }



    // ==============================================
    // ========== Post-swap sweeping (TX 2) =========
    // ==============================================
    function sweepToMerchant(PoolKey calldata key) external {
        poolManager.unlock(abi.encode(key));
    }

    function unlockCallback(bytes calldata data) external onlyPoolManager returns (bytes memory) {
        PoolKey memory key = abi.decode(data, (PoolKey));

        console.log("ENTERING UNLOCK CALLBACK");

        bool pairIs0 = _isPairCurrency(key.currency0);
        Currency pairCurrency = pairIs0 ? key.currency0 : key.currency1; // USDC
        Currency wrappedCurrency = pairIs0 ? key.currency1 : key.currency0; // uAsset

        // Burn wrapped claims (take to hook and burn)
        uint256 wrappedClaims = poolManager.balanceOf(address(this), wrappedCurrency.toId());
        if (wrappedClaims > 0) {
            console.log("Burning wrapped claims:", wrappedClaims);
            poolManager.burn(address(this), wrappedCurrency.toId(), wrappedClaims);
            wrappedCurrency.take(poolManager, address(this), wrappedClaims, false);
            merchantController.burnFromHook(Currency.unwrap(wrappedCurrency), address(this), wrappedClaims);
        }

        // Move USDC claims to MERCHANT
        uint256 pairClaims = poolManager.balanceOf(address(this), pairCurrency.toId());
        if (pairClaims > 0) {
            console.log("Burning USDC claims and transferring to merchant:", pairClaims);
            poolManager.burn(address(this), pairCurrency.toId(), pairClaims);
            pairCurrency.take(poolManager, MERCHANT, pairClaims, false);
        }

        return "";
    }

    // ==============================
    // ====== Private Functions =====
    // ==============================
    function _createJitPosition(PoolKey calldata key, bool zeroForOne, int24 tickLower, int24 tickUpper, uint256 liquidity) private {
        uint128 liquidityDelta = _calculateLiquidityDelta(zeroForOne, tickLower, tickUpper, liquidity);
        console.log("Liquidity delta: %s", liquidityDelta);

        PoolId poolId = key.toId();
        (uint160 sqrtPriceX96,,,) = StateLibrary.getSlot0(poolManager, poolId);

        console.log("Placing liquidity:");
        console.log("Tick lower:", tickLower);
        console.log("Tick upper:", tickUpper);
        console.log("Liquidity:", liquidity);

        ModifyLiquidityParams memory mlParams = ModifyLiquidityParams({
            tickLower: tickLower,
            tickUpper: tickUpper,
            liquidityDelta: int256(uint256(liquidityDelta)),
            salt: 0
        });

        (BalanceDelta addDelta,) = poolManager.modifyLiquidity(key, mlParams, bytes(""));
        console.log("JIT add - callerDelta0:", addDelta.amount0());
        console.log("JIT add - callerDelta1:", addDelta.amount1());

        TransientPosition memory transientPosition = TransientPosition({
            tickLower: tickLower,
            tickUpper: tickUpper,
            initialSqrtPrice: sqrtPriceX96,
            liquidityDelta: mlParams.liquidityDelta,
            balanceDelta: addDelta
        });

        TransientPositionLibrary.save(poolId, transientPosition);
    }
    

    /// @dev Settle deficits prioritizing claims and ERC20 balance of PoolManager
    function _settleDeficits(PoolKey calldata key, int128 net0, int128 net1) private returns (uint256 settledPair, uint256 settledWrapped) {
        bool pairIs0 = _isPairCurrency(key.currency0);
        Currency pairCurrency = pairIs0 ? key.currency0 : key.currency1; // USDC
        Currency wrappedCurrency = pairIs0 ? key.currency1 : key.currency0; // uAsset;

        // Pair (USDC)
        if (pairIs0 ? (net0 < 0) : (net1 < 0)) {
            settledPair = uint256(uint128(-(pairIs0 ? net0 : net1)));
            uint256 used = _offsetWithClaimsAndInventory(pairCurrency, settledPair);
            uint256 remain = settledPair - used;
            console.log("(USDC) Pair deficit:", settledPair);
            console.log("(USDC) Offset-used:", used);
            console.log("(USDC) Remain:", remain);
            if (remain > 0) {
                pairCurrency.settle(poolManager, MERCHANT, remain, false);
            }
        }

        // Wrapped (uAsset)
        if (pairIs0 ? (net1 < 0) : (net0 < 0)) {
            settledWrapped = uint256(uint128(-(pairIs0 ? net1 : net0)));
            uint256 used = _offsetWithClaimsAndInventory(wrappedCurrency, settledWrapped);
            uint256 remain = settledWrapped - used;
            console.log("(uAsset) Wrapped deficit:", settledWrapped);
            console.log("(uAsset) Offset-used:", used);
            console.log("(uAsset) Remain:", remain);
            if (remain > 0) {
                console.log("Mint + settle wrapped remain:", remain);
                address w = Currency.unwrap(wrappedCurrency);
                merchantController.mintFromHook(w, address(this), remain);
                IERC20(w).approve(address(poolManager), remain);
                wrappedCurrency.settle(poolManager, address(this), remain, false);
            }
        }
    }

    /// @dev Take surplus to claims
    function _takeSurplusToClaims(PoolKey calldata key, int128 net0, int128 net1) private returns (uint256 takenPair, uint256 takenWrapped) {
        if (net0 > 0) {
            takenPair = uint256(uint128(net0));
            console.log("Take claims c0 on net:", takenPair);
            key.currency0.take(poolManager, address(this), takenPair, true);
        }

        if (net1 > 0) {
            takenWrapped = uint256(uint128(net1));
            console.log("Take claims c1 on net:", takenWrapped);
            key.currency1.take(poolManager, address(this), takenWrapped, true);
        }
    }

    /// @dev Offset with claims and ERC20 balance of PoolManager
    function _offsetWithClaimsAndInventory(Currency currency, uint256 needed) private returns (uint256 used) {
        if (needed == 0) return 0;

        // Claims from hook for that currency
        uint256 claims = poolManager.balanceOf(address(this), currency.toId());
        if (claims == 0) return 0;

        // Real ERC20 balance in the PoolManager (what can actually be "withdrawn")
        address token = Currency.unwrap(currency);
        uint256 pmBal = IERC20(token).balanceOf(address(poolManager)); // TODO: Check if this is necessary as claims should be 1:1 with the token
        if (pmBal == 0) return 0;

        uint256 useAmt = _min3(needed, claims, pmBal);
        if (useAmt == 0) return 0;

        console.log("Offset with claims + PM inventory:", useAmt);
        poolManager.burn(address(this), currency.toId(), useAmt);

        return useAmt;
    }

    /*
    Scenarios: 
    - If zero to one (tickUpper: jitUpperTick, tickLower: jitUpperTick - jitUpperRange):
        1. If the current tick is between the range [tickLower, tickUpper], we provide liquidity clamping the tickUpper
        1   to the nearest higher usable tick, maintaining the tickLower
        2. If the current tick is above tickUpper, we provide liquidity clamping the tickUpper to the nearest higher usable tick, however,
            we compute the delta to offset between the clamped and non-clamped tick
        3. If the current tick is below tickLower, to the reported tickLower == tickUpper, we skip liquidity
    - If one to zero (tickLower: jitLowerTick, tickUpper: jitLowerTick + jitLowerRange):
        1. If the current tick is between the range [tickLower, tickUpper], we provide liquidity clamping the tickLower
            to the nearest lower usable tick, maintaining the tickUpper
        2. If the current tick is below tickLower, we provide liquidity clamping the tickLower to the nearest lower usable tick,
            however, we compute the delta to offset between the clamped and non-clamped tick
        3. If the current tick is below tickLower, to the reported tickLower == tickUpper, we skip liquidity
    


    NOTE: On the oracle udpater, after every swap:
    - For zero to one, we update jitUpperTick to the current tick after the swap and reduce the range by the amount of ticks used,
    if current tick < lower tick, we udpate it to lower tick and reduce the range to 0

    - INVARIANT: after every oracle update due to a swap happening, the new range must be equal to the amount of ticks between
    the new reported tick and the original lower/upper bound. This also means that the jitLowerTick and the range must move by the same amount. 
    - INVARIANT: tickUpper can never be smaller than tickLower
    - INVARIANT: When updating the oracle, the lower/higher bounds computed by jitLowerTick/jitUpperTick +- jitLowerRange/jitUpperRange % tickSpacing == 0


    EXAMPLE:
    Original report: jitLowerTick: 20, jitLowerRange: 50 (tickLower: 20, tickUpper: 70)

    - A swap occurs and moves the pool tick to 35, 15 ticks have been consumed.
    - The range has to always be the delta between the original tickUpper and the currentTick when the price was updated.
    - In this case, because the swap moved the pool 15 ticks, we deduct 15 from the range 50-15 = 35. Delta between original tickUpper and new jitLowerTick = 70-35 = 35.
    */

    function _computeReport(PoolKey calldata key, OracleReport memory report, bool zeroForOne) internal view returns (int24, int24, uint256) {    
        int24 currentTick = _tickFromSqrtPrice(key);
        console.log("Current tick:", currentTick);
        
        if (zeroForOne) {
            // If the user is buying uAssets use the oracle liquidity, if selling use the balance of the pair token
            uint256 liquidity = key.currency1 == PAIR_TOKEN ? key.currency1.balanceOf(MERCHANT) : report.liquidity;

            console.log("Liquidity:", liquidity);
            
            // Calculate the range according to the oracle report
            int24 tickLower = report.jitLowerTick - int24(uint24(report.jitLowerRange));
            int24 tickUpper = report.jitLowerTick;

            console.log("Tick lower:", tickLower);
            console.log("Tick upper:", tickUpper);

            uint160 sqrtPriceLower = TickMath.getSqrtPriceAtTick(tickLower);
            uint160 sqrtPriceUpper = TickMath.getSqrtPriceAtTick(tickUpper);

            VirtualPrice memory virtualPrice = lowerVirtualPrice[key.toId()];
            VirtualPrice memory virtualPrice2 = upperVirtualPrice[key.toId()];

            console.log("Virtual price lower:", virtualPrice.virtualSqrtPriceX96);
            console.log("Virtual price upper:", virtualPrice2.virtualSqrtPriceX96);

            console.log("Virtual price:", virtualPrice.virtualSqrtPriceX96);
            console.log("Sqrt price lower:", sqrtPriceLower);
            console.log("Sqrt price upper:", sqrtPriceUpper);

            // TODO: this shoud never happen, remove after testing
            require(virtualPrice.virtualSqrtPriceX96 >= sqrtPriceLower && virtualPrice.virtualSqrtPriceX96 <= sqrtPriceUpper, "Virtual price is out of bounds");

            if (virtualPrice.virtualSqrtPriceX96 > sqrtPriceLower) {
                // Compute the tick based on the virtual price
                int24 virtualTick = TickMath.getTickAtSqrtPrice(virtualPrice.virtualSqrtPriceX96);
                // TODO: this should never happen, remove after testing
                require(virtualTick <= tickUpper, "Virtual tick is above upper tick");

                console.log("\nVirtual tick:", virtualTick);
                console.log("Tick upper:", tickUpper);

                if (virtualTick != tickUpper) {
                    // Unless the virtual price happens to be exactly the upper bound, update the lower tick to the nearest lower usable tick
                    tickUpper = TickAlignment.nearestUsableTickLower(virtualTick, key.tickSpacing);

                    console.log("\nRounded tick upper:", tickUpper);

                    // If buying uAsset clamp liquidity based on the oracle report
                    if (key.currency0 == PAIR_TOKEN) {
                        // Calculate the liquidity clamped to the virtual price
                        // TODO: optimize by passing the sqrtPrices vs ticks
                        liquidity = VirtualPriceLibrary.clampLiquidity1(virtualPrice, liquidity, report.jitLowerTick - int24(uint24(report.jitLowerRange)), report.jitLowerTick);
                    }
                    console.log("Liquidity:", liquidity);
                    console.log("Tick lower:", tickLower);
                    console.log("Tick upper:", tickUpper);

                    return(tickLower, tickUpper, liquidity);
                } else {
                    // Otherwise, if the virtual price is exactly the lower bound, return the reported range as is
                    return(report.jitLowerTick - int24(uint24(report.jitLowerRange)), report.jitLowerTick, liquidity);
                }
            } else {
                revert("Virtual price is below lower bound");
                // If virtual price already reached the upper bound, skip liquidity
                return(0,0,0);
            }
        } else {
            // If the user is buying uAssets use the oracle liquidity, if selling use the balance of the pair token
            uint256 liquidity = key.currency0 == PAIR_TOKEN ? key.currency0.balanceOf(MERCHANT) : report.liquidity;

            console.log("Liquidity:", liquidity);

            // Calculate the range according to the oracle report
            int24 tickLower = report.jitUpperTick;
            int24 tickUpper = report.jitUpperTick + int24(uint24(report.jitUpperRange));

            uint160 sqrtPriceLower = TickMath.getSqrtPriceAtTick(tickLower);
            uint160 sqrtPriceUpper = TickMath.getSqrtPriceAtTick(tickUpper);

            VirtualPrice memory virtualPrice = upperVirtualPrice[key.toId()];
            VirtualPrice memory virtualPrice2 = lowerVirtualPrice[key.toId()];

            console.log("Virtual price lower:", virtualPrice2.virtualSqrtPriceX96);
            console.log("Virtual price upper:", virtualPrice.virtualSqrtPriceX96);

            console.log("Virtual price:", virtualPrice.virtualSqrtPriceX96);
            console.log("Sqrt price lower:", sqrtPriceLower);
            console.log("Sqrt price upper:", sqrtPriceUpper);

            // TODO: this shoud never happen, remove after testing
            require(virtualPrice.virtualSqrtPriceX96 >= sqrtPriceLower && virtualPrice.virtualSqrtPriceX96 <= sqrtPriceUpper, "Virtual price is out of bounds");

            if (virtualPrice.virtualSqrtPriceX96 < sqrtPriceUpper) {
                // Compute the tick based on the virtual price
                int24 virtualTick = TickMath.getTickAtSqrtPrice(virtualPrice.virtualSqrtPriceX96);
                // TODO: this should never happen, remove after testing
                require(virtualTick >= tickLower, "Virtual tick is below lower tick");

                
                console.log("\nVirtual tick:", virtualTick);
                console.log("Tick lower:", tickLower);

                if (virtualTick != tickLower) {
                    // Unless the virtual price happens to be exactly the lower bound, update the lower tick to the nearest higher usable tick
                    tickLower = TickAlignment.nearestUsableTickUpper(virtualTick, key.tickSpacing);
                    console.log("\nRounded tick lower:", tickLower);

                    // Calculate the liquidity clamped to the virtual price
                    if (key.currency1 == PAIR_TOKEN) {
                        // TODO: optimize by passing the sqrtPrices vs ticks
                        // TODO: maybe we should skip clamping liquidity as it will also decrease as it's being used?
                        liquidity = VirtualPriceLibrary.clampLiquidity0(virtualPrice, liquidity, tickLower, tickUpper);
                    }

                    return (tickLower, tickUpper, liquidity);
                } else {
                    // Otherwise, if the virtual price is exactly the lower bound, return the reported range as is
                    return(tickLower, tickUpper, liquidity);
                }
            } else {
                revert("Virtual price is above upper bound");
                // If virtual price already reached the upper bound, skip liquidity
                return(0,0,0);
            }
        }
    }

    function _setOracle(IMinimalJITOracle _oracle) private {
        if (address(_oracle) == address(0)) revert ZeroAddress();
        oracle = _oracle;
    }

    function _setMerchantController(IMinimalMerchantController _merchantController) private {
        if (address(_merchantController) == address(0)) revert ZeroAddress();
        merchantController = _merchantController;
    }

    function _isPairCurrency(Currency currency) private view returns (bool) {
        return Currency.unwrap(currency) == Currency.unwrap(PAIR_TOKEN);
    }

    function _tickFromSqrtPrice(PoolKey calldata key) internal view returns (int24 tick) {
        (uint160 sqrtPriceX96,,,) = StateLibrary.getSlot0(poolManager, key.toId());
        // Compute the current active tick from the sqrt price
        tick = TickMath.getTickAtSqrtPrice(sqrtPriceX96);
    }

    function _calculateLiquidityDelta(bool zeroForOne, int24 tickLower, int24 tickUpper, uint256 liquidity)
        private
        pure
        returns (uint128)
    {
        uint160 sqrtPriceLowerX96 = TickMath.getSqrtPriceAtTick(tickLower);
        uint160 sqrtPriceUpperX96 = TickMath.getSqrtPriceAtTick(tickUpper);

        console.log("Calculating liquidity delta:");
        console.log("Sqrt price lower X96: %s", sqrtPriceLowerX96);
        console.log("Sqrt price upper X96: %s", sqrtPriceUpperX96);

        return zeroForOne ? LiquidityAmounts.getLiquidityForAmount1(sqrtPriceLowerX96, sqrtPriceUpperX96, liquidity) : LiquidityAmounts.getLiquidityForAmount0(sqrtPriceLowerX96, sqrtPriceUpperX96, liquidity);
    }

    function _clampLiquidity(uint256 liquidity, uint24 originalRange, uint24 newRange) internal pure returns (uint256) {
        return (liquidity * newRange) / originalRange;
    }

    function _min3(uint256 a, uint256 b, uint256 c) private pure returns (uint256) {
        uint256 m = a < b ? a : b;
        return m < c ? m : c;
    }

    function _min(uint160 a, uint160 b) internal pure returns (uint160) {
        return a < b ? a : b;
    }

    function _max(uint160 a, uint160 b) internal pure returns (uint160) {
        return a > b ? a : b;
    }

}
