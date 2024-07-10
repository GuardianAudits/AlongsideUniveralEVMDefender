// SPDX-License-Identifier: UNLICENSED
pragma solidity >=0.8.0;

import "script/BaseScript.sol";

import {Script, console2} from "forge-std/Script.sol";

import {ERC20Mock} from "test/Mocks/ERC20Mock.sol";

contract StagingDeploymentScript is BaseScript {
    function run() public {
        run(vm.envUint("CHAIN"));
    }

    function run(uint256 chain) public {
        // DEPLOY
        _loadEnv("staging", chain);
        _deployWrappedAssets();
        _deployAggregator();

        // MOCK
        _mockSetup();
    }

    function _mockSetup() internal returns (address) {
        vm.broadcast(deployerKey);
        ERC20Mock usdcMock = new ERC20Mock{salt: deploySalt}("USD Coin", "USDC", 6);
        console2.log("Mock USDC: ", address(usdcMock));
        return address(usdcMock);
    }
}
