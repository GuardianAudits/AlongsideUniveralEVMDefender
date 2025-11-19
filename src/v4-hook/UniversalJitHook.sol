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
import {BeforeSwapDelta, BeforeSwapDeltaLibrary} from "@uniswap/v4-core/src/types/BeforeSwapDelta.sol";

// Uniswap V4 Core Libraries
import {Hooks} from "@uniswap/v4-core/src/libraries/Hooks.sol";
import {TickMath} from "@uniswap/v4-core/src/libraries/TickMath.sol";
import {StateLibrary} from "@uniswap/v4-core/src/libraries/StateLibrary.sol";

// Hook Interfaces
import {IMinimalJITOracle, OracleReport} from "./interfaces/IMinimalJITOracle.sol";
import {IMinimalMerchantController} from "./interfaces/IMinimalMerchantController.sol";

// Hook Libraries
import {TransientPosition, TransientPositionLibrary} from "./lib/TransientPosition.sol";
import {TickAlignment} from "./lib/TickAlignment.sol";

import {Ownable} from "solady/auth/Ownable.sol";

contract UniversalJitHook is BaseHook, Ownable {
    using PoolIdLibrary for PoolKey;
    using CurrencySettler for Currency;
    using CurrencyLibrary for Currency;
    using BalanceDeltaLibrary for BalanceDelta;

    Currency public immutable PAIR_TOKEN;
    address public immutable MERCHANT;

    IMinimalJITOracle public oracle;
    IMinimalMerchantController public merchantController;

    error AssetNotAllowed();
    error PairCurrencyNotAllowed();
    error ZeroAddress();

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
            beforeSwapReturnDelta: false,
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

        return (BaseHook.beforeInitialize.selector);
    }
    
     function _beforeSwap(address, PoolKey calldata key, SwapParams calldata swapParams, bytes calldata)
        internal
        override
        returns (bytes4, BeforeSwapDelta, uint24)
    {
        console.log("ENTERING BEFORE SWAP HOOK");

        PoolId poolId = key.toId();

        // Check that a liquidity position is not already active    
        if (TransientPositionLibrary.hasActivePosition(poolId)) return (BaseHook.beforeSwap.selector, BeforeSwapDeltaLibrary.ZERO_DELTA, 0);
        
        // Get the oracle report
        OracleReport memory report;
        try oracle.safeGetPrice(poolId) returns (OracleReport memory _report) {
            report = _report;
        } catch {
            // If the oracle report is not available, return a zero delta and skip JIT
            return (BaseHook.beforeSwap.selector, BeforeSwapDeltaLibrary.ZERO_DELTA, 0);
        }

        // Compute the range and liquidity based on oracle and current pool status
        (int24 tickLower, int24 tickUpper, uint256 liquidity) = _computeReport(key, report, swapParams.zeroForOne);
        if (liquidity == 0) return (BaseHook.beforeSwap.selector, BeforeSwapDeltaLibrary.ZERO_DELTA, 0);

        // Create the JIT position
        _createJitPosition(key, swapParams.zeroForOne, tickLower, tickUpper, liquidity);

        return (BaseHook.beforeSwap.selector, BeforeSwapDeltaLibrary.ZERO_DELTA, 0);
    }

    function _afterSwap(address sender, PoolKey calldata key, SwapParams calldata params, BalanceDelta, bytes calldata)
        internal
        override
        returns (bytes4, int128)
    {
        console.log("ENTERING AFTER SWAP HOOK");
        console.log("Sender:", sender);

        // Read the position from transient storage and return if there is no JIT position
        PoolId poolId = key.toId();
        TransientPosition memory transientPosition = TransientPositionLibrary.read(poolId);
        if (transientPosition.liquidityDelta == 0) return (BaseHook.afterSwap.selector, 0);

        // Setup position and remove JIT
        ModifyLiquidityParams memory mlParams = ModifyLiquidityParams({
            tickLower: transientPosition.tickLower,
            tickUpper: transientPosition.tickUpper,
            liquidityDelta: - transientPosition.liquidityDelta,
            salt: 0
        });
        (BalanceDelta exitDelta,) = poolManager.modifyLiquidity(key, mlParams, bytes(""));

        // Clear the position from transient storage
        TransientPositionLibrary.clear(poolId);

        console.log("JIT remove - exitDelta0:", exitDelta.amount0());
        console.log("JIT remove - exitDelta1:", exitDelta.amount1());

        int128 net0 = transientPosition.balanceDelta.amount0() + exitDelta.amount0();
        int128 net1 = transientPosition.balanceDelta.amount1() + exitDelta.amount1();
        console.log("NET delta0:", net0);
        console.log("NET delta1:", net1);

        // Cover deficits prioritizing claims and ERC20 balance of PM (INVENTORY)
        (, uint256 settledWrapped) = _settleDeficits(key, net0, net1);

        // Positive net -> claims (mint claims to hook on behalf of MERCHANT)
        _takeSurplusToClaims(key, net0, net1);

        // Update oracle round
        _updateOracleRound(key, params.zeroForOne, settledWrapped);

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
    

    /// @dev Update the oracle round
    function _updateOracleRound(PoolKey calldata key, bool zeroForOne, uint256 settledWrapped) private {
        (, int24 currentTick,,) = StateLibrary.getSlot0(poolManager, key.toId());
        oracle.updateRoundAfterSwap(key.toId(), uint128(settledWrapped), currentTick, zeroForOne);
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
        (, int24 currentTick,,) = StateLibrary.getSlot0(poolManager, key.toId());
        console.log("Current tick: %s", currentTick);
        

        if (zeroForOne) {
            // If the user is buyinf uAssets use the oracle liquidity, if selling use the balance of the pair token
            uint256 liquidity = key.currency0 == PAIR_TOKEN ? report.liquidity : key.currency1.balanceOf(MERCHANT);

            // Calculate the range according to the oracle report
            int24 tickUpper = report.jitUpperTick;
            int24 tickLower = tickUpper - int24(report.jitUpperRange);

            // If the current tick for the pool is past beyond the lowest range or there is no range/liquidity left, skip liquidity
            if (currentTick <= tickLower || tickUpper == tickLower) {
                return(0,0,0);
            } else {
                // Otherwise, clamp the liquidity to the nearest higher usable tick
                tickUpper = TickAlignment.nearestUsableTickUpper(currentTick, key.tickSpacing);

                // Increase liquidity accordingly so the range [tickLower, currentTick] still has all the reported/usable liquidity
                {
                    // TODO: Check this can't be negative
                    uint24 oldRange = uint24(tickUpper - report.jitUpperTick);
                    uint24 newRange = uint24(tickUpper - tickLower);
                    liquidity = _clampLiquidity(liquidity, oldRange, newRange);
                }

                return(tickLower, tickUpper, liquidity);
            }
        } else {
            // If the user is buyinf uAssets use the oracle liquidity, if selling use the balance of the pair token
            uint256 liquidity = key.currency0 == PAIR_TOKEN ? report.liquidity : key.currency1.balanceOf(MERCHANT);

            // Calculate the range according to the oracle report
            int24 tickLower = report.jitLowerTick;
            int24 tickUpper = tickLower + int24(uint24(report.jitLowerRange));

            // If the current tick for the pool is past beyond the lowest range or there is no range/liquidity left, skip liquidity
            if (currentTick <= tickLower || tickUpper == tickLower) {
                return(0,0,0);
            } else {
                // Otherwise, clamp the liquidity to the nearest lower usable tick
                tickLower = TickAlignment.nearestUsableTickLower(currentTick, key.tickSpacing);

                // Increase liquidity accordingly so the range [tickLower, currentTick] still has all the reported/usable liquidity
                {
                    // TODO: Check this can't be negative
                    uint24 oldRange = uint24(tickUpper - report.jitLowerTick);
                    uint24 newRange = uint24(tickUpper - tickLower);
                    liquidity = _clampLiquidity(liquidity, oldRange, newRange);
                }

                return(tickLower, tickUpper, liquidity);
            }
        }
    }

    function _calculateDelta(PoolKey calldata key, uint160 sqrtPriceX96Before, int24 originalTick, int24 tickLower, int24 tickUpper) internal view returns (int128) {
        bytes32 poolId = key.toId();
        uint128 L = jitL[poolId];
        if (L == 0) {
            return (BaseHook.afterSwap.selector, 0);
        }

        (uint160 sqrtPriceAfterX96,,,,,) = poolManager.getSlot0(poolId);

        // Virtual lower (mid) tick = 5 (half of 0..10)
        int24 virtualLowerTick = 5;
        uint160 sqrtPriceVirtualLowerX96 =
            TickMath.getSqrtPriceAtTick(virtualLowerTick);

        // If we didn't even reach the virtual lower bound, no adjustment:
        if (sqrtPriceAfterX96 <= sqrtPriceVirtualLowerX96) {
            return (BaseHook.afterSwap.selector, 0);
        }

        // Clamp the start to be below the virtual lower
        // (in your example tick was exactly 0, so sqrtPriceBeforeX96 < sqrtPriceVirtualLowerX96)
        uint160 sqrtA = sqrtPriceBeforeX96;
        uint160 sqrtB = sqrtPriceVirtualLowerX96;
        if (sqrtA > sqrtB) {
            // swap to keep [lower, upper] ordering for SqrtPriceMath
            (sqrtA, sqrtB) = (sqrtB, sqrtA);
        }


        // This is the piece you want to "remove" so that economically you only
        // behave as if your liquidity was active from tick 5 upwards.

        // Note: these are *unsigned* amounts for that sub-range.
        uint256 extraAmount0 = SqrtPriceMath.getAmount0Delta(
            sqrtA,
            sqrtB,
            L,
            /*roundUp=*/true
        );
        uint256 extraAmount1 = SqrtPriceMath.getAmount1Delta(
            sqrtA,
            sqrtB,
            L,
            /*roundUp=*/true
        );

        // Direction: token1 -> token0, so:
        //   - exactInput: specified = token1, unspecified = token0  (user fixes token1 in)
        //   - exactOutput: specified = token0, unspecified = token1 (user fixes token0 out)
        //
        // afterSwap must return a delta in *unspecified* currency:
        //   > Positive: the hook is owed / took that currency.
        //
        // We want:
        //   - exactInput  → user gets *less token0* → hook takes extraAmount0
        //   - exactOutput → user *pays more token1* → hook takes extraAmount1

        if (exactInput) {
            // unspecified = token0
            deltaHookToPool = int256(extraAmount0).toInt128();
        } else {
            // exactOutput, unspecified = token1
            deltaHookToPool = int256(extraAmount1).toInt128();
        }

        return (BaseHook.afterSwap.selector, deltaHookToPool);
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

    function _calculateLiquidityDelta(bool zeroForOne, int24 tickLower, int24 tickUpper, uint256 liquidity)
        private
        pure
        returns (uint128)
    {
        uint160 sqrtPriceLowerX96 = TickMath.getSqrtPriceAtTick(tickLower);
        uint160 sqrtPriceUpperX96 = TickMath.getSqrtPriceAtTick(tickUpper);

        console.log("Sqrt price lower X96: %s", sqrtPriceLowerX96);
        console.log("Sqrt price upper X96: %s", sqrtPriceUpperX96);

        return zeroForOne ? LiquidityAmounts.getLiquidityForAmount0(sqrtPriceLowerX96, sqrtPriceUpperX96, liquidity) : LiquidityAmounts.getLiquidityForAmount1(sqrtPriceLowerX96, sqrtPriceUpperX96, liquidity);
    }

    function _clampLiquidity(uint256 liquidity, uint24 originalRange, uint24 newRange) internal pure returns (uint256) {
        return (liquidity * newRange) / originalRange;
    }

    function _min3(uint256 a, uint256 b, uint256 c) private pure returns (uint256) {
        uint256 m = a < b ? a : b;
        return m < c ? m : c;
    }

}
