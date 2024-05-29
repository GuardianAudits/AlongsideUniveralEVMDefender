// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.0;

import {Script, console2} from "forge-std/Script.sol";
import "./Config.sol";

abstract contract BaseScript is Script {
    uint256 internal deployerKey;
    uint256 internal multisigKey;

    address public multisig;
    address public deployer;
    address public minter;
    address public witness;
    address public burner;

    uint256 public baseFork;
    uint256 public arbitrumFork;

    constructor() {
        string memory env = vm.envString("ENVIRONMENT");
        if (keccak256(abi.encodePacked(env)) == keccak256(abi.encodePacked("DEV"))) {
            deployerKey = DEV_DEPLOYER_KEY;
            multisigKey = DEV_MULTISIG_KEY;

            multisig = DEV_MULTISIG;
            deployer = DEV_DEPLOYER;
            minter = DEV_MINTER;
            burner = DEV_BURNER;
            witness = DEV_WITNESS;

            baseFork = vm.createFork(vm.envString("DEV_RPC_BASE"));
            arbitrumFork = vm.createFork(vm.envString("DEV_RPC_ARBITRUM"));
        } else if (keccak256(abi.encodePacked(env)) == keccak256(abi.encodePacked("STAGING"))) {
            deployerKey = vm.envUint("STAGING_DEPLOYER_KEY");
            multisigKey = vm.envUint("STAGING_MULTISIG_KEY");

            multisig = vm.addr(multisigKey);
            deployer = vm.addr(deployerKey);
            minter = DEV_MINTER;
            burner = DEV_BURNER;
            witness = DEV_WITNESS;

            baseFork = vm.createFork(vm.envString("STAGING_RPC_BASE"));
            arbitrumFork = vm.createFork(vm.envString("STAGING_RPC_ARBITRUM"));
        } else {
            revert("Unsupported");
        }
    }
}
