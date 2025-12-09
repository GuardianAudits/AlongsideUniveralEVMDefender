// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {Script} from "forge-std/Script.sol";
import {console} from "forge-std/console.sol";

import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {Currency} from "@uniswap/v4-core/src/types/Currency.sol";
import {IHooks} from "@uniswap/v4-core/src/interfaces/IHooks.sol";
import {PoolId, PoolIdLibrary} from "@uniswap/v4-core/src/types/PoolId.sol";

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {IUniversalRouter} from "lib/UniswapX/src/external/IUniversalRouter.sol";
import {IV4Router} from "lib/uniswap-hooks/lib/v4-periphery/src/interfaces/IV4Router.sol";
import {IPermit2} from "lib/uniswap-hooks/lib/v4-periphery/lib/permit2/src/interfaces/IPermit2.sol";
import {Actions} from "lib/uniswap-hooks/lib/v4-periphery/src/libraries/Actions.sol";

/// @notice Script to perform an exact-in swap through a Uniswap V4 pool on Unichain using Universal Router
contract SwapScript is Script {
    using PoolIdLibrary for PoolKey;

    // Universal Router command for V4 swap bundle (Commands.V4_SWAP)
    uint8 constant V4_CALL_COMMAND = 0x10;

    // Global Permit2 address (same on many chains, including Unichain)
    address constant PERMIT2 = 0x000000000022D473030F116dDEE9F6B43aC78BA3;

    // Config struct to reduce local variables
    struct SwapConfig {
        address universalRouterAddress;
        address currency0Address;
        address currency1Address;
        uint24 fee;
        int24 tickSpacing;
        address hookAddress;
        uint256 amountIn;
        uint256 amountOutMin;
        bool zeroForOne;
        uint256 deadline;
    }

    function run() external {
        SwapConfig memory cfg = _getConfig();
        
        vm.startBroadcast();
        _executeSwap(cfg);
        vm.stopBroadcast();
    }
    
    function _getConfig() internal view returns (SwapConfig memory) {
        return SwapConfig({
            universalRouterAddress: vm.envOr("UNIVERSAL_ROUTER", address(0xEf740bf23aCaE26f6492B10de645D6B98dC8Eaf3)),
            currency0Address: address(0x4298005F8613A036AB635C26Cc01A2A06220E322),
            currency1Address: address(0xBe311BabB872da9E9D40b967efCa3DaaF1d72C1c),
            fee: 0,
            tickSpacing: 1,
            hookAddress: address(0xfab906bce2c66C552B3348c78c92547931136Aa8),
            amountIn: 1_000_000,
            amountOutMin: 0,
            zeroForOne: true,
            deadline: block.timestamp + 3600
        });
    }
    
    function _executeSwap(SwapConfig memory cfg) internal {
        address user = msg.sender;
        IUniversalRouter universalRouter = IUniversalRouter(cfg.universalRouterAddress);
        IPermit2 permit2 = IPermit2(PERMIT2);

        IERC20 tokenIn = IERC20(cfg.zeroForOne ? cfg.currency0Address : cfg.currency1Address);
        IERC20 tokenOut = IERC20(cfg.zeroForOne ? cfg.currency1Address : cfg.currency0Address);

        PoolKey memory poolKey = PoolKey({
            currency0: Currency.wrap(cfg.currency0Address),
            currency1: Currency.wrap(cfg.currency1Address),
            fee: cfg.fee,
            tickSpacing: cfg.tickSpacing,
            hooks: IHooks(cfg.hookAddress)
        });

        _logConfig(cfg, user, poolKey);
        
        uint256 tokenInBalanceBefore = tokenIn.balanceOf(user);
        uint256 tokenOutBalanceBefore = tokenOut.balanceOf(user);
        
        _logBalancesBefore(tokenInBalanceBefore, tokenOutBalanceBefore);
        require(tokenInBalanceBefore >= cfg.amountIn, "Not enough input token balance");

        _setupApprovals(tokenIn, permit2, cfg.universalRouterAddress, cfg.amountIn, user);
        
        bytes[] memory inputs = _buildSwapInputs(poolKey, cfg);

        console.log("\n=== Executing Swap via UniversalRouter (Unichain) ===");
        universalRouter.execute(abi.encodePacked(bytes1(V4_CALL_COMMAND)), inputs, cfg.deadline);

        _logResults(tokenIn, tokenOut, user, tokenInBalanceBefore, tokenOutBalanceBefore);
    }
    
    function _logConfig(SwapConfig memory cfg, address user, PoolKey memory poolKey) internal view {
        console.log("=== Swap Configuration (Unichain) ===");
        console.log("Universal Router:", cfg.universalRouterAddress);
        console.log("User (broadcaster):", user);
        console.log("Amount In:", cfg.amountIn);
        console.log("Zero For One:", cfg.zeroForOne);
        console.logBytes32(PoolId.unwrap(poolKey.toId()));
    }
    
    function _logBalancesBefore(uint256 tokenInBal, uint256 tokenOutBal) internal pure {
        console.log("\n=== Balances Before Swap ===");
        console.log("Token In Balance:", tokenInBal);
        console.log("Token Out Balance:", tokenOutBal);
    }
    
    function _setupApprovals(IERC20 tokenIn, IPermit2 permit2, address router, uint256 amount, address user) internal {
        if (tokenIn.allowance(user, address(permit2)) < amount) {
            tokenIn.approve(address(permit2), type(uint256).max);
        }
        permit2.approve(address(tokenIn), router, uint160(amount), uint48(block.timestamp + 1 days));
    }
    
    function _buildSwapInputs(PoolKey memory poolKey, SwapConfig memory cfg) internal pure returns (bytes[] memory inputs) {
        bytes memory actions = abi.encodePacked(
            bytes1(uint8(Actions.SWAP_EXACT_IN_SINGLE)),
            bytes1(uint8(Actions.SETTLE_ALL)),
            bytes1(uint8(Actions.TAKE_ALL))
        );

        Currency currencyIn = cfg.zeroForOne ? poolKey.currency0 : poolKey.currency1;
        Currency currencyOut = cfg.zeroForOne ? poolKey.currency1 : poolKey.currency0;

        bytes[] memory params = new bytes[](3);
        params[0] = abi.encode(IV4Router.ExactInputSingleParams({
            poolKey: poolKey,
            zeroForOne: cfg.zeroForOne,
            amountIn: uint128(cfg.amountIn),
            amountOutMinimum: uint128(cfg.amountOutMin),
            hookData: bytes("")
        }));
        params[1] = abi.encode(currencyIn, cfg.amountIn);
        params[2] = abi.encode(currencyOut, cfg.amountOutMin);

        inputs = new bytes[](1);
        inputs[0] = abi.encode(actions, params);
    }
    
    function _logResults(IERC20 tokenIn, IERC20 tokenOut, address user, uint256 inBefore, uint256 outBefore) internal view {
        uint256 inAfter = tokenIn.balanceOf(user);
        uint256 outAfter = tokenOut.balanceOf(user);
        console.log("\n=== Swap Results ===");
        console.log("Token In Spent:", inBefore - inAfter);
        console.log("Token Out Received:", outAfter - outBefore);
    }
}
