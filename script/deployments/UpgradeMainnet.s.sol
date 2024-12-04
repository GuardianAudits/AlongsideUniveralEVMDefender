// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Script, console} from "forge-std/Script.sol";
import {Asset, FeedType, Actor, UniversalContracts, UniversalChain, Environment, ExternalContracts} from "script/base/Types.sol";
import {BaseDeployment, UniversalOracle, MerchantController, WrapFactoryV2, WrappedAssetV2} from
    "script/base/BaseDeployment.sol";
import {JsonParser} from "script/base/JsonParser.sol";
import {Assertions} from "script/base/Assertions.sol";

import {GnosisTest, GnosisTransaction} from "test/Helpers/GnosisTest.sol";

import {UpgradeableBeacon} from "openzeppelin-contracts/proxy/beacon/UpgradeableBeacon.sol";

/*
Deployment Process:
1. Deploy Oracle
2. Deploy Merchant Controller with existing assets and operators
3. Deploy new Factory
4. Prepare calldata for upgrading the beacon
*/

contract UpgradeMainnetScript is Script, BaseDeployment, JsonParser, Assertions {
    Environment constant ENVIRONMENT = Environment.Production;
    UniversalChain constant CHAIN = UniversalChain.Base;

    function run() public {
        Asset[] memory assets = _readAssets(ENVIRONMENT, CHAIN);
        _printAssets(assets);
        (Actor[] memory operators, address multisig) = _readActors(ENVIRONMENT, CHAIN);
        _printActors(operators);
        ExternalContracts memory externalContracts = _readExternalContracts(ENVIRONMENT, CHAIN);
        UniversalContracts memory universalContracts = _readUniversalContracts(ENVIRONMENT);

        // Deploy Oracle
        UniversalOracle oracle = _deployOracle(assets, externalContracts, multisig);
        universalContracts.oracle = address(oracle);

        // Deploy Merchant Controller
        MerchantController merchantController = _deployMerchantController(assets, operators, address(oracle), multisig);
        universalContracts.merchantController = address(merchantController);

        // Deploy new Factory
        WrapFactoryV2 factory = _deployFactory(universalContracts.beacon, multisig);
        universalContracts.factory = address(factory);

        // Upgrade existing assets
        WrappedAssetV2 implementation = _deployImplementation(address(merchantController));

        // Prepare calldata for upgrading the beacon
        GnosisTest gnosis = new GnosisTest(multisig);

        GnosisTransaction[] memory batch = new GnosisTransaction[](1);
        batch[0] = GnosisTransaction({
            to: universalContracts.beacon,
            data: abi.encodeWithSelector(UpgradeableBeacon.upgradeTo.selector, address(implementation))
        });

        bytes memory batchExecutionData = gnosis.getBatchExecutionData(batch);
        gnosis.executeBatchData(batchExecutionData);

        console.log("Multisig execution data:");
        console.logBytes(batchExecutionData);

        // Assertions
        _assertContractsOwnership(universalContracts, multisig);
        _assertOracleFeeds(address(oracle), assets);
        _assertMerchantControllerOperators(address(merchantController), operators);
        _assertMerchantControllerAssets(address(merchantController), assets);
        _assertImplementationMerchantController(address(implementation), address(merchantController));
        _printPrices(address(oracle), assets);

        console.log("\n--------All assertions passed!--------\n");
        console.log("Oracle: %s", address(oracle));
        console.log("Merchant Controller: %s", address(merchantController));
        console.log("Factory: %s", address(factory));
        console.log("New Implementation: %s", address(implementation));
    }

    function _printAssets(Asset[] memory assets) internal view {
        for (uint256 i; i < assets.length; ++i) {
            console.log("Asset: %s - %s", assets[i].name, assets[i].symbol);
            console.log("Address: %s", assets[i].assetAddr);
            console.log("Feed Type: %s", assets[i].feedType == FeedType.Manual ? "Manual" : "Chainlink");
            console.log("Feed: %s", vm.toString(assets[i].feed));
        }
    }

    function _printActors(Actor[] memory actors) internal view {
        for (uint256 i; i < actors.length; ++i) {
            console.log("Actor: %s", actors[i].name);
            console.log("Address: %s", actors[i].account);
            console.log("Limit: %s", actors[i].limit);
            for (uint256 j; j < actors[i].roles.length; ++j) {
                console.log("Role %s: %s", j, vm.toString(actors[i].roles[j]));
            }
        }
    }
}
