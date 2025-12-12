// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

// OpenZeppelin Uniswap Hooks
import {BaseHook} from "@openzeppelin/uniswap-hooks/src/base/BaseHook.sol";
import {CurrencySettler, IERC20} from "@openzeppelin/uniswap-hooks/src/utils/CurrencySettler.sol";

// Uniswap V4 Core Interfaces
import {IPoolManager, SwapParams, ModifyLiquidityParams} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";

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
import {SafeCast} from "@uniswap/v4-core/src/libraries/SafeCast.sol";

// Hook Interfaces
import {IMinimalJITOracle, OracleReport} from "./interfaces/IMinimalJITOracle.sol";
import {IMinimalMerchantController} from "./interfaces/IMinimalMerchantController.sol";
import {IMinimalWrappedAssetV2} from "./interfaces/IMinimalWrappedAssetV2.sol";

// Hook Libraries
import {VirtualPrice, VirtualPriceLibrary} from "./lib/VirtualPrice.sol";

import {Ownable} from "solady/auth/Ownable.sol";

contract UniversalJITHook is BaseHook, Ownable {
    using PoolIdLibrary for PoolKey;
    using CurrencySettler for Currency;
    using CurrencyLibrary for Currency;
    using BalanceDeltaLibrary for BalanceDelta;
    using VirtualPriceLibrary for VirtualPrice;

    Currency public immutable PAIR_TOKEN;

    IMinimalJITOracle public oracle;
    IMinimalMerchantController public merchantController;
    address public merchant;

    mapping(PoolId => VirtualPrice) public upperVirtualPrice;
    mapping(PoolId => VirtualPrice) public lowerVirtualPrice;

    error AssetNotAllowed();
    error PairCurrencyNotAllowed();
    error NonWhitelistedAsset();
    error ZeroAddress();
    error OracleReportNotAvailable();
    error NotEnoughLiquidityUSDC();
    error UnsupportedOperation();
    error BlacklistedUser();
    error InvalidHook();

    /// @notice Emitted when a JIT swap is executed.
    /// @param poolId The pool ID.
    /// @param zeroForOne Whether the swap is zero for one.
    /// @param virtualSqrtPriceAfter The virtual sqrt price after the swap.
    /// @param amountIn The amount in.
    /// @param amountOut The amount out.
    event JITSwapResult(PoolId poolId, bool zeroForOne, uint160 virtualSqrtPriceAfter, uint256 amountIn, uint256 amountOut);

    constructor(
        IPoolManager _poolManager,
        IMinimalJITOracle _oracle,
        IMinimalMerchantController _merchantController,
        IERC20 _pairToken,
        address _owner,
        address _merchant
    ) BaseHook(_poolManager) {
        // Initialize owner
        _initializeOwner(_owner);

        // Set the oracle and merchant controller
        _setOracle(_oracle);
        _setMerchantController(_merchantController);
        _setMerchant(_merchant);

        // Check for zero addresses
        if (address(_poolManager) == address(0)) revert ZeroAddress();
        if (address(_pairToken) == address(0)) revert ZeroAddress();

        // Initialize the immutable variables
        PAIR_TOKEN = Currency.wrap(address(_pairToken));
    }

    function setOracle(IMinimalJITOracle _oracle) external onlyOwner {
        _setOracle(_oracle);
    }

    function setMerchantController(IMinimalMerchantController _merchantController) external onlyOwner {
        _setMerchantController(_merchantController);
    }

    function setMerchant(address _merchant) external onlyOwner {
        _setMerchant(_merchant);
    }

    function getHookPermissions() public pure override returns (Hooks.Permissions memory) {
        return Hooks.Permissions({
            beforeInitialize: true,
            afterInitialize: false,
            beforeAddLiquidity: true,
            afterAddLiquidity: false,
            beforeRemoveLiquidity: true,
            afterRemoveLiquidity: false,
            beforeSwap: true,
            afterSwap: false,
            beforeDonate: true,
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
    function _beforeInitialize(address, PoolKey calldata key, uint160) internal view override returns (bytes4) {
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
        // Check if the currency is whitelisted and the caller is not blacklisted
        if (!merchantController.isAssetWhitelisted(Currency.unwrap(key.currency0 == PAIR_TOKEN ? key.currency1 : key.currency0))) revert NonWhitelistedAsset();
        if (_isCallerBlacklisted(key.currency0 == PAIR_TOKEN ? key.currency1 : key.currency0)) revert BlacklistedUser();
        
        PoolId poolId = key.toId();
        
        // Get the oracle report
        OracleReport memory report = oracle.safeGetPrice(poolId);

        // If the oracle report is newer or happened in the same block as the last update, update the virtual price
        if (swapParams.zeroForOne && report.timestamp > lowerVirtualPrice[poolId].timestamp) {
            lowerVirtualPrice[poolId].update(TickMath.getSqrtPriceAtTick(report.jitLowerTick), report.timestamp);
        } else if (!swapParams.zeroForOne && report.timestamp > upperVirtualPrice[poolId].timestamp) {
            upperVirtualPrice[poolId].update(TickMath.getSqrtPriceAtTick(report.jitUpperTick), report.timestamp);
        }

        if (swapParams.zeroForOne) {
            return (BaseHook.beforeSwap.selector, _zeroForOneSwap(key, report, swapParams), 0);
        } else {
            return (BaseHook.beforeSwap.selector, _oneForZeroSwap(key, report, swapParams), 0);
        }
    }

    function _beforeAddLiquidity(address, PoolKey calldata, ModifyLiquidityParams calldata, bytes calldata)
        internal
        override
        returns (bytes4)
    {
        revert UnsupportedOperation();
    }

    function _beforeRemoveLiquidity(address, PoolKey calldata, ModifyLiquidityParams calldata, bytes calldata)
        internal
        override
        returns (bytes4)
    {
        revert UnsupportedOperation();
    }
    
    function _beforeDonate(address, PoolKey calldata, uint256, uint256, bytes calldata) internal override returns (bytes4) {
        revert UnsupportedOperation();
    }

    function _zeroForOneSwap(PoolKey calldata key, OracleReport memory report, SwapParams calldata swapParams) internal returns (BeforeSwapDelta delta) {
        (uint160 sqrtPriceLowerX96, uint160 sqrtPriceUpperX96, uint128 liquidity) = _computeReportZeroForOne(key, report);
        if (swapParams.amountSpecified < 0) {
            delta = _exactInputZeroToOne(key, sqrtPriceLowerX96, sqrtPriceUpperX96, swapParams.sqrtPriceLimitX96, liquidity, uint256(-swapParams.amountSpecified));
        } else {
            delta = _exactOutputZeroToOne(key, sqrtPriceLowerX96, sqrtPriceUpperX96, swapParams.sqrtPriceLimitX96, liquidity, uint256(swapParams.amountSpecified));
        }
    }

    function _oneForZeroSwap(PoolKey calldata key, OracleReport memory report, SwapParams calldata swapParams) internal returns (BeforeSwapDelta delta) {
        (uint160 sqrtPriceLowerX96, uint160 sqrtPriceUpperX96, uint128 liquidity) = _computeReportOneForZero(key, report);
        if (swapParams.amountSpecified < 0) {
            delta = _exactInputOneToZero(key, sqrtPriceLowerX96, sqrtPriceUpperX96, swapParams.sqrtPriceLimitX96, liquidity, uint256(-swapParams.amountSpecified));
        } else {
            delta = _exactOutputOneToZero(key, sqrtPriceLowerX96, sqrtPriceUpperX96, swapParams.sqrtPriceLimitX96, liquidity, uint256(swapParams.amountSpecified));
        }
    }

    function _computeReportZeroForOne(PoolKey calldata key, OracleReport memory report) internal view returns (uint160, uint160, uint128) {
        // Compute the tick range based on the oracle report
        int24 tickLower = report.jitLowerTick - int24(report.jitLowerRange);
        int24 tickUpper = report.jitLowerTick;

        uint160 sqrtPriceLowerX96 = TickMath.getSqrtPriceAtTick(tickLower);
        uint160 sqrtPriceUpperX96 = TickMath.getSqrtPriceAtTick(tickUpper);

        if (key.currency0 == PAIR_TOKEN) {
            // If buying uAssets, use the oracle liquidity
            uint128 liquidity = LiquidityAmounts.getLiquidityForAmount1(sqrtPriceLowerX96, sqrtPriceUpperX96, report.uAssetLiquidity);
            return (sqrtPriceLowerX96, lowerVirtualPrice[key.toId()].virtualSqrtPriceX96, liquidity);
        } else {
            uint128 liquidity = LiquidityAmounts.getLiquidityForAmount1(sqrtPriceLowerX96, sqrtPriceUpperX96, report.usdcLiquidity);
            return (sqrtPriceLowerX96, lowerVirtualPrice[key.toId()].virtualSqrtPriceX96, liquidity);
        }
    }

    function _computeReportOneForZero(PoolKey calldata key, OracleReport memory report) internal view returns (uint160, uint160, uint128) {
        // Compute the tick range based on the oracle report
        int24 tickLower = report.jitUpperTick;
        int24 tickUpper = report.jitUpperTick + int24(report.jitUpperRange);

        uint160 sqrtPriceLowerX96 = TickMath.getSqrtPriceAtTick(tickLower);
        uint160 sqrtPriceUpperX96 = TickMath.getSqrtPriceAtTick(tickUpper);

        if (key.currency1 == PAIR_TOKEN) {
            // If buying uAssets, use the oracle liquidity
            uint128 liquidity = LiquidityAmounts.getLiquidityForAmount0(sqrtPriceLowerX96, sqrtPriceUpperX96, report.uAssetLiquidity);
            return (upperVirtualPrice[key.toId()].virtualSqrtPriceX96,  sqrtPriceUpperX96, liquidity);
        } else {
            uint128 liquidity = LiquidityAmounts.getLiquidityForAmount0(sqrtPriceLowerX96, sqrtPriceUpperX96, report.usdcLiquidity);
            return (upperVirtualPrice[key.toId()].virtualSqrtPriceX96,  sqrtPriceUpperX96, liquidity);
        }
    }


    function _exactInputZeroToOne(PoolKey calldata key, uint160 sqrtPriceLowerX96, uint160 sqrtPriceUpperX96, uint160 sqrtPriceLimitX96, uint128 liquidity, uint256 amountIn) internal returns (BeforeSwapDelta delta) {
        (uint256 amount1Out, uint256 amount0InAfter, uint160 sqrtPriceAfter) = VirtualPriceLibrary.quoteExactInputZeroForOneWithLimit(
            liquidity,
            sqrtPriceUpperX96,
            sqrtPriceLowerX96,
            sqrtPriceLimitX96,
            amountIn
        );

        PoolId poolId = key.toId();

        lowerVirtualPrice[poolId].updatePrice(sqrtPriceAfter);

        delta = toBeforeSwapDelta(
            int128(SafeCast.toInt128(amount0InAfter)), // Specified amount (input delta)
            int128(SafeCast.toInt128(-int256(amount1Out))) // Unspecified amount (output delta)
        );

        if (key.currency0 == PAIR_TOKEN) {
            _takeUSDC(amount0InAfter);
            _settleUAsset(key.currency1, amount1Out);

        } else {
            _takeUAsset(key.currency0, amount0InAfter);
            _settleUSDC(amount1Out);
        }

        emit JITSwapResult(poolId, true, sqrtPriceAfter, amount0InAfter, amount1Out);
    }

    function _exactOutputZeroToOne(
        PoolKey calldata key,
        uint160 sqrtPriceLowerX96,
        uint160 sqrtPriceUpperX96,
        uint160 sqrtPriceLimitX96,
        uint128 liquidity,
        uint256 amountOut
    ) internal returns (BeforeSwapDelta delta) {
        (uint256 amount0In, uint256 amount1OutAfter, uint160 sqrtPriceAfter) = VirtualPriceLibrary.quoteExactOutputZeroForOneWithLimit(
            liquidity,
            sqrtPriceUpperX96,
            sqrtPriceLowerX96,
            sqrtPriceLimitX96,
            amountOut
        );

        PoolId poolId = key.toId();

        lowerVirtualPrice[poolId].updatePrice(sqrtPriceAfter);

        delta = toBeforeSwapDelta(
            -int128(SafeCast.toInt128(amount1OutAfter)), // Specified amount (output provided by hook)
            int128(SafeCast.toInt128(amount0In)) // Unspecified amount (input owed to hook)
        );

        if (key.currency0 == PAIR_TOKEN) {
            _takeUSDC(amount0In);
            _settleUAsset(key.currency1, amount1OutAfter);

        } else {
            _takeUAsset(key.currency0, amount0In);
            _settleUSDC(amount1OutAfter);
        }

        emit JITSwapResult(poolId, true, sqrtPriceAfter, amount0In, amount1OutAfter);
    }

    function _exactInputOneToZero(PoolKey calldata key, uint160 sqrtPriceLowerX96, uint160 sqrtPriceUpperX96, uint160 sqrtPriceLimitX96, uint128 liquidity, uint256 amountIn) internal returns (BeforeSwapDelta delta) {
        (uint256 amount0Out, uint256 amount1InAfter, uint160 sqrtPriceAfter) = VirtualPriceLibrary.quoteExactInputOneForZeroWithLimit(
            liquidity,
            sqrtPriceLowerX96,
            sqrtPriceUpperX96,
            sqrtPriceLimitX96,
            amountIn
        );

        PoolId poolId = key.toId();

        upperVirtualPrice[poolId].updatePrice(sqrtPriceAfter);

        delta = toBeforeSwapDelta(
            int128(SafeCast.toInt128(amount1InAfter)), // Specified amount (input delta)
            int128(SafeCast.toInt128(-int256(amount0Out))) // Unspecified amount (output delta)
        );

        if (key.currency1 == PAIR_TOKEN) {
            _takeUSDC(amount1InAfter);
            _settleUAsset(key.currency0, amount0Out);

        } else {
            _takeUAsset(key.currency1, amount1InAfter);
            _settleUSDC(amount0Out);
        }

        emit JITSwapResult(poolId, false, sqrtPriceAfter, amount1InAfter, amount0Out);
    }

    function _exactOutputOneToZero(
        PoolKey calldata key,
        uint160 sqrtPriceLowerX96,
        uint160 sqrtPriceUpperX96,
        uint160 sqrtPriceLimitX96,
        uint128 liquidity,
        uint256 amountOut
    ) internal returns (BeforeSwapDelta delta) {
        (uint256 amount1In, uint256 amount0OutAfter, uint160 sqrtPriceAfter) = VirtualPriceLibrary.quoteExactOutputOneForZeroWithLimit(
            liquidity,
            sqrtPriceLowerX96,
            sqrtPriceUpperX96,
            sqrtPriceLimitX96,
            amountOut
        );

        PoolId poolId = key.toId();    

        upperVirtualPrice[poolId].updatePrice(sqrtPriceAfter);

        delta = toBeforeSwapDelta(
            -int128(SafeCast.toInt128(amount0OutAfter)), // Specified amount (output provided by hook)
            int128(SafeCast.toInt128(amount1In)) // Unspecified amount (input owed to hook)
        );

        if (key.currency1 == PAIR_TOKEN) {
            _takeUSDC(amount1In);
            _settleUAsset(key.currency0, amount0OutAfter);

        } else {
            _takeUAsset(key.currency1, amount1In);
            _settleUSDC(amount0OutAfter);
        }

        emit JITSwapResult(poolId, false, sqrtPriceAfter, amount1In, amount0OutAfter);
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

        if (remain > 0) {
            if (remain > PAIR_TOKEN.balanceOf(address(merchant))) revert NotEnoughLiquidityUSDC();
            PAIR_TOKEN.settle(poolManager, merchant, remain, false);
        }
    }

    function _settleUAsset(Currency asset, uint256 amount) internal {
        uint256 settled = _settleWithClaims(asset, amount);
        uint256 remain = amount - settled;

        if (remain > 0) {
            address assetAddress = Currency.unwrap(asset);
            merchantController.mintFromHook(assetAddress, address(this), remain);
            asset.settle(poolManager, address(this), remain, false);
        }
    }

    function _settleWithClaims(Currency currency, uint256 amount) internal returns (uint256) {
        if (amount == 0) return 0;

        // Claims from hook for that currency
        uint256 claims = poolManager.balanceOf(address(this), currency.toId());
        if (claims == 0) return 0;

        uint256 useAmt = amount < claims ? amount : claims;
        currency.settle(poolManager, address(this), useAmt, true);

        // Clean up leftover claims
        if (claims > useAmt) {
            _clearCurrencyClaims(currency, claims - useAmt);
        }
        
        return useAmt;
    }

    function _clearCurrencyClaims(Currency currency, uint256 amount) internal {
        uint256 claims = poolManager.balanceOf(address(this), currency.toId());
        if (claims == 0) return;

        uint256 poolBalance = currency.balanceOf(address(poolManager));
        uint256 available = claims < poolBalance ? claims : poolBalance;
        if (available == 0) return;

        poolManager.burn(address(this), currency.toId(), available);
        if (_isPairCurrency(currency)) {
            currency.take(poolManager, merchant, available, false);
        } else {
            currency.take(poolManager, address(this), available, false);
            merchantController.burnFromHook(Currency.unwrap(currency), address(this), available);
        }
    }

    // ==============================================
    // ========== Post-swap sweeping (TX 2) =========
    // ==============================================
    function sweepToMerchant(PoolKey calldata key) external {
        if (address(key.hooks) != address(this)) revert InvalidHook();

        // Check if the currency is whitelisted
        if (_isPairCurrency(key.currency0)) {
            if (!merchantController.isAssetWhitelisted(address(Currency.unwrap(key.currency1)))) revert AssetNotAllowed();
        } else if (_isPairCurrency(key.currency1)) {
            if (!merchantController.isAssetWhitelisted(address(Currency.unwrap(key.currency0)))) revert AssetNotAllowed();
        } else {
            revert PairCurrencyNotAllowed();
        }
        
        poolManager.unlock(abi.encode(key));
    }

    function unlockCallback(bytes calldata data) external onlyPoolManager returns (bytes memory) {
        PoolKey memory key = abi.decode(data, (PoolKey));


        bool pairIs0 = _isPairCurrency(key.currency0);
        Currency pairCurrency = pairIs0 ? key.currency0 : key.currency1; // USDC
        Currency wrappedCurrency = pairIs0 ? key.currency1 : key.currency0; // uAsset

        // Burn wrapped claims (take to hook and burn)
        uint256 wrappedClaims = poolManager.balanceOf(address(this), wrappedCurrency.toId());
        if (wrappedClaims > 0) {
            poolManager.burn(address(this), wrappedCurrency.toId(), wrappedClaims);
            wrappedCurrency.take(poolManager, address(this), wrappedClaims, false);
            merchantController.burnFromHook(Currency.unwrap(wrappedCurrency), address(this), wrappedClaims);
        }

        // Move USDC claims to merchant
        uint256 pairClaims = poolManager.balanceOf(address(this), pairCurrency.toId());
        if (pairClaims > 0) {
            poolManager.burn(address(this), pairCurrency.toId(), pairClaims);
            pairCurrency.take(poolManager, merchant, pairClaims, false);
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

    function _setMerchant(address _merchant) private {
        if (_merchant == address(0)) revert ZeroAddress();
        merchant = _merchant;
    }

    function _isPairCurrency(Currency currency) private view returns (bool) {
        return Currency.unwrap(currency) == Currency.unwrap(PAIR_TOKEN);
    }

    function _isCallerBlacklisted(Currency currency) private view returns (bool) {
        IMinimalWrappedAssetV2 token = IMinimalWrappedAssetV2(Currency.unwrap(currency));
        return token.getUserBlacklist(tx.origin);
    }
}
