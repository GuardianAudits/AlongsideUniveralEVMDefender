// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import "forge-std/Script.sol";
import {UniversalJITOracle} from "src/v4-hook/UniversalJITOracle.sol";

/// @notice Deploys UniversalJITOracle for a given hook with configured MAX_DELTA_TICK and TICK_SPACING.
/// @dev Env vars:
/// MAX_DELTA_TICK, TICK_SPACING, REPORTER.
contract DeployJITOracle is Script {
    function run() external {
        int24 maxDeltaTick = int24(int256(vm.envInt("MAX_DELTA_TICK")));
        address reporter = vm.envAddress("REPORTER");

        vm.startBroadcast();

        UniversalJITOracle oracle = new UniversalJITOracle(maxDeltaTick);
        oracle.grantRole(oracle.ORACLE_REPORTER_ROLE(), reporter);

        console2.log("UniversalJITOracle:", address(oracle));
        console2.log("Reporter granted:", reporter);

        vm.stopBroadcast();
    }
}
