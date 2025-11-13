pragma solidity ^0.8.20;

import {Script, console} from "forge-std/Script.sol";
import "script/base/Types.sol";
import {JsonParser} from "script/base/JsonParser.sol";
import {Assertions} from "script/base/Assertions.sol";

import {MerchantController} from "src/WrappedAssets/MerchantController.sol";

import {GnosisTest, GnosisTransaction} from "test/Helpers/GnosisTest.sol";
import {AccessControl} from "openzeppelin-contracts/access/AccessControl.sol";

contract AddMerchantControllerActor is Script, JsonParser, Assertions {
    using TypesLibrary for Environment;
    using TypesLibrary for UniversalChain;

    Environment environment = Environment.Production;
    UniversalChain chain = UniversalChain.Base;

    GnosisTransaction[] batch;

    function run() public {
        environment = TypesLibrary.toEnvironment(vm.envOr(string("ENVIRONMENT"), environment.toString()));
        chain = TypesLibrary.chainIdToChain(vm.envOr(string("CHAIN"), chain.chainId(environment)), environment);

        _addMerchantControllerActors();
    }

    function run(string memory _environment, uint256 _chainId) public {
        console.log("Adding roles on environment: ", _environment, "chain: ", _chainId);

        environment = TypesLibrary.toEnvironment(_environment);
        chain = TypesLibrary.chainIdToChain(_chainId, environment);
        _addMerchantControllerActors();
    }

    function _addMerchantControllerActors() public {
        UniversalContracts memory universalContracts = _readUniversalContracts(environment);
        (Actor[] memory actors, address multisig) = _readMerchantControllerActors(environment, chain);

        MerchantController merchantController = MerchantController(universalContracts.merchantController);

        vm.createSelectFork(vm.rpcUrl(chain.toString()));

        uint256 length = actors.length;
        for(uint256 i; i < length; ++i) {
            Actor memory actor = actors[i];
            for (uint256 j; j < actor.roles.length; ++j) {
                if (!merchantController.hasRole(actor.roles[j], actor.account)) {
                    console.log("Adding role %s to %s", vm.toString(actor.roles[j]), actor.account);
                    _addCall(address(merchantController), abi.encodeWithSelector(AccessControl.grantRole.selector, actor.roles[j], actor.account));
                }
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

        _assertMerchantControllerOperators(universalContracts.merchantController, actors);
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
}