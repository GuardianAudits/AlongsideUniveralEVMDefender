// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {Script, console2 as console} from "forge-std/Script.sol";
import {UNIVERSAL_JIT_ORACLE} from "script/base/ScriptConstants.s.sol";

import {UniversalJitHook} from "src/v4-hook/UniversalJitHook.sol";
import {UniversalJITOracle} from "src/v4-hook/UniversalJITOracle.sol";

contract QuoteScript is Script {
    bytes32 constant POOL_ID = bytes32(uint256(123));
    
    function run() external {
        run(POOL_ID);
    }
    
    function run(bytes32 poolId) external {
        OracleReport memory report = UNIVERSAL_JIT_ORACLE.safeGetPrice(poolId);
    }
}