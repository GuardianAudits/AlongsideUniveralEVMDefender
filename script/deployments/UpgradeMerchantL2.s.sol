// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Script, console} from "forge-std/Script.sol";
import "script/base/Types.sol";
import {JsonParser} from "script/base/JsonParser.sol";
import {GnosisTest, GnosisTransaction} from "test/Helpers/GnosisTest.sol";
import {BaseDeployment, MerchantL2} from "script/base/BaseDeployment.sol";
import {Assertions} from "script/base/Assertions.sol";

import {UUPSUpgradeable} from "openzeppelin-contracts/proxy/utils/UUPSUpgradeable.sol";
import {AccessControlUpgradeable} from "openzeppelin-contracts-upgradeable/access/AccessControlUpgradeable.sol";

contract DeployMerchant is Script, BaseDeployment, JsonParser, Assertions {
    using TypesLibrary for Environment;
    using TypesLibrary for UniversalChain;

    string constant MERCHANT = "Myriad";
    bool constant REINITIALIZE = true;

    Environment environment = Environment.Staging;
    UniversalChain chain = UniversalChain.Base;

    GnosisTransaction[] batch;

    function run() public {
        environment = TypesLibrary.toEnvironment(vm.envOr(string("ENVIRONMENT"), environment.toString()));
        chain = TypesLibrary.chainIdToChain(vm.envOr(string("CHAIN"), chain.chainId(environment)), environment);

        _upgradeMerchant(MERCHANT, msg.sender);
    }

    function run(string memory _environment, uint256 _chainId, string memory _merchant, address _multisig) public {
        console.log("Deploying on environment: ", _environment, "chain: ", _chainId);

        environment = TypesLibrary.toEnvironment(_environment);
        chain = TypesLibrary.chainIdToChain(_chainId, environment);
        _upgradeMerchant(_merchant, _multisig);
    }

    function _upgradeMerchant(string memory _merchant, address _multisig) public {
        vm.createSelectFork(vm.rpcUrl(chain.toString()));

        // Read data from Universal.json
        UniversalContracts memory universalContracts = _readUniversalContracts(environment);
        ExternalContracts memory externalContracts = _readExternalContracts(environment, chain);
        Merchant[] memory merchants = _readMerchants(environment, chain);

        // Find the merchant in the array
        Merchant memory merchant;
        for(uint256 i; i < merchants.length; ++i) {
            if(keccak256(abi.encode(merchants[i].name)) == keccak256(abi.encode(_merchant))) {
                merchant = merchants[i];
            }
        }
        require(keccak256(abi.encode(merchant.name)) != keccak256(abi.encode("")), "Merchant not found");
        
        // Deploy the merchant implementation
        MerchantL2 implementation = _deployMerchantL2Implementation(externalContracts, _getRoute(chain));
        console.log("Implementation: %s", address(implementation));

        // Check if the merchant controller needs to be upgraded
        address currentController = address(MerchantL2(merchant.merchantAddr).controller());

        // Prepare calldata for upgrading the beacon
        GnosisTest gnosis = new GnosisTest(_multisig);
        if (REINITIALIZE) {
             _addCall(merchant.merchantAddr, abi.encodeWithSelector(UUPSUpgradeable.upgradeToAndCall.selector, address(implementation), abi.encodeWithSelector(MerchantL2.reinitialize.selector)));
            if (currentController != universalContracts.merchantController) {
                _addCall(merchant.merchantAddr, abi.encodeWithSelector(MerchantL2.setController.selector, universalContracts.merchantController));
            }
        } else if (currentController != universalContracts.merchantController) {
            _addCall(merchant.merchantAddr, abi.encodeWithSelector(UUPSUpgradeable.upgradeToAndCall.selector, address(implementation),abi.encodeWithSelector(MerchantL2.setController.selector, universalContracts.merchantController)));
        } else {
            _addCall(merchant.merchantAddr, abi.encodeWithSelector(UUPSUpgradeable.upgradeToAndCall.selector, address(implementation), abi.encode()));
        }


        // Check if any new roles need to be assigned
        for(uint256 i; i < merchant.actors.length; ++i) {
            Actor memory actor = merchant.actors[i];
            for(uint256 j; j < merchant.actors[i].roles.length; ++j) {
                if(!MerchantL2(merchant.merchantAddr).hasRole(merchant.actors[i].roles[j], merchant.actors[i].account)) {
                    console.log("Granting role to account: %s", merchant.actors[i].account);
                    console.logBytes32(merchant.actors[i].roles[j]);
                    _addCall(merchant.merchantAddr, abi.encodeWithSelector(AccessControlUpgradeable.grantRole.selector, merchant.actors[i].roles[j], merchant.actors[i].account));
                }
            }
        }
        
        // Simulate the upgrade
        if (environment == Environment.Production) {
            bytes memory batchExecutionData = gnosis.getBatchExecutionData(batch);
            console.log("Multisig execution data:");
            console.logBytes(batchExecutionData);

            gnosis.enableSimulation();
            gnosis.executeBatchData(batchExecutionData);
        }

        // Assertions
        _assertControllerForMerchant(merchant, universalContracts.merchantController);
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

    function _getRoute(UniversalChain _chain) internal pure returns (uint32) {
        if(_chain == UniversalChain.Ethereum) {
            return 429;
        } else if(_chain == UniversalChain.Arbitrum) {
            return 415;
        } else if(_chain == UniversalChain.Base) {
            return 411;
        } else if(_chain == UniversalChain.Avalanche) {
            return 0;
        } else if(_chain == UniversalChain.Polygon) {
            return 416;
        } else {
            revert("Invalid chain");
        }
    }
}
