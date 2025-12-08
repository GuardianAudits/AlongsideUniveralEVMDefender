// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import "forge-std/Script.sol";
import {UniversalJITOracle} from "src/v4-hook/UniversalJITOracle.sol";
import {PoolId, PoolIdLibrary} from "@uniswap/v4-core/src/types/PoolId.sol";
import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {Currency} from "@uniswap/v4-core/src/types/Currency.sol";
import {IHooks} from "@uniswap/v4-core/src/interfaces/IHooks.sol";

/// @notice Pushes a single price update to UniversalJITOracle.
/// @dev Env vars:
/// - ORACLE (address): oracle contract
/// - PRIVATE_KEY (uint256): reporter key with ORACLE_REPORTER_ROLE
/// - POOL_ID (bytes32) OR set USE_POOL_KEY=true plus CURRENCY0, CURRENCY1, HOOK, FEE (uint24), TICK_SPACING (int24)
contract SetOraclePrice is Script {
    // address internal constant CURRENCY0 = 0x4298005F8613A036AB635C26Cc01A2A06220E322;
    // address internal constant CURRENCY1 = 0x75Ef3eb106a0803830DE95ccb23abBbbEB544a84;
    address internal constant CURRENCY0 = 0x0Ec3441C895Db45a93AA554780B6653E4C7da2c6;
    address internal constant CURRENCY1 = 0x4298005F8613A036AB635C26Cc01A2A06220E322;   // mUSDC


    function run() external {
        address oracleAddr = vm.envAddress("ORACLE");

        PoolId poolId = _readPoolId();

        UniversalJITOracle.OracleUpdate memory update = UniversalJITOracle.OracleUpdate({
            poolId: poolId,
            jitLowerTick: 52890,
            jitUpperTick: 52910,
            jitLowerRange: 1,
            jitUpperRange: 1,
            uAssetLiquidity: uint72(1),
            usdcLiquidity: uint72(1)
        });

        vm.startBroadcast();
        UniversalJITOracle(oracleAddr).setPrice(update);
        vm.stopBroadcast();

        console2.logBytes32(PoolId.unwrap(poolId));
    }

    function _readPoolId() internal view returns (PoolId) {
        bool usePoolKey = vm.envOr("USE_POOL_KEY", false);
        if (usePoolKey) {
            return PoolId.wrap(vm.envBytes32("POOL_ID"));
        }

        Currency currency0 = Currency.wrap(CURRENCY0);
        Currency currency1 = Currency.wrap(CURRENCY1);
        require(currency0 < currency1, "currency order");

        uint24 fee = uint24(vm.envOr("FEE", uint256(0)));
        int24 tickSpacing = int24(int256(vm.envOr("TICK_SPACING", uint256(1))));
        address hook = vm.envAddress("HOOK");

        PoolKey memory key = PoolKey({
            currency0: currency0,
            currency1: currency1,
            fee: fee,
            tickSpacing: tickSpacing,
            hooks: IHooks(hook)
        });

        return PoolIdLibrary.toId(key);
    }
}
