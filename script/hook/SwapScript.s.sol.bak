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

    function run() external {
        // --------------------------------------------------
        // 1. Basic config (Unichain mainnet)
        // --------------------------------------------------

        // Universal Router on Unichain mainnet
        // You can override with env var UNIVERSAL_ROUTER if needed
        address universalRouterAddress = vm.envOr(
            "UNIVERSAL_ROUTER",
            address(0xEf740bf23aCaE26f6492B10de645D6B98dC8Eaf3)
        );

        // Pool configuration
        // IMPORTANT: v4 requires currency0 < currency1 by address
        // Here we assume this order is already correct
        address currency0Address = address(0x4298005F8613A036AB635C26Cc01A2A06220E322); // USDC (example)
        address currency1Address = address(0xBe311BabB872da9E9D40b967efCa3DaaF1d72C1c); // other token (example)
        uint24 fee = 0;
        int24 tickSpacing = 1;
        address hookAddress = address(0xfab906bce2c66C552B3348c78c92547931136Aa8);

        // Swap configuration
        uint256 amountIn = 1_000_000;      // 1 USDC if 6 decimals
        uint256 amountOutMin = 0;          // you should set a real minOut based on a quote
        bool zeroForOne = true;           // true: currency0 -> currency1, false: currency1 -> currency0
        uint256 deadline = block.timestamp + 3600;

        // Start broadcasting as the EOA
        vm.startBroadcast();

        // During broadcast, msg.sender is the EOA that is sending the tx
        address user = msg.sender;

        IUniversalRouter universalRouter = IUniversalRouter(universalRouterAddress);
        IPermit2 permit2 = IPermit2(PERMIT2);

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

        console.log("=== Swap Configuration (Unichain) ===");
        console.log("Universal Router:", universalRouterAddress);
        console.log("Permit2:", PERMIT2);
        console.log("User (broadcaster):", user);
        console.log("Currency0:", currency0Address);
        console.log("Currency1:", currency1Address);
        console.log("Hook Address:", hookAddress);
        console.log("Amount In:", amountIn);
        console.log("Amount Out Min:", amountOutMin);
        console.log("Zero For One:", zeroForOne);
        console.log("Deadline:", deadline);
        console.logBytes32(PoolId.unwrap(poolKey.toId()));

        // --------------------------------------------------
        // 2. Balances & approvals (Permit2 + Universal Router)
        // --------------------------------------------------

        uint256 tokenInBalanceBefore = tokenIn.balanceOf(user);
        uint256 tokenOutBalanceBefore = tokenOut.balanceOf(user);

        console.log("\n=== Balances Before Swap ===");
        console.log("Token In Balance (user):", tokenInBalanceBefore);
        console.log("Token Out Balance (user):", tokenOutBalanceBefore);

        require(tokenInBalanceBefore >= amountIn, "Not enough input token balance");

        // 2.1 Approve Permit2 to pull tokenIn from the user
        if (tokenIn.allowance(user, address(permit2)) < amountIn) {
            console.log("Approving Permit2 to spend tokenIn from user...");
            // msg.sender is the user during broadcast, so this sets allowance: user -> Permit2
            tokenIn.approve(address(permit2), type(uint256).max);
        }

        // 2.2 Approve Universal Router inside Permit2 (user -> UniversalRouter for tokenIn)
        console.log("Granting Permit2 approval to UniversalRouter...");
        permit2.approve(
            address(tokenIn),
            universalRouterAddress,
            uint160(amountIn),                 // max amount for this approval
            uint48(block.timestamp + 1 days)   // approval expiration
        );

        // --------------------------------------------------
        // 3. Build Universal Router v4 swap payload
        // --------------------------------------------------

        // Command: V4 swap (same as Commands.V4_SWAP = 0x10)
        bytes memory commands = abi.encodePacked(bytes1(V4_CALL_COMMAND));

        // Actions: exact-in single pool -> settle all -> take all
        bytes memory actions = abi.encodePacked(
            bytes1(uint8(Actions.SWAP_EXACT_IN_SINGLE)),
            bytes1(uint8(Actions.SETTLE_ALL)),
            bytes1(uint8(Actions.TAKE_ALL))
        );

        // Decide input/output currencies based on zeroForOne
        Currency currencyIn = zeroForOne ? poolKey.currency0 : poolKey.currency1;
        Currency currencyOut = zeroForOne ? poolKey.currency1 : poolKey.currency0;

        // Params array for the three actions
        bytes[] memory params = new bytes[](3);

        // 3.1 Params for SWAP_EXACT_IN_SINGLE
        // struct ExactInputSingleParams {
        //   PoolKey poolKey;
        //   bool zeroForOne;
        //   uint128 amountIn;
        //   uint128 amountOutMinimum;
        //   bytes hookData;
        // }
        params[0] = abi.encode(
            IV4Router.ExactInputSingleParams({
                poolKey: poolKey,
                zeroForOne: zeroForOne,
                amountIn: uint128(amountIn),
                amountOutMinimum: uint128(amountOutMin),
                hookData: bytes("") // hookData (no extra hook data)
            })
        );

        // 3.2 Params for SETTLE_ALL
        // (Currency currency, uint256 maxAmount)
        params[1] = abi.encode(currencyIn, amountIn);

        // 3.3 Params for TAKE_ALL
        // (Currency currency, uint256 minAmount)
        params[2] = abi.encode(currencyOut, amountOutMin);

        // 3.4 Wrap actions + params as the single input for V4_SWAP
        bytes[] memory inputs = new bytes[](1);
        inputs[0] = abi.encode(actions, params);

        // --------------------------------------------------
        // 4. Execute swap via Universal Router
        // --------------------------------------------------
        console.log("\n=== Executing Swap via UniversalRouter (Unichain) ===");
        universalRouter.execute(commands, inputs, deadline);

        // --------------------------------------------------
        // 5. Post-swap balances and logs
        // --------------------------------------------------
        uint256 tokenInBalanceAfter = tokenIn.balanceOf(user);
        uint256 tokenOutBalanceAfter = tokenOut.balanceOf(user);

        console.log("\n=== Swap Results ===");
        console.log("Token In Balance (user) - After:", tokenInBalanceAfter);
        console.log("Token Out Balance (user) - After:", tokenOutBalanceAfter);
        console.log("Token In Spent:", tokenInBalanceBefore - tokenInBalanceAfter);
        console.log("Token Out Received:", tokenOutBalanceAfter - tokenOutBalanceBefore);

        vm.stopBroadcast();
    }
}
