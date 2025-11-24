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
            afterSwap: false,
            beforeDonate: false,
            afterDonate: false,
            beforeSwapReturnDelta: true,
            afterSwapReturnDelta: false,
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
            console.log("Virtual price timestamp:", lowerVirtualPrice[poolId].timestamp);
            console.log("Virtual price sqrtPriceX96:",lowerVirtualPrice[poolId].virtualSqrtPriceX96);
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
            return (BaseHook.beforeSwap.selector, _zeroForOneSwap(key, report, swapParams), 0);
        } else {
            return (BaseHook.beforeSwap.selector, _oneForZeroSwap(key, report, swapParams), 0);
        }
    }

    function _zeroForOneSwap(PoolKey calldata key, OracleReport memory report, SwapParams calldata swapParams) internal returns (BeforeSwapDelta delta) {
        (uint160 sqrtPriceLowerX96, uint160 sqrtPriceUpperX96, uint128 liquidity) = _computeReportZeroForOne(key, report);
        if (swapParams.amountSpecified < 0) {
            delta = _exactInputZeroToOne(key, sqrtPriceLowerX96, sqrtPriceUpperX96, liquidity, uint256(-swapParams.amountSpecified));
        } else {
            delta = _exactOutputZeroToOne(key, sqrtPriceLowerX96, sqrtPriceUpperX96, liquidity, uint256(swapParams.amountSpecified));
        }
    }

    function _oneForZeroSwap(PoolKey calldata key, OracleReport memory report, SwapParams calldata swapParams) internal returns (BeforeSwapDelta delta) {
        (uint160 sqrtPriceLowerX96, uint160 sqrtPriceUpperX96, uint128 liquidity) = _computeReportOneForZero(key, report);
        if (swapParams.amountSpecified < 0) {
            delta = _exactInputOneToZero(key, sqrtPriceLowerX96, sqrtPriceUpperX96, liquidity, uint256(-swapParams.amountSpecified));
        } else {
            delta = _exactOutputOneToZero(key, sqrtPriceLowerX96, sqrtPriceUpperX96, liquidity, uint256(swapParams.amountSpecified));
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

        lowerVirtualPrice[key.toId()].updatePrice(sqrtPriceAfter);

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

        lowerVirtualPrice[key.toId()].updatePrice(sqrtPriceAfter);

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

        upperVirtualPrice[key.toId()].updatePrice(sqrtPriceAfter);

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
        upperVirtualPrice[key.toId()].updatePrice(sqrtPriceAfter);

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
