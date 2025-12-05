// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {Script, console2 as console} from "forge-std/Script.sol";
import {UNISWAP_V4_QUOTER, DEV_UNIVERSRAL_HOOK_ADDRESS} from "script/base/ScriptConstants.s.sol";

import {IV4Quoter} from "@uniswap/v4-periphery/src/interfaces/IV4Quoter.sol";
import {IHooks} from "@uniswap/v4-core/src/interfaces/IHooks.sol";
import {Currency} from "@uniswap/v4-core/src/types/Currency.sol";
import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";

contract QuoteScript is Script {
    function run() external {
        Currency currency0 = Currency.wrap(address(0x4298005F8613A036AB635C26Cc01A2A06220E322));
        Currency currency1 = Currency.wrap(address(0xBe311BabB872da9E9D40b967efCa3DaaF1d72C1c));
        
        PoolKey memory poolKey = PoolKey({
            currency0: currency0,
            currency1: currency1,
            fee: 0,
            tickSpacing: 1,
            hooks: IHooks(DEV_UNIVERSRAL_HOOK_ADDRESS)
        });

        IV4Quoter.QuoteExactSingleParams memory params = IV4Quoter.QuoteExactSingleParams({
            poolKey: poolKey,
            zeroForOne: true,
            exactAmount: 2_000_000,
            hookData: bytes("")
        });

        (uint256 amountOut, uint256 gasEstimate) = UNISWAP_V4_QUOTER.quoteExactInputSingle(params);

        console.log("Amount Out:", amountOut);
        console.log("Gas Estimate:", gasEstimate);
    }
}