// SPDX-License-Identifier: UNLICENSED
pragma solidity >=0.8.0;

import "script/BaseScript.sol";

import {Script, console2} from "forge-std/Script.sol";

import {ERC20Mock} from "test/Mocks/ERC20Mock.sol";

contract StagingDeploymentScript is BaseScript {
    address public deployer;

    function run(uint256 chain) public {
        _loadStagingEnv(chain);

        deployer = vm.addr(privateKey);

        _deployChain();
    }

    function _deployChain() internal {
        _deployWrappedAssets();

        _deployAggregator();

        vm.broadcast(privateKey);
        ERC20Mock usdcMock = new ERC20Mock{salt: deploySalt}("USD Coin", "USDC", 6);

        console2.log("Mock USDC: ", address(usdcMock));
    }
}
