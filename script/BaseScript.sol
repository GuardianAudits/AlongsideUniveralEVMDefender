// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.0;

import {Script, console2} from "forge-std/Script.sol";
import "./Config.sol";

abstract contract BaseScript is Script {
    bytes32 private constant DEV_ENV = keccak256(abi.encodePacked("DEV"));
    bytes32 private constant STAGING_ENV = keccak256(abi.encodePacked("STAGING"));

    uint256 internal deployerKey;
    uint256 internal multisigKey;

    uint256 public baseFork;
    uint256 public arbitrumFork;
    uint256[] public chains;

    bytes32 public deploySalt;

    constructor() {
        bytes32 env = keccak256(abi.encodePacked(vm.envString("ENVIRONMENT")));
        deploySalt = keccak256(abi.encodePacked(vm.envString("DEPLOY_SALT")));
        if (env == DEV_ENV) {
            deployerKey = vm.envUint("DEV_DEPLOYER_KEY");
            multisigKey = vm.envUint("DEV_MULTISIG_KEY");

            baseFork = vm.createFork(vm.envString("DEV_RPC_BASE"));
            arbitrumFork = vm.createFork(vm.envString("DEV_RPC_ARBITRUM"));
        } else if (env == STAGING_ENV) {
            deployerKey = vm.envUint("STAGING_DEPLOYER_KEY");
            multisigKey = vm.envUint("STAGING_MULTISIG_KEY");
            
            baseFork = vm.createFork(vm.envString("STAGING_RPC_BASE"));
            arbitrumFork = vm.createFork(vm.envString("STAGING_RPC_ARBITRUM"));
        } else {
            revert("Unsupported");
        }
    }
}
