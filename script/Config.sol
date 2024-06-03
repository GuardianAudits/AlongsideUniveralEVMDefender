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

address constant DEV_DEPLOYER = 0x72574e97F0c0052180F1A3e062e962B0FC74E3EA;
uint256 constant DEV_DEPLOYER_KEY = 0x5427c04536e73bc1faf390ead5853ceeeb9664b4a14040d5e7e30fd60edbab6d;
address constant DEV_MULTISIG = 0xCff845E47CB55Bd611cC4517a80e9CB571aDc5b0;
uint256 constant DEV_MULTISIG_KEY = 0x2553ae3adacba476c6cdb44a08a22b076ec53b3b5487fe29626918151e2cb5d1;
address constant DEV_MINTER = 0x1e95aCCf28e32090D7CD2501362E1E5b7Fb6F577;
uint256 constant DEV_MINTER_KEY = 0x49ae9d5750ee8551a67587949012b47f1191c659dc09be629d0e4592b3262226;
address constant DEV_BURNER = 0x1e95aCCf28e32090D7CD2501362E1E5b7Fb6F577;
uint256 constant DEV_BURNER_KEY = 0x49ae9d5750ee8551a67587949012b47f1191c659dc09be629d0e4592b3262226;
address constant DEV_WITNESS = 0x701fbB21fBdc05F0651a8eBaE3C384172BA7ECe2;
uint256 constant DEV_WITNESS_KEY = 0x0ea3845d5b208dea774e161c6abab0e7de4c2a124f320e630d9ec5447cc52e21;

address constant DEV_USDC_WHALE_BASE = 0xee81B5Afc73Cf528778E0ED98622e434E5eFADb4;
address constant DEV_USDC_WHALE_ARBITRUM = 0xB38e8c17e38363aF6EbdCb3dAE12e0243582891D;

/*
####################################################################
##                           STAGING                              ##
####################################################################
*/

address constant STAGING_MINTER = 0xF3B29c86F584FCdBbb008CFD0F9D57D24e57E863;
address constant STAGING_BURNER = 0xF3B29c86F584FCdBbb008CFD0F9D57D24e57E863;
address constant STAGING_WITNESS = 0x3E1d6223614beB882144509E451c64605bc7c8D4;

address constant USDC_ARBITRUM_TESTNET = 0xe40798620b12A6d42808310913552cc7a58eCa09;
address constant USDC_BASE_TESTNET = 0x6d70F562d8651E8B598A5726aBDE77bf51681FdA;

/*
####################################################################
##                           PROD                              ##
####################################################################
*/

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
        assets.push(_buildAsset("Bitcoin (Universal)", "uBTC"));
        assets.push(_buildAsset("Solana (Universal)", "uSOL"));
        assets.push(_buildAsset("XRP (Universal)", "uXRP"));
        assets.push(_buildAsset("Dogecoin (Universal)", "uDOGE"));
        assets.push(_buildAsset("Polkadot (Universal)", "uDOT"));
        assets.push(_buildAsset("NEAR (Universal)", "uNEAR"));
        assets.push(_buildAsset("Litecoin (Universal)", "uLTC"));
        assets.push(_buildAsset("Cardano (Universal)", "uADA"));
        assets.push(_buildAsset("Bitcoin Cash (Universal)", "uBCH"));
        assets.push(_buildAsset("Algorand (Universal)", "uALGO"));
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
        bytes memory data = abi.encodeWithSignature("initialize(string,string,address)", name, symbol, multisig);
        bytes memory args = abi.encode(beacon, data);
        bytes32 initCodeHash = keccak256(abi.encodePacked(vm.getCode("BeaconProxy.sol:BeaconProxy"), args));

        return vm.computeCreate2Address(salt, initCodeHash, factory);
    }
}
