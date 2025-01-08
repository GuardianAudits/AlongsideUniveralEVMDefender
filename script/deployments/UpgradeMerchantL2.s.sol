// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Script, console} from "forge-std/Script.sol";
import "script/base/Types.sol";
import {JsonParser} from "script/base/JsonParser.sol";
import {GnosisTest, GnosisTransaction} from "test/Helpers/GnosisTest.sol";
import {BaseDeployment, MerchantL2} from "script/base/BaseDeployment.sol";
import {Assertions} from "script/base/Assertions.sol";

import {UUPSUpgradeable} from "openzeppelin-contracts/proxy/utils/UUPSUpgradeable.sol";

contract DeployMerchant is Script, BaseDeployment, JsonParser, Assertions {
    using TypesLibrary for UniversalChain;
    string constant MERCHANT = "Merchant";
    uint32 constant ROUTE = 411;
    address MULTISIG = address(0x74eD5ED72Df3BFF374e4C87B8ff4bdEbCA954Abe);

    Environment environment = Environment.Production;
    UniversalChain chain = UniversalChain.Base;

    function run() public {
        environment = TypesLibrary.toEnvironment(vm.envOr(string("ENVIRONMENT"), string("Production")));
        chain = TypesLibrary.chainIdToChain(vm.envOr(string("CHAIN"), uint256(8453)), environment);

        _upgradeMerchant(MERCHANT, MULTISIG);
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
        MerchantL2 implementation = _deployMerchantL2Implementation(externalContracts, ROUTE);
        console.log("Implementation: %s", address(implementation));

        // Check if the merchant controller needs to be upgraded
        bytes memory call;

        address currentController = address(MerchantL2(merchant.merchantAddr).controller());
        if (currentController != universalContracts.merchantController) {
            call = abi.encodeWithSelector(MerchantL2.setController.selector, universalContracts.merchantController);
        }
        
        // Prepare calldata for upgrading the beacon
        GnosisTest gnosis = new GnosisTest(_multisig);
        GnosisTransaction[] memory batch = new GnosisTransaction[](1);
        batch[0] = GnosisTransaction({
            to: merchant.merchantAddr,
            data: abi.encodeWithSelector(UUPSUpgradeable.upgradeToAndCall.selector, address(implementation), call)
        });

        // Simulate the upgrade
        bytes memory batchExecutionData = gnosis.getBatchExecutionData(batch);
        console.log("Multisig execution data:");
        console.logBytes(batchExecutionData);

        // Assertions
        _assertControllerForMerchant(merchant, universalContracts.merchantController);
    }
}