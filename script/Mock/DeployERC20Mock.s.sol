// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.0;

import "script/BaseScript.sol";

import {ERC20Mock} from "test/Mocks/ERC20Mock.sol";

contract DeployERC20Mock is BaseScript {
    function run(string memory name, string memory symbol, uint8 decimals) public returns (address) {
        vm.startBroadcast(deployerKey);

        ERC20Mock mock = new ERC20Mock{salt: keccak256(abi.encodePacked("Universal USDC Mock"))}(name, symbol, decimals);

        vm.stopBroadcast();

        console2.log(name, ": ", address(mock));
        return address(mock);
    }
}
