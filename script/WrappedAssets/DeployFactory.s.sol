// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.0;

import "script/BaseScript.sol";

import {WrappedAsset} from "src/WrappedAssets/WrappedAsset.sol";
import {WrapFactory} from "src/WrappedAssets/WrapFactory.sol";

contract DeployFactoryScript is BaseScript {
    function run(address multisig) public returns (address factoryAddr, address beacon) {
        bytes32 implSalt = keccak256(abi.encodePacked("Universal Wrapped Asset Implementation", deploySalt));
        bytes32 factorySalt = keccak256(abi.encodePacked("Universal Staging WrapFactory", deploySalt));

        vm.startBroadcast(deployerKey);

        WrappedAsset implementation = new WrappedAsset{salt: implSalt}();
        WrapFactory factory = new WrapFactory{salt: factorySalt}(address(implementation), multisig);

        vm.stopBroadcast();

        factoryAddr = address(factory);
        beacon = address(factory.beacon());

        console2.log("Wrap Factory: ", address(factory));
        console2.log("Upgradeable Beacon: ", beacon);
    }
}
