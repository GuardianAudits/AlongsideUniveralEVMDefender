// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.0;

import {Script, console2} from "forge-std/Script.sol";
import "./Config.sol";

abstract contract BaseScript is Script {
    bytes32 private constant DEV_ENV = keccak256(abi.encodePacked("DEV"));
    bytes32 private constant STAGING_ENV =
        keccak256(abi.encodePacked("STAGING"));

    uint256 internal deployerKey;
    uint256 internal multisigKey;

    uint256 public baseFork;
    uint256 public arbitrumFork;
    uint256 public avalancheFork;
    uint256 public polygonFork;
    uint256[] public chains;
    uint256[] public chainIds;

    bytes32 public deploySalt;

    constructor() {
        bytes32 env = keccak256(abi.encodePacked(vm.envString("ENVIRONMENT")));
        if (env == DEV_ENV) {
            deployerKey = vm.envUint("DEV_DEPLOYER_KEY");
            multisigKey = vm.envUint("DEV_MULTISIG_KEY");

            arbitrumFork = vm.createFork(vm.envString("DEV_RPC_ARBITRUM"));
            baseFork = vm.createFork(vm.envString("DEV_RPC_BASE"));
            avalancheFork = vm.createFork(vm.envString("DEV_RPC_AVALANCHE"));
            polygonFork = vm.createFork(vm.envString("DEV_RPC_POLYGON"));
            chainIds.push(4216142);
            chainIds.push(845321);
            chainIds.push(431133);
            chainIds.push(800011);
            deploySalt = keccak256(
                abi.encodePacked(vm.envString("DEV_DEPLOY_SALT"))
            );
        } else if (env == STAGING_ENV) {
            deployerKey = vm.envUint("STAGING_DEPLOYER_KEY");
            multisigKey = vm.envUint("STAGING_MULTISIG_KEY");

            arbitrumFork = vm.createFork(vm.envString("STAGING_RPC_ARBITRUM"));
            baseFork = vm.createFork(vm.envString("STAGING_RPC_BASE"));
            avalancheFork = vm.createFork(
                vm.envString("STAGING_RPC_AVALANCHE")
            );
            polygonFork = vm.createFork(vm.envString("STAGING_RPC_POLYGON"));
            deploySalt = keccak256(
                abi.encodePacked(vm.envString("STAGING_DEPLOY_SALT"))
            );

            chainIds.push(421614);
            chainIds.push(84532);
            chainIds.push(43113);
            chainIds.push(80002);
        } else {
            revert("Unsupported");
        }

        chains.push(arbitrumFork);
        chains.push(baseFork);
        chains.push(avalancheFork);
        chains.push(polygonFork);
    }
}
