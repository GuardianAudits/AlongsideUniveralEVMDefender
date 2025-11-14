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
import {TransientPosition} from "./lib/TransientPosition.sol";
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
        if (TransientPosition.hasActivePosition(poolId)) return (BaseHook.beforeSwap.selector, BeforeSwapDeltaLibrary.ZERO_DELTA, 0);
        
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
        (ModifyLiquidityParams memory mlParams, BalanceDelta addDelta) = TransientPosition.read(poolId);
        if (mlParams.liquidityDelta == 0) return (BaseHook.afterSwap.selector, 0);

        // Remove JIT
        mlParams.liquidityDelta = -mlParams.liquidityDelta;
        (BalanceDelta exitDelta,) = poolManager.modifyLiquidity(key, mlParams, bytes(""));
        TransientPosition.clear(poolId);

        console.log("JIT remove - exitDelta0:", exitDelta.amount0());
        console.log("JIT remove - exitDelta1:", exitDelta.amount1());

        int128 net0 = addDelta.amount0() + exitDelta.amount0();
        int128 net1 = addDelta.amount1() + exitDelta.amount1();
        console.log("NET delta0:", net0);
        console.log("NET delta1:", net1);

        // 1) Cover deficits prioritizing claims and ERC20 balance of PM (INVENTORY)
        (, uint256 settledWrapped) = _settleDeficits(key, net0, net1);

        // 2) Positive net -> claims (mint claims to hook on behalf of MERCHANT)
        _takeSurplusToClaims(key, net0, net1);

        // 3) Update oracle round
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

        ModifyLiquidityParams memory mlParams = ModifyLiquidityParams({
            tickLower: tickLower,
            tickUpper: tickUpper,
            liquidityDelta: int256(uint256(liquidityDelta)),
            salt: 0
        });

        (BalanceDelta addDelta,) = poolManager.modifyLiquidity(key, mlParams, bytes(""));
        console.log("JIT add - callerDelta0:", addDelta.amount0());
        console.log("JIT add - callerDelta1:", addDelta.amount1());

        TransientPosition.save(key.toId(), mlParams, addDelta);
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


    function _computeReport(PoolKey calldata key, OracleReport memory report, bool zeroForOne) internal view returns (int24, int24, uint256) {    
        (, int24 currentTick,,) = StateLibrary.getSlot0(poolManager, key.toId());
        console.log("Current tick: %s", currentTick);

        // Bear in mind tickUpper must be greater than tickLower
        // If zero for one tick will decrease
        if (zeroForOne) {
            // If the user is buying uAssets use the oracle liquidity, if selling use the balance of the pair token
            uint256 liquidity = key.currency0 == PAIR_TOKEN ? report.liquidity : key.currency1.balanceOf(MERCHANT);

            // Calculate the range according to the oracle report
            int24 tickUpper = report.buyTick;
            int24 tickLower = tickUpper - int24(uint24(report.buyRange));

            // Check if the current tick is below the tick upper
            if (currentTick < tickUpper) {
                // If so, calculate the lowest nearest usable tick below the current tick
                tickUpper = TickAlignment.nearestUsableTickUpper(currentTick, key.tickSpacing);

                // If the new tick upper is below the tick lower the current tick is outside the oracle range, return 0 and skip JIT liquidity
                if (tickUpper <= tickLower) {
                    return (0,0,0);
                } else {
                    // TODO: Check this, should not underflow as already checked
                    uint24 newRange;
                    unchecked {
                        // casting to 'uint24' is safe because we've already checked that tickUpper >= tickLower
                        // forge-lint: disable-next-line(unsafe-typecast)
                        newRange = uint24(tickUpper - tickLower);
                    }
                    liquidity = _clampLiquidity(liquidity, report.sellRange, newRange);
                }

                // Otherwise, return the tick upper and lower
                return (tickLower, tickUpper, liquidity);
            }

            // Otherwise, if the current tick is above the reported buy tick, return as reported
            return (tickLower, tickUpper, liquidity);
        } else {
            // If the user is selling uAssets use the oracle liquidity, if buying use the balance of the pair token
            uint256 liquidity = key.currency1 == PAIR_TOKEN ? report.liquidity : key.currency0.balanceOf(MERCHANT);

            // Calculate the range according to the oracle report
            int24 tickLower = report.sellTick;
            int24 tickUpper = tickLower + int24(uint24(report.sellRange));

            // Check if the current tick is above the tick upper
            if (currentTick > tickUpper) {
                // If so, calculate the lowest nearest usable tick above the current tick
                tickLower = TickAlignment.nearestUsableTickLower(currentTick, key.tickSpacing);

                // If the new tick lower is above the tick upper the current tick is outside the oracle range, return 0 and skip JIT liquidity
                if (tickLower >= tickUpper) {
                    return (0,0,0);
                } else {
                    // TODO: Check this, should not underflow as already checked
                    uint24 newRange;
                    unchecked {
                        // casting to 'uint24' is safe because we've already checked that tickUpper >=  tickLower
                        // forge-lint: disable-next-line(unsafe-typecast)
                        newRange = uint24(tickUpper - tickLower);
                    }
                    liquidity = _clampLiquidity(liquidity, report.sellRange, newRange);
                }

                // Otherwise, return the tick upper and lower
                return (tickLower, tickUpper, liquidity);
            }

            // Otherwise, if the current tick is below the reported sell tick, return as reported
            return (tickLower, tickUpper, liquidity);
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
