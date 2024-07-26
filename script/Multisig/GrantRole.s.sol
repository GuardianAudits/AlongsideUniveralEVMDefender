// SPDX-License-Identifier: UNLICENSED
pragma solidity >=0.8.0;

import "script/BaseScript.sol";
import "safe-tools/SafeTestTools.sol";

import {Script, console2} from "forge-std/Script.sol";
import {ERC20Mock} from "test/Mocks/ERC20Mock.sol";
import {UpgradeableBeacon} from "openzeppelin-contracts/proxy/beacon/UpgradeableBeacon.sol";

contract UpdateMintLimitsScript is BaseScript, SafeTestTools {
    using SafeTestLib for SafeInstance;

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
            console2.log("Updating chain %s", supportedChains[i]);
            _updateChain(env, supportedChains[i]);
        }
    }

    function _updateChain(string memory env, uint256 chainId) internal {
        _loadEnv(env, chainId);

        uint256 numAssets = assets.length;
        for (uint256 i; i < numAssets; ++i) {
            Asset memory asset = assets[i];

            if (keccak256(abi.encodePacked(env)) == keccak256(abi.encodePacked("staging"))) {
                uint256 numActors = actors.length;
                for (uint256 j; j < numActors; ++j) {
                    WrappedAsset uAsset = WrappedAsset(asset.staging);

                    uint256 currentLimit = uAsset.mintLimit(actors[j]);
                    uint256 newLimit = limits[actors[j]][keccak256(abi.encodePacked(asset.symbol))];

                    if (currentLimit != newLimit) {
                        vm.broadcast(vm.envUint("MULTISIG_KEY"));
                        uAsset.setMintLimit(actors[j], newLimit);
                    }
                }
            } else if (keccak256(abi.encodePacked(env)) == keccak256(abi.encodePacked("production"))) {
                SafeInstance memory safeInstance = _attachToSafe(multisig);

                uint256 numActors = actors.length;
                for (uint256 j; j < numActors; ++j) {
                    WrappedAsset uAsset = WrappedAsset(asset.production);

                    uint256 currentLimit = uAsset.mintLimit(actors[j]);
                    uint256 newLimit = limits[actors[j]][keccak256(abi.encodePacked(asset.symbol))];

                    if (currentLimit != newLimit) {
                        console2.log("Changing limit for %s on %s", asset.symbol, chainId);

                        vm.broadcast(deployerKey);
                        safeInstance.execTransaction({
                            to: address(uAsset),
                            value: 0,
                            data: abi.encodeWithSelector(uAsset.setMintLimit.selector, actors[j], newLimit)
                        });
                    }
                }
            }
        }
    }
}
