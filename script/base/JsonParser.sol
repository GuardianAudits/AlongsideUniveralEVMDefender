// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.0;

import {Script, stdJson, console} from "forge-std/Script.sol";

import "./Types.sol";

contract JsonParser is Script {
    using stdJson for string;
    using TypesLibrary for UniversalChain;
    using TypesLibrary for Environment;

    string constant FILE_PATH = "script/Universal.json";

    struct MerchantContract {
        string name;
        MerchantType merchantType;
        address merchantAddr;
        address cbAddr;
        uint256 limit;
    }

    Asset[] private _assets;
    Actor[] private _actors;
    MerchantContract[] private _merchants;
    mapping(address => Actor[]) private _merchantActors;
    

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

    function _readMerchantControllerActors(Environment environment, UniversalChain chain) internal returns (Actor[] memory actors, address multisig) {
        string memory json = vm.readFile(FILE_PATH);

        for (uint256 i; true; ++i) {
            string memory key = string(abi.encodePacked(_baseKey(environment), ".", chain.toString(), ".actors[", vm.toString(i), "]"));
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

            _actors.push(actor);

            // If the actor has the DEFAULT_ADMIN_ROLE, set the multisig to the actor's account and remove the role from the actor
            for(uint256 j; j < actor.roles.length; ++j) {
                if(actor.roles[j] == 0x0000000000000000000000000000000000000000000000000000000000000000) {
                    if (multisig != address(0)) revert ("Multiple multisigs found");
                    multisig = actor.account;
                    _actors[i].roles[j] = _actors[i].roles[_actors[i].roles.length - 1];
                    _actors[i].roles.pop();
                }
            }
        }

        actors = _storageToMemory(_actors);
    }

    function _readMerchants(Environment environment, UniversalChain chain) internal returns (Merchant[] memory merchants) {
        string memory json = vm.readFile(FILE_PATH);
        string memory baseKey = string(abi.encodePacked(_baseKey(environment), ".", chain.toString(), ".merchants."));

        for (uint256 i; true; ++i) {
            string memory key = string(abi.encodePacked(baseKey, "[", vm.toString(i), "]"));
            if (!vm.keyExistsJson(json, key)) break;

            MerchantContract memory merchantContract = MerchantContract({
                merchantType: chain == UniversalChain.Ethereum ? MerchantType.L1 : MerchantType.L2,
                name: json.readString(string(abi.encodePacked(key, ".name"))),
                merchantAddr: json.readAddress(string(abi.encodePacked(key, ".address"))),
                limit: json.readUint(string(abi.encodePacked(key, ".limit"))),
                cbAddr: json.readAddress(string(abi.encodePacked(key, ".cb_address")))
            });

            _merchants.push(merchantContract);

            for (uint256 j; true; ++j) {
                string memory actorKey = string(abi.encodePacked(key, ".actors[", vm.toString(j), "]"));
                if (!vm.keyExistsJson(json, actorKey)) break;

                Actor memory actor = Actor({
                    name: json.readString(string(abi.encodePacked(actorKey, ".name"))),
                    account: json.readAddress(string(abi.encodePacked(actorKey, ".address"))),
                    roles: json.readBytes32Array(string(abi.encodePacked(actorKey, ".roles"))),
                    limit: 0
                });

                _merchantActors[merchantContract.merchantAddr].push(actor);
            }
        }

        merchants = _storageToMemory(_merchants, _merchantActors);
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

    function _storageToMemory(MerchantContract[] storage storageMerchants, mapping(address => Actor[]) storage storageMerchantActors) internal view returns (Merchant[] memory merchants) {
        merchants = new Merchant[](storageMerchants.length);

        for (uint256 i; i < storageMerchants.length; ++i) {
            merchants[i] = Merchant({
                name: storageMerchants[i].name,
                merchantType: storageMerchants[i].merchantType,
                merchantAddr: storageMerchants[i].merchantAddr,
                cbAddr: storageMerchants[i].cbAddr,
                limit: storageMerchants[i].limit,
                actors: storageMerchantActors[storageMerchants[i].merchantAddr]
            });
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
