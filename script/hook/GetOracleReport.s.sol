// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {Script, console2 as console} from "forge-std/Script.sol";
import {UNIVERSAL_JIT_ORACLE} from "script/base/ScriptConstants.s.sol";

import {UniversalJitHook} from "src/v4-hook/UniversalJitHook.sol";
import {UniversalJITOracle, OracleReport} from "src/v4-hook/UniversalJITOracle.sol";
import {PoolId} from "@uniswap/v4-core/src/types/PoolId.sol";

contract GetOracleReportScript is Script {
    PoolId constant POOL_ID = PoolId.wrap(bytes32(uint256(123)));
    
    function run() external view {
        _run(POOL_ID);
    }
    
    function _run(PoolId poolId) internal view {
        OracleReport memory report = UNIVERSAL_JIT_ORACLE.safeGetPrice(poolId);
        console.log("jitLowerTick:", report.jitLowerTick);
        console.log("jitUpperTick:", report.jitUpperTick);
    }
}