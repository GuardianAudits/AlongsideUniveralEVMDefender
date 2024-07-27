// SPDX-License-Identifier: UNLICENSED
pragma solidity >=0.8.0;

import "script/BaseScript.sol";
import {GnosisTest, GnosisTransaction} from "test/Helpers/GnosisTest.sol";

import {Script, console2} from "forge-std/Script.sol";
import {ERC20Mock} from "test/Mocks/ERC20Mock.sol";
import {UpgradeableBeacon} from "openzeppelin-contracts/proxy/beacon/UpgradeableBeacon.sol";

contract UpdateMintLimitsScript is BaseScript {
    GnosisTransaction[] public transactions;

    function run() public {
        run(vm.envString("ENVIRONMENT"));
    }

    function run(string memory env) public {
        console2.log("Updating mint limits for %s", env);

        if (bytes(env).length == 0) {
            env = vm.envString("ENVIRONMENT");
        }

        _loadChains(env);

        uint256 numChains = supportedChains.length;
        for (uint256 i; i < numChains; ++i) {
            _loadChains(env);
            console2.log("Updating chain %s", supportedChains[i]);
            _updateChain(env, supportedChains[i]);
        }
    }

    function run(string memory env, uint256 chain) public {
        console2.log("Updating mint limits for %s", env);

        if (bytes(env).length == 0) {
            env = vm.envString("ENVIRONMENT");
        }

        _updateChain(env, chain);
    }

    function _updateChain(string memory env, uint256 chainId) internal {
        delete transactions;

        console2.log("Checking mint limits for chain %s", chainId);
        console2.log("Updating mint limits for %s on chain %s", env, chainId);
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

                uint256 numActors = actors.length;
                for (uint256 j; j < numActors; ++j) {
                    uint256 currentLimit = uAsset.mintLimit(actors[j]);
                    uint256 newLimit = limits[actors[j]][keccak256(abi.encodePacked(asset.symbol))];

                    if (currentLimit != newLimit) {
                        vm.broadcast(vm.envUint("MULTISIG_KEY"));
                        uAsset.setMintLimit(actors[j], newLimit);
                    }
                }
            } else if (keccak256(abi.encodePacked(env)) == keccak256(abi.encodePacked("production"))) {
                WrappedAsset uAsset = WrappedAsset(asset.production);

                uint256 numActors = actors.length;
                for (uint256 j; j < numActors; ++j) {
                    uint256 currentLimit = uAsset.mintLimit(actors[j]);
                    uint256 newLimit = limits[actors[j]][keccak256(abi.encodePacked(asset.symbol))];

                    if (currentLimit != newLimit) {
                        console2.log("Changing actor %s limit for %s to %s", actors[j], asset.symbol, newLimit);

                        transactions.push(
                            GnosisTransaction({
                                to: address(uAsset),
                                data: abi.encodeWithSelector(uAsset.setMintLimit.selector, actors[j], newLimit)
                            })
                        );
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
                        console2.log("No limits to update");
                    }
                }
            }
        }

        _assertLimits();
    }
}
