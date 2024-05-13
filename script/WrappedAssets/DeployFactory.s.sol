// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.0;

import "script/BaseScript.sol";

import {WrappedAsset} from "src/WrappedAssets/WrappedAsset.sol";
import {WrapFactory} from "src/WrappedAssets/WrapFactory.sol";

contract DeployFactoryScript is BaseScript {
    function run(address multisig) public returns (address factoryAddr, address beacon) {
        vm.startBroadcast(deployerKey);

        WrappedAsset implementation = new WrappedAsset();
        WrapFactory factory = new WrapFactory(address(implementation), multisig);

        vm.stopBroadcast();

        factoryAddr = address(factory);
        beacon = address(factory.beacon());

        console2.log("Wrap Factory: ", address(factory));
        console2.log("Upgradeable Beacon: ", beacon);
    }
}
