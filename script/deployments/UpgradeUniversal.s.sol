// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Script, console} from "forge-std/Script.sol";
import "script/base/Types.sol";
import {BaseDeployment, UniversalOracle, MerchantController, WrapFactoryV2} from "script/base/BaseDeployment.sol";
import {JsonParser} from "script/base/JsonParser.sol";
import {Assertions} from "script/base/Assertions.sol";
import {Logger} from "script/base/Logger.sol";

import {GnosisTest, GnosisTransaction} from "test/Helpers/GnosisTest.sol";

import {UpgradeableBeacon} from "openzeppelin-contracts/proxy/beacon/UpgradeableBeacon.sol";

/*
Deployment Process:
1. Deploy Oracle
2. Deploy Merchant Controller with existing assets and operators
3. Deploy new Factory
4. Prepare calldata for upgrading the beacon
*/

contract UpgradeUniversalScript is Script, BaseDeployment, JsonParser, Assertions, Logger {
    using TypesLibrary for UniversalChain;

    bool constant UPGRADE_ORACLE = false;
    bool constant UPGRADE_MERCHANT_CONTROLLER = true;
    bool constant UPGRADE_FACTORY = false;
    bool constant UPGRADE_IMPLEMENTATION = true;

    Environment environment = Environment.Production;
    UniversalChain chain = UniversalChain.Base;

    GnosisTransaction[] batch;

    function run() public {
        environment = TypesLibrary.toEnvironment(vm.envOr(string("ENVIRONMENT"), string("Production")));
        chain = TypesLibrary.chainIdToChain(vm.envOr(string("CHAIN"), uint256(8453)), environment);

        _upgradeChain();
    }

    function run(string memory _environment, uint256 _chainId) public {
        console.log("Deploying on environment: ", _environment, "chain: ", _chainId);

        environment = TypesLibrary.toEnvironment(_environment);
        chain = TypesLibrary.chainIdToChain(_chainId, environment);
        _upgradeChain();
    }

    function _upgradeChain() internal {
        require(
            UPGRADE_ORACLE || UPGRADE_MERCHANT_CONTROLLER || UPGRADE_FACTORY || UPGRADE_IMPLEMENTATION,
            "No upgrades selected"
        );
        vm.createSelectFork(vm.rpcUrl(chain.toString()));

        // Read all data from Universal.json
        UniversalContracts memory universalContracts = _readUniversalContracts(environment);
        ExternalContracts memory externalContracts = _readExternalContracts(environment, chain);
        (Actor[] memory merchantControllerActors, address multisig) = _readMerchantControllerActors(environment, chain);
        Asset[] memory assets = _readAssets(environment, chain);
        Merchant[] memory merchants = _readMerchants(environment, chain);
        Actor[] memory operators = _joinOperatorsAndMerchants(merchantControllerActors, merchants);

        // Create empty struct to store the deployed contracts
        UniversalContracts memory deployedUniversalContracts = universalContracts;

        // Deploy Oracle
        if (UPGRADE_ORACLE) {
            UniversalOracle oracle = _deployOracle(assets, externalContracts, multisig);
            deployedUniversalContracts.oracle = address(oracle);

            console.log("New Oracle Deployed: %s", deployedUniversalContracts.oracle);
        }

        // Deploy Merchant Controller
        if (UPGRADE_MERCHANT_CONTROLLER) {
            require(UPGRADE_IMPLEMENTATION, "Implementation must be upgraded for merchant controller upgrade");
            deployedUniversalContracts.merchantController = address(
                _deployMerchantController(
                    assets, operators, deployedUniversalContracts.oracle, externalContracts.usdc, multisig
                )
            );

            console.log("New Merchant Controller Deployed: %s", deployedUniversalContracts.merchantController);
        }

        // Deploy new Factory
        if (UPGRADE_FACTORY) {
            deployedUniversalContracts.factory = address(_deployFactory(universalContracts.beacon, multisig));

            console.log("New Factory Deployed: %s", deployedUniversalContracts.factory);
        }

        // Upgrade existing assets
        address implementation;
        if (UPGRADE_IMPLEMENTATION) {
            implementation = address(_deployImplementation(deployedUniversalContracts.merchantController));
            _addCall(
                universalContracts.beacon,
                abi.encodeWithSelector(UpgradeableBeacon.upgradeTo.selector, address(implementation))
            );

            console.log("New Implementation Deployed: %s", implementation);
        }

        // Prepare calldata for upgrading the beacon
        GnosisTest gnosis = new GnosisTest(multisig);

        if (environment == Environment.Production) {
            bytes memory batchExecutionData = gnosis.getBatchExecutionData(batch);
            console.log("Multisig execution data:");
            console.logBytes(batchExecutionData);
        }

        _printAll(deployedUniversalContracts, externalContracts, operators, assets, merchants);

        vm.prank(multisig);
        UpgradeableBeacon(universalContracts.beacon).upgradeTo(address(implementation));

        // Assertions
        _assertContractsOwnership(deployedUniversalContracts, multisig);
        _assertOracleFeeds(deployedUniversalContracts.oracle, assets);
        _assertMerchantControllerOperators(deployedUniversalContracts.merchantController, operators);
        _assertMerchantControllerAssets(deployedUniversalContracts.merchantController, assets);

        if (UPGRADE_IMPLEMENTATION) {
            _assertImplementationMerchantController(implementation, deployedUniversalContracts.merchantController);
        }

        _assertTransfer(assets);
        _assertMintAndBurn(assets, deployedUniversalContracts.merchantController);
        _assertBlacklist(assets, multisig);
    }

    function _addCall(address _to, bytes memory _data) internal {
        if (environment == Environment.Production) {
            batch.push(GnosisTransaction({to: _to, data: _data}));
        } else {
            vm.broadcast();
            _to.call(_data);
        }
    }
}
