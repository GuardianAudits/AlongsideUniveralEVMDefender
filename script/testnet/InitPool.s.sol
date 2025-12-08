// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import "forge-std/Script.sol";
import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {PoolId, PoolIdLibrary} from "@uniswap/v4-core/src/types/PoolId.sol";

import {Currency} from "@uniswap/v4-core/src/types/Currency.sol";
import {IHooks} from "@uniswap/v4-core/src/interfaces/IHooks.sol";
import {IPoolManager} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {Constants} from "@uniswap/v4-core/test/utils/Constants.sol";
import {AddressConstants} from "hookmate/constants/AddressConstants.sol";

/// @notice Initializes a Uniswap V4 pool with a hook using hookmate PoolManager.
/// @dev Env vars:
/// HOOK, FEE (uint24, default 0), TICK_SPACING (int24, default 1),
/// POOL_MANAGER optional: if unset, resolved from AddressConstants for current chain.
contract InitPool is Script {
    address internal constant CURRENCY0 = 0x0Ec3441C895Db45a93AA554780B6653E4C7da2c6;
    address internal constant CURRENCY1 = 0x4298005F8613A036AB635C26Cc01A2A06220E322;   // mUSDC
    //address internal constant CURRENCY0 = 0x4298005F8613A036AB635C26Cc01A2A06220E322;
    //address internal constant CURRENCY1 = 0x7b4fc7D0d96fcfB134836a7C420542583e3B558E;
    uint256 internal constant SQRT_PRICE = Constants.SQRT_PRICE_1_1;

    function run() external {
        Currency currency0 = Currency.wrap(CURRENCY0);
        Currency currency1 = Currency.wrap(CURRENCY1);

        require(currency0 < currency1, "Currency0 must be less than Currency1");

        address hook = vm.envAddress("HOOK");

        uint160 sqrtPriceX96 = uint160(SQRT_PRICE);
        uint24 fee = uint24(vm.envOr("FEE", uint256(0)));
        int24 tickSpacing = int24(int256(vm.envOr("TICK_SPACING", uint256(1))));

        address poolManagerAddr = vm.envOr("POOL_MANAGER", address(0));
        if (poolManagerAddr == address(0)) {
            poolManagerAddr = AddressConstants.getPoolManagerAddress(block.chainid);
        }

        PoolKey memory key = PoolKey({
            currency0: currency0,
            currency1: currency1,
            fee: fee,
            tickSpacing: tickSpacing,
            hooks: IHooks(hook)
        });

        vm.startBroadcast();

        IPoolManager(poolManagerAddr).initialize(key, sqrtPriceX96);
        console2.log("Initialized pool");
        console2.log("PoolManager:", poolManagerAddr);
        console2.log("Currency0:", Currency.unwrap(currency0));
        console2.log("Currency1:", Currency.unwrap(currency1));
        console2.log("Hook:", hook);
        console2.log("Fee:", fee);
        console2.log("TickSpacing:", tickSpacing);
        console2.log("SqrtPriceX96:", sqrtPriceX96);
        console2.log("PoolId:");
        console2.logBytes32(PoolId.unwrap(PoolIdLibrary.toId(key)));
        vm.stopBroadcast();
    }
}
