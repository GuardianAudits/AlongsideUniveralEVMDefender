// SPDX-License-Identifier: UNLICENSED
pragma solidity >=0.8.0;

import "script/BaseScript.sol";
import {GnosisTest} from "test/Helpers/GnosisTest.sol";

import {Script, console2} from "forge-std/Script.sol";
import {ERC20Mock} from "test/Mocks/ERC20Mock.sol";
import {UpgradeableBeacon} from "openzeppelin-contracts/proxy/beacon/UpgradeableBeacon.sol";

contract UpgradeScript is BaseScript {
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
            _upgradeChain(env, supportedChains[i]);
        }
    }

    function run(string memory env, uint256 chain) public {
        if (bytes(env).length == 0) {
            env = vm.envString("ENVIRONMENT");
        }

        _upgradeChain(env, chain);
    }

    function _upgradeChain(string memory env, uint256 chainId) internal {
        _loadEnv(env, chainId);

        WrappedAsset newImpl;
        if (keccak256(abi.encodePacked(env)) == keccak256(abi.encodePacked("staging"))) {
            vm.startBroadcast(vm.envUint("MULTISIG_KEY"));
            newImpl = new WrappedAsset{salt: deploySalt}();
            beacon.upgradeTo(address(newImpl));
            vm.stopBroadcast();
        } else if (keccak256(abi.encodePacked(env)) == keccak256(abi.encodePacked("production"))) {
            GnosisTest gnosis;
            gnosis = new GnosisTest(multisig);
            gnosis.enableSimulation();

            vm.broadcast(deployerKey);
            newImpl = new WrappedAsset{salt: deploySalt}();

            bytes memory data = abi.encodeWithSelector(beacon.upgradeTo.selector, address(newImpl));

            gnosis.executeData(address(beacon), uint8(0), data);

            console2.log("Multisig execution data:");
            console2.logBytes(data);
        }

        console2.log("New implementation address: ", address(newImpl));

        assertEq(beacon.implementation(), address(newImpl), "Beacon not upgraded");
    }
}
