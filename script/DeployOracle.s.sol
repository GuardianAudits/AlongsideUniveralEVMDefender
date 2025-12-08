// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {Script} from "forge-std/Script.sol";
import {console} from "forge-std/console.sol";
import {UniversalJITOracle} from "../src/v4-hook/UniversalJITOracle.sol";
import {UniversalJITHook} from "../src/v4-hook/UniversalJITHook.sol";

/// @notice Deploys the UniversalJITOracle contract and optionally updates the hook's oracle address
contract DeployOracle is Script {
    function run() public {
        // Load deployer key from env: PRIVATE_KEY
        uint256 deployerKey = vm.envUint("PRIVATE_KEY");

        // Get maxDeltaTick from environment variable (default: 1000)
        int24 maxDeltaTick = 887272;

        // Optional: Hook address to update oracle (if not provided, skip update)
        address hookAddress = address(0x7964543727821D4406FF0F2a2ca79D684147EAa8);

        vm.startBroadcast(deployerKey);

        // Deploy the oracle
        // UniversalJITOracle oracle = new UniversalJITOracle(maxDeltaTick);
        UniversalJITOracle oracle = UniversalJITOracle(address(0x706972300a7213d723F5a6F1BC4041cfA812cc71));
        oracle.grantRole(oracle.ORACLE_REPORTER_ROLE(), 0xDD2BFf2A942dF7E687D7A16B027A2b4bE13A5dFa);

        vm.stopBroadcast();

        console.log("UniversalJITOracle deployed at:", address(oracle));
        console.log("MAX_DELTA_TICK:", uint256(int256(maxDeltaTick)));

        // If hook address is provided, update the oracle address in the hook
        if (hookAddress != address(0)) {
            vm.startBroadcast(deployerKey);

            // UniversalJITHook hook = UniversalJITHook(hookAddress);
            // hook.setOracle(oracle);

            vm.stopBroadcast();

            // console.log("Oracle address updated in hook:", hookAddress);
        } else {
            console.log("HOOK_ADDRESS not provided, skipping hook update");
            console.log("To update the hook later, call hook.setOracle() with address:", address(oracle));
        }
    }
}

