// SPDX-License-Identifier: UNLICENSED
pragma solidity >=0.8.0;

import "script/BaseScript.sol";
import {GnosisTest} from "test/Helpers/GnosisTest.sol";

import {Script, console2} from "forge-std/Script.sol";
import {ERC20Mock} from "test/Mocks/ERC20Mock.sol";
import {UpgradeableBeacon} from "openzeppelin-contracts/proxy/beacon/UpgradeableBeacon.sol";

import {Create2} from "openzeppelin-contracts/utils/Create2.sol";
import {BeaconProxy} from "openzeppelin-contracts/proxy/beacon/BeaconProxy.sol";

contract UpgradeScript is BaseScript {
    function run() public {
        string memory name = "Universal Wrapped ETH";
        string memory symbol = "uETH";
        run(vm.envString("ENVIRONMENT"), 8453, name, symbol);
    }

    function run(string memory env, string memory name, string memory symbol) public {
        if (bytes(env).length == 0) {
            env = vm.envString("ENVIRONMENT");
        }

        _loadChains(env);

        uint256 numChains = supportedChains.length;
        for (uint256 i; i < numChains; ++i) {
            _deployAssetOnChain(env, supportedChains[i], name, symbol);
        }
    }

    function run(string memory env, uint256 chain, string memory name, string memory symbol) public {
        if (bytes(env).length == 0) {
            env = vm.envString("ENVIRONMENT");
        }

        _deployAssetOnChain(env, chain, name, symbol);
    }

    function _deployAssetOnChain(string memory env, uint256 chain, string memory name, string memory symbol) internal {
        _loadEnv(env, chain);

        WrappedAsset.Operator[] memory operators = _getOperators(symbol);
        uint256[] memory chainsWhitelist = _getChains();

        address newAsset;
        if (keccak256(abi.encodePacked(env)) == keccak256(abi.encodePacked("staging"))) {
            vm.broadcast(vm.envUint("MULTISIG_KEY"));
            newAsset = _deployAsset(name, symbol, operators, chainsWhitelist);
            vm.stopBroadcast();
        } else if (keccak256(abi.encodePacked(env)) == keccak256(abi.encodePacked("production"))) {
            bytes memory initCode = abi.encodePacked(
                type(BeaconProxy).creationCode,
                abi.encode(
                    address(factory.beacon()),
                    abi.encodeWithSelector(
                        WrappedAsset.initialize.selector, name, symbol, multisig, operators, chainsWhitelist
                    )
                )
            );
            console2.logBytes(initCode);
            bytes32 bytecodeHash = keccak256(initCode);
            bytes32 salt = keccak256(abi.encodePacked(name, symbol));
            newAsset = Create2.computeAddress(salt, bytecodeHash, address(factory));

            assertEq(factory.owner(), multisig, "Factory owner is not multisig");

            GnosisTest gnosis;
            gnosis = new GnosisTest(multisig);
            gnosis.enableSimulation();

            bytes memory data = abi.encodeWithSelector(
                factory.deployBeaconProxy.selector, name, symbol, multisig, operators, chainsWhitelist
            );

            gnosis.executeData(address(factory), uint8(0), data);

            //vm.assertNotEq(newAsset.code.length, 0, "Asset not deployed");

            console2.log("Multisig execution data:");
            console2.logBytes(data);
        }

        //console2.log("New asset address: ", newAsset);
    }
}
