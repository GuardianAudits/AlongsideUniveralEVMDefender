// SPDX-License-Identifier: UNLICENSED
pragma solidity >=0.8.0;

import "script/BaseScript.sol";
import {GnosisTest, GnosisTransaction} from "test/Helpers/GnosisTest.sol";

import {Script, console2} from "forge-std/Script.sol";
import {ERC20Mock} from "test/Mocks/ERC20Mock.sol";
import {UpgradeableBeacon} from "openzeppelin-contracts/proxy/beacon/UpgradeableBeacon.sol";

contract GrantRoleScript is BaseScript {
    GnosisTransaction[] public transactions;

    function run() public {
        run(vm.envString("ENVIRONMENT"));
    }

    function run(string memory env) public {
        if (bytes(env).length == 0) {
            env = vm.envString("ENVIRONMENT");
        }

        _loadChains(env);

        uint256 numChains = supportedChains.length;
        for (uint256 i; i < numChains; ++i) {
            _loadChains(env);
            console2.log("Updating chain %s", supportedChains[i]);
            _updateChainRoles(env, supportedChains[i]);
        }
    }

    function run(string memory env, uint256 chain) public {
        console2.log("Updating mint limits for %s", env);

        if (bytes(env).length == 0) {
            env = vm.envString("ENVIRONMENT");
        }

        _updateChainRoles(env, chain);
    }

    function _updateChainRoles(string memory env, uint256 chainId) internal {
        delete transactions;

        console2.log("Checking roles for chain %s", chainId);
        _loadEnv(env, chainId);

        GnosisTest gnosis;
        if (keccak256(abi.encodePacked(env)) == keccak256(abi.encodePacked("production"))) {
            gnosis = new GnosisTest(multisig);
            gnosis.enableSimulation();
        }

        uint256 numAssets = assets.length;
        for (uint256 i; i < numAssets; ++i) {
            Asset memory asset = assets[i];

            if (keccak256(abi.encodePacked(env)) == keccak256(abi.encodePacked("staging"))) {
                WrappedAsset uAsset = WrappedAsset(asset.staging);

                console2.logBytes32(uAsset.EXECUTOR_ROLE());

                uint256 numActors = actors.length;
                for (uint256 j; j < numActors; ++j) {
                    uint256 numRoles = roles[actors[j]].length;
                    for (uint256 k; k < numRoles; ++k) {
                        if (!uAsset.hasRole(roles[actors[j]][k], actors[j])) {
                            console2.log(
                                "Granting role %s to actor %s on %s",
                                vm.toString(roles[actors[j]][k]),
                                actors[j],
                                asset.symbol
                            );

                            vm.broadcast(vm.envUint("MULTISIG_KEY"));
                            uAsset.grantRole(roles[actors[j]][k], actors[j]);
                        }
                    }
                }
            } else if (keccak256(abi.encodePacked(env)) == keccak256(abi.encodePacked("production"))) {
                WrappedAsset uAsset = WrappedAsset(asset.production);

                uint256 numActors = actors.length;
                for (uint256 j; j < numActors; ++j) {
                    uint256 numRoles = roles[actors[j]].length;
                    for (uint256 k; k < numRoles; ++k) {
                        if (!uAsset.hasRole(roles[actors[j]][k], actors[j])) {
                            console2.log(
                                "Granting role %s to actor %s on %s",
                                vm.toString(roles[actors[j]][k]),
                                actors[j],
                                asset.symbol
                            );

                            transactions.push(
                                GnosisTransaction({
                                    to: address(uAsset),
                                    data: abi.encodeWithSelector(uAsset.grantRole.selector, roles[actors[j]][k], actors[j])
                                })
                            );
                        }
                    }
                }

                uint256 numTransactions = transactions.length;
                GnosisTransaction[] memory batch = new GnosisTransaction[](numTransactions);
                for (uint256 j; j < numTransactions; ++j) {
                    batch[j] = transactions[j];
                }

                bytes memory batchExecutionData = gnosis.getBatchExecutionData(batch);
                gnosis.executeBatchData(batchExecutionData);

                if (i == numAssets - 1) {
                    if (transactions.length != 0) {
                        console2.log("Batch execution data:");
                        console2.logBytes(batchExecutionData);
                    } else {
                        console2.log("No roles to grant");
                    }
                }
            }
        }

        _assertRoles();
    }
}
