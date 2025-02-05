pragma solidity ^0.8.20;

import {Script, console} from "forge-std/Script.sol";
import "script/base/Types.sol";
import {JsonParser} from "script/base/JsonParser.sol";
import {Assertions} from "script/base/Assertions.sol";

import {MerchantController} from "src/WrappedAssets/MerchantController.sol";
import {UniversalOracle} from "src/Oracle/UniversalOracle.sol";
import {WrapFactoryV2} from "src/WrappedAssets/WrapFactoryV2.sol";

import {GnosisTest, GnosisTransaction} from "test/Helpers/GnosisTest.sol";
import {AccessControl} from "openzeppelin-contracts/access/AccessControl.sol";

contract UpdateAssetsScript is Script, JsonParser, Assertions {
    using TypesLibrary for Environment;
    using TypesLibrary for UniversalChain;

    Environment environment = Environment.Production;
    UniversalChain chain = UniversalChain.Base;

    GnosisTransaction[] batch;

    function run() public {
        environment = TypesLibrary.toEnvironment(vm.envOr(string("ENVIRONMENT"), environment.toString()));
        chain = TypesLibrary.chainIdToChain(vm.envOr(string("CHAIN"), chain.chainId(environment)), environment);

        _updateUniversalAsset();
    }

    function run(string memory _environment, uint256 _chainId) public {
        console.log("Adding assets on environment: ", _environment, "chain: ", _chainId);

        environment = TypesLibrary.toEnvironment(_environment);
        chain = TypesLibrary.chainIdToChain(_chainId, environment);
        _updateUniversalAsset();
    }

    function _updateUniversalAsset() public {
        UniversalContracts memory universalContracts = _readUniversalContracts(environment);
        (,address multisig) = _readMerchantControllerActors(environment, chain);
        Asset[] memory universalAssets = _readAssets(environment, chain);

        MerchantController merchantController = MerchantController(universalContracts.merchantController);
        UniversalOracle universalOracle = UniversalOracle(universalContracts.oracle);

        vm.createSelectFork(vm.rpcUrl(chain.toString()));

        uint256 length = universalAssets.length;
        for(uint256 i; i < length; ++i) {
            Asset memory universalAsset = universalAssets[i];

            if (universalAsset.assetAddr == address(0)) {
                (bool deployed, address predictedAsset) = _checkAssetDeployed(universalContracts.factory, universalAsset, multisig);
                if (!deployed) {
                    _addCall(universalContracts.factory, abi.encodeWithSelector(WrapFactoryV2.deployBeaconProxy.selector, universalAsset.name, universalAsset.symbol, multisig));
                    console.log("%s not deployed, deploying on address: %s", universalAsset.name, predictedAsset);
                }
                universalAsset.assetAddr = predictedAsset;
            }

            if (!merchantController.assetsWhitelist(universalAsset.assetAddr)) {
                console.log("%s not whitelisted on merchant controller, adding to whitelist", universalAsset.name);
                _addCall(address(merchantController), abi.encodeWithSelector(MerchantController.setAssetWhitelist.selector, universalAsset.assetAddr, true));
            }

            (uint8 feedType, bytes31 oracleData) = universalOracle.getFeed(universalAsset.assetAddr);
            if (feedType != uint8(universalAsset.feedType) + 1 || oracleData != universalAsset.feed) {
                console.log("%s oracle data mismatch updating oracle", universalAsset.name);
                console.log("feedType: %s, data: %s", vm.toString(uint8(universalAsset.feedType) + 1), vm.toString(universalAsset.feed));
                _addCall(address(universalOracle), abi.encodeWithSelector(UniversalOracle.setFeed.selector, universalAsset.assetAddr, uint8(universalAsset.feedType) + 1, universalAsset.feed));
            }
        }

        // Simulate the upgrade
        if (environment == Environment.Production) {
            GnosisTest gnosis = new GnosisTest(multisig);
            bytes memory batchExecutionData = gnosis.getBatchExecutionData(batch);
            console.log("Multisig execution data:");
            console.logBytes(batchExecutionData);

            gnosis.enableSimulation();
            gnosis.executeBatchData(batchExecutionData);
        }

        _assertMerchantControllerAssets(address(merchantController), universalAssets);
        _assertOracleFeeds(address(universalOracle), universalAssets);
    }

    function _addCall(address _to, bytes memory _data) internal {
        if (environment == Environment.Production) {
            batch.push(GnosisTransaction({
                to: _to,
                data: _data
            }));
        } else {
            vm.broadcast();
            _to.call(_data);
        }
    }

    function _checkAssetDeployed(address factory, Asset memory asset, address multisig) internal returns (bool, address) {
        vm.prank(multisig);
        uint256 snapshot = vm.snapshot();
        try WrapFactoryV2(factory).deployBeaconProxy(asset.name, asset.symbol, multisig) returns (address predictedAsset) {
            vm.revertTo(snapshot);
            return (false, predictedAsset);
        } catch {
            vm.revertTo(snapshot);
            return (true, address(0));
        }
        
    }
}
