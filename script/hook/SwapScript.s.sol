// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {Script} from "forge-std/Script.sol";
import {console} from "forge-std/console.sol";

import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {Currency} from "@uniswap/v4-core/src/types/Currency.sol";
import {IHooks} from "@uniswap/v4-core/src/interfaces/IHooks.sol";
import {IPoolManager} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {IUniswapV4Router04} from "hookmate/interfaces/router/IUniswapV4Router04.sol";
import {IUniversalRouter} from "lib/UniswapX/src/external/IUniversalRouter.sol";
import {IERC20} from "@openzeppelin/uniswap-hooks/src/utils/CurrencySettler.sol";
import {Constants} from "@uniswap/v4-core/test/utils/Constants.sol";

/// @notice Script to perform a swap through a Uniswap V4 pool using UniversalRouter
contract SwapScript is Script {
    // UniversalRouter command for calling an external contract
    // Command 0x10 is typically for CALL operations in UniversalRouter
    uint8 constant CALL = 0x10;
    
    // Selector for swapExactTokensForTokens (single-pool version)
    // Function signature: swapExactTokensForTokens(uint256,uint256,bool,(address,address,uint24,int24,address),bytes,address,uint256)
    // Computed using: cast sig "swapExactTokensForTokens(uint256,uint256,bool,(address,address,uint24,int24,address),bytes,address,uint256)"
    bytes4 constant SWAP_EXACT_INPUT_SINGLE_SELECTOR = bytes4(0x414bf389);

    function run() external {
        // Get configuration from environment variables or use defaults
        address poolManagerAddress = address(0x1F98400000000000000000000000000000000004);
        address universalRouterAddress = vm.envOr(
            "UNIVERSAL_ROUTER",
            address(0xEf740bf23aCaE26f6492B10de645D6B98dC8Eaf3) // Mainnet UniversalRouter
        );
        address v4RouterAddress = vm.envOr(
            "V4_ROUTER",
            address(0xEf740bf23aCaE26f6492B10de645D6B98dC8Eaf3) // Default V4Router address
        );
        
        // Pool configuration
        address currency0Address = address(0x4298005F8613A036AB635C26Cc01A2A06220E322); // USDC
        address currency1Address = address(0xBe311BabB872da9E9D40b967efCa3DaaF1d72C1c);
        uint24 fee = 0;
        int24 tickSpacing = 1;
        address hookAddress = address(0xfab906bce2c66C552B3348c78c92547931136Aa8);
        
        // Swap configuration
        uint256 amountIn = 1_000_000;
        uint256 amountOutMin = 0    ;
        bool zeroForOne = true;
        address receiver = msg.sender;
        uint256 deadline = block.timestamp + 3600;
        
        // Load contracts
        IPoolManager poolManager = IPoolManager(poolManagerAddress);
        IUniversalRouter universalRouter = IUniversalRouter(payable(universalRouterAddress));
        IUniswapV4Router04 v4Router = IUniswapV4Router04(payable(v4RouterAddress));
        IERC20 tokenIn = IERC20(zeroForOne ? currency0Address : currency1Address);
        IERC20 tokenOut = IERC20(zeroForOne ? currency1Address : currency0Address);
        
        // Create pool key
        PoolKey memory poolKey = PoolKey({
            currency0: Currency.wrap(currency0Address),
            currency1: Currency.wrap(currency1Address),
            fee: fee,
            tickSpacing: tickSpacing,
            hooks: IHooks(hookAddress)
        });
        
        console.log("=== Swap Configuration ===");
        console.log("Pool Manager:", address(poolManager));
        console.log("Universal Router:", address(universalRouter));
        console.log("V4 Router:", address(v4Router));
        console.log("Currency0:", currency0Address);
        console.log("Currency1:", currency1Address);
        console.log("Hook Address:", hookAddress);
        console.log("Amount In:", amountIn);
        console.log("Amount Out Min:", amountOutMin);
        console.log("Zero For One:", zeroForOne);
        console.log("Receiver:", receiver);
        console.log("Deadline:", deadline);
        
        // Get balances before swap
        uint256 tokenInBalanceBefore = tokenIn.balanceOf(msg.sender);
        uint256 tokenOutBalanceBefore = tokenOut.balanceOf(receiver);
        
        console.log("\n=== Balances Before Swap ===");
        console.log("Token In Balance (sender):", tokenInBalanceBefore);
        console.log("Token Out Balance (receiver):", tokenOutBalanceBefore);
        
        vm.startBroadcast();
        
        // Approve V4Router to spend tokens (UniversalRouter will handle the call)
        if (tokenIn.allowance(msg.sender, address(v4Router)) < amountIn) {
            console.log("Approving V4Router to spend tokens...");
            tokenIn.approve(address(v4Router), type(uint256).max);
        }
        
        // Encode the call to V4Router's swapExactTokensForTokens function (single-pool version)
        // Using the selector constant to avoid ambiguity (there's also a multi-pool version)
        bytes memory v4RouterCallData = abi.encodeWithSelector(
            SWAP_EXACT_INPUT_SINGLE_SELECTOR,
            amountIn,
            amountOutMin,
            zeroForOne,
            poolKey,
            Constants.ZERO_BYTES, // hookData
            receiver,
            deadline
        );
        
        // UniversalRouter CALL command expects: (address target, uint256 value, bytes data)
        bytes memory callInput = abi.encode(
            address(v4Router), // target contract
            uint256(0),        // value (0 for token swaps)
            v4RouterCallData   // encoded function call
        );
        
        // Create commands and inputs arrays for UniversalRouter
        bytes memory commands = abi.encodePacked(CALL);
        bytes[] memory inputs = new bytes[](1);
        inputs[0] = callInput;
        
        // Perform the swap through UniversalRouter
        console.log("\n=== Executing Swap via UniversalRouter ===");
        universalRouter.execute(commands, inputs, deadline);
        
        vm.stopBroadcast();
        
        // Get balances after swap
        uint256 tokenInBalanceAfter = tokenIn.balanceOf(msg.sender);
        uint256 tokenOutBalanceAfter = tokenOut.balanceOf(receiver);
        
        console.log("\n=== Swap Results ===");
        console.log("Token In Balance (sender) - After:", tokenInBalanceAfter);
        console.log("Token Out Balance (receiver) - After:", tokenOutBalanceAfter);
        console.log("Token In Spent:", tokenInBalanceBefore - tokenInBalanceAfter);
        console.log("Token Out Received:", tokenOutBalanceAfter - tokenOutBalanceBefore);
        
        console.log("\n=== Swap Completed Successfully! ===");
    }
}

