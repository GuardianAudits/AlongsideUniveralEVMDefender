// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.13;

import {Script, console2} from "forge-std/Script.sol";

import {WrapFactory} from "src/WrappedAssets/WrapFactory.sol";

contract DeployWrapperScript is Script {
    function setUp() public {}

    function run() public {
        WrapFactory factory = WrapFactory(vm.envAddress("FACTORY_ADDRESS"));

        string memory name = "Alongside Wrapped Asset";
        string memory symbol = "WA";
        bytes32 salt = keccak256(abi.encodePacked(name, symbol));

        vm.broadcast();

        address wrappedAsset = factory.deployBeaconProxy(name, symbol, salt);

        vm.stopBroadcast();

        console2.log("Wrapped Asset Address: ", wrappedAsset);
    }
}
