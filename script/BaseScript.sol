// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.0;

import {Script, console2} from "forge-std/Script.sol";

abstract contract BaseScript is Script {
    uint256 internal deployerKey;
    uint256 internal multisigKey;

    constructor() {
        string memory env = vm.envString("ENVIRONMENT");
        if (keccak256(abi.encodePacked(env)) == keccak256(abi.encodePacked("DEV"))) {
            deployerKey = vm.envUint("DEV_DEPLOYER_KEY");
            multisigKey = vm.envUint("DEV_MULTISIG_KEY");
        } else {
            revert("Unsupported");
        }
    }
}
