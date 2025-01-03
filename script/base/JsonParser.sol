// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.0;

import {Script, stdJson, console} from "forge-std/Script.sol";

import {Actor, Merchant, Asset, UniversalChain, Environment, ExternalContracts, FeedType, UniversalContracts, TypesLibrary} from "./Types.sol";

contract JsonParser is Script {
    using stdJson for string;
    using TypesLibrary for UniversalChain;
    using TypesLibrary for Environment;

    string constant FILE_PATH = "script/Universal.json";

    Asset[] private _assets;
    Actor[] private _actors;
    Merchant[] private _merchants;

    function _baseKey(Environment environment) internal pure returns (string memory) {
        return string(abi.encodePacked(".", environment.toString()));
    }

    function _readUniversalContracts(Environment environment) internal view returns (UniversalContracts memory contracts) {
        string memory json = vm.readFile(FILE_PATH);
        string memory baseKey = string(abi.encodePacked(_baseKey(environment), ".universal_contracts."));

        contracts = UniversalContracts({
            factory: json.readAddress(string(abi.encodePacked(baseKey, "factory"))),
            beacon: json.readAddress(string(abi.encodePacked(baseKey, "beacon"))),
            reactor: json.readAddress(string(abi.encodePacked(baseKey, "reactor"))),
            quoter: json.readAddress(string(abi.encodePacked(baseKey, "quoter"))),
            oracle: json.readAddress(string(abi.encodePacked(baseKey, "oracle"))),
            merchantController: json.readAddress(string(abi.encodePacked(baseKey, "merchant_controller")))
        });
    }

    function _readExternalContracts(Environment environment, UniversalChain chain) internal view returns (ExternalContracts memory contracts) {
        string memory json = vm.readFile(FILE_PATH);
        string memory baseKey = string(abi.encodePacked(_baseKey(environment), ".", chain.toString(), ".external_contracts."));

        contracts = ExternalContracts({
            usdc: json.readAddress(string(abi.encodePacked(baseKey, "usdc"))),
            socket: json.readAddress(string(abi.encodePacked(baseKey, "socket"))),
            sequencerUpTimeFeed: _readAddressIfExists(json, string(abi.encodePacked(baseKey, "sequencer_uptime_feed")))
        });

        return contracts;
    }

    function _readUsdcs(Environment environment, UniversalChain[] memory chains) internal view returns (address[] memory usdcs) {
        string memory json = vm.readFile(FILE_PATH);
        usdcs = new address[](chains.length);

        for (uint256 i; i < chains.length; ++i) {
            UniversalChain chain = chains[i];
            string memory key = string(abi.encodePacked(_baseKey(environment), ".", chain.toString(), ".external_contracts.usdc"));
            usdcs[i] = json.readAddress(key);
        }
    }

    function _readAssets(Environment environment, UniversalChain chain) internal returns (Asset[] memory assets) {
        string memory json = vm.readFile(FILE_PATH);
        string memory baseKey = string(abi.encodePacked(_baseKey(environment), ".assets."));

        for (uint256 i; true; ++i) {
            string memory key = string(abi.encodePacked(baseKey, "[", vm.toString(i), "]"));
            if (!vm.keyExistsJson(json, key)) break;

            _assets.push(_readAsset(chain, json, key));
        }

        assets = _storageToMemory(_assets);
    }

    function _readAsset(UniversalChain chain, string memory json, string memory key) internal pure returns (Asset memory asset) {
        asset.name = json.readString(string(abi.encodePacked(key, ".name")));
        asset.symbol = json.readString(string(abi.encodePacked(key, ".symbol")));
        asset.assetAddr = json.readAddress(string(abi.encodePacked(key, ".address")));

        string memory oracleKey = string(abi.encodePacked(key, ".oracle.", chain.toString()));
        if (keccak256(abi.encodePacked(json.readString(oracleKey))) == keccak256(abi.encodePacked("manual"))) {
            asset.feedType = FeedType.Manual;
            asset.feed = bytes31(uint248(uint256(json.readUint(string(abi.encodePacked(key, ".feed.", chain.toString()))))));
        } else if (
            keccak256(abi.encodePacked(json.readString(oracleKey))) == keccak256(abi.encodePacked("chainlink"))
        ) {
            asset.feedType = FeedType.Chainlink;
            asset.feed = bytes31(bytes20(json.readAddress(string(abi.encodePacked(key, ".feed.", chain.toString())))));
        } else {
            revert("Invalid oracle type");
        }
    }

    function _readActors(Environment environment, UniversalChain chain) internal returns (Actor[] memory actors, address multisig) {
        string memory json = vm.readFile(FILE_PATH);

        for (uint256 i; true; ++i) {
            string memory key =
                string(abi.encodePacked(_baseKey(environment), ".", chain.toString(), ".actors[", vm.toString(i), "]"));
            if (!vm.keyExistsJson(json, key)) break;

            Actor memory actor = Actor({
                name: json.readString(string(abi.encodePacked(key, ".name"))),
                account: json.readAddress(string(abi.encodePacked(key, ".address"))),
                roles: json.readBytes32Array(string(abi.encodePacked(key, ".roles"))),
                limit: 0
            });

            string memory limitKey = string(abi.encodePacked(key, ".limit"));
            if (vm.keyExistsJson(json, limitKey)) {
                actor.limit = json.readUint(limitKey);
            }

            uint256 length = actor.roles.length;
            for (uint256 j; j < length; ++j) {
                if (actor.roles[j] == 0x0000000000000000000000000000000000000000000000000000000000000000) {
                    multisig = actor.account;
                    continue;
                }
            }
            if(actor.account != multisig) {
                _actors.push(actor);
            }
        }

        actors = _storageToMemory(_actors);
    }

    function _storageToMemory(Asset[] storage storageAssets) internal view returns (Asset[] memory assets) {
        assets = new Asset[](storageAssets.length);

        for (uint256 i; i < storageAssets.length; ++i) {
            assets[i] = _assets[i];
        }
    }

    function _storageToMemory(Actor[] storage storageActors) internal view returns (Actor[] memory actors) {
        actors = new Actor[](storageActors.length);

        for (uint256 i; i < storageActors.length; ++i) {
            actors[i] = _actors[i];
        }
    }

    function _readAddressIfExists(string memory json, string memory key) internal view returns (address) {
        if (vm.keyExistsJson(json, key)) {
            return json.readAddress(key);
        } else {
            return address(0);
        }
    }
}
