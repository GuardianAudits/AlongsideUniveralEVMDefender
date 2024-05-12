// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.13;

import {Script, console2} from "forge-std/Script.sol";

import {WrappedAsset} from "src/WrappedAssets/WrappedAsset.sol";
import {WrapFactory} from "src/WrappedAssets/WrapFactory.sol";

contract DeploymentScript is Script {
    function setUp() public {}

    function run() public {
        address multisig = vm.envAddress("MULTISIG_ADDRESS");

        vm.startBroadcast();

        WrappedAsset implementation = new WrappedAsset();
        WrapFactory factory = new WrapFactory(address(implementation), multisig);

        vm.stopBroadcast();

        address beacon = address(factory.beacon());

        console2.log("Wrap Factory: ", address(factory));
        console2.log("Upgradeable Beacon: ", beacon);
    }
}
