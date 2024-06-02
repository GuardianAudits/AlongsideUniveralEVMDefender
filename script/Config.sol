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

address constant DEV_MINTER = 0x1e95aCCf28e32090D7CD2501362E1E5b7Fb6F577;
uint256 constant DEV_MINTER_KEY = 0x49ae9d5750ee8551a67587949012b47f1191c659dc09be629d0e4592b3262226;
address constant DEV_BURNER = 0x1e95aCCf28e32090D7CD2501362E1E5b7Fb6F577;
uint256 constant DEV_BURNER_KEY = 0x49ae9d5750ee8551a67587949012b47f1191c659dc09be629d0e4592b3262226;
address constant DEV_WITNESS = 0x701fbB21fBdc05F0651a8eBaE3C384172BA7ECe2;
uint256 constant DEV_WITNESS_KEY = 0x0ea3845d5b208dea774e161c6abab0e7de4c2a124f320e630d9ec5447cc52e21;

address constant USDC_ARBITRUM = 0xaf88d065e77c8cC2239327C5EDb3A432268e5831;
address constant USDC_BASE = 0x833589fCD6eDb6E08f4c7C32D4f71b54bdA02913;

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

    function _buildAsset(
        string memory name,
        string memory symbol
    ) internal view returns (Asset memory) {
        return
            Asset({
                name: name,
                symbol: symbol,
                deployedAddress: _precomputeAssetAddress(name, symbol)
            });
    }

    function _precomputeAssetAddress(
        string memory name,
        string memory symbol
    ) internal view returns (address) {
        bytes32 salt = keccak256(abi.encodePacked(name, symbol));
        bytes memory data = abi.encodeWithSignature(
            "initialize(string,string,address)",
            name,
            symbol,
            multisig
        );
        bytes memory args = abi.encode(beacon, data);
        bytes32 initCodeHash = keccak256(
            abi.encodePacked(vm.getCode("BeaconProxy.sol:BeaconProxy"), args)
        );

        return vm.computeCreate2Address(salt, initCodeHash, factory);
    }
}
