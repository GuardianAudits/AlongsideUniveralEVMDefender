// SPDX-License-Identifier: UNLICENSED
pragma solidity >=0.8.0;

import "script/BaseScript.sol";

import {Script, console2} from "forge-std/Script.sol";

import {ERC20Mock} from "test/Mocks/ERC20Mock.sol";

contract ProductionDeploymentScript is BaseScript {
    function run() public {
        run(vm.envUint("CHAIN"));
    }

    function run(uint256 chain) public {
        _loadEnv("production", chain);
        _deployWrappedAssets();
        _deployAggregator();
    }
}
