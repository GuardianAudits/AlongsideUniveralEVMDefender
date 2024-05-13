// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.0;

import {Script} from "forge-std/Script.sol";
import {BeaconProxy} from "openzeppelin-contracts/proxy/beacon/BeaconProxy.sol";

struct Asset {
    string name;
    string symbol;
    address deployedAddress;
}

/*
####################################################################
##                              DEV                               ##
####################################################################
*/

address constant DEV_MINTER = 0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266;
address constant DEV_BURNER = 0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266;

contract AssetsHelper is Script {
    Asset[] public assets;
    address public factory;
    address public beacon;
    address public multisig;

    constructor(address _factory, address _beacon, address _multisig) {
        factory = _factory;
        beacon = _beacon;
        multisig = _multisig;
        assets.push(_buildAsset("Universal Wrapped SOL", "uSOL"));
        assets.push(_buildAsset("Universal Wrapped DOGE", "uDOGE"));
    }

    function getAssets() external view returns (Asset[] memory) {
        return assets;
    }

    function _buildAsset(string memory name, string memory symbol) internal view returns (Asset memory) {
        return Asset({name: name, symbol: symbol, deployedAddress: _precomputeAddress(name, symbol)});
    }

    function _precomputeAddress(string memory name, string memory symbol) internal view returns (address) {
        bytes32 salt = keccak256(abi.encodePacked(name, symbol));
        bytes memory data = abi.encodeWithSignature("initialize(string,string,address)", name, symbol, multisig);
        bytes memory args = abi.encode(beacon, data);
        bytes32 initCodeHash = keccak256(abi.encodePacked(vm.getCode("BeaconProxy.sol:BeaconProxy"), args));

        return vm.computeCreate2Address(salt, initCodeHash, factory);
    }
}
