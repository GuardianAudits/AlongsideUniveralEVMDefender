// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Script, console} from "forge-std/Script.sol";
import {UniversalChain, Environment, ExternalContracts, UniversalContracts, TypesLibrary} from "script/base/Types.sol";
import {BaseDeployment, MerchantL1, MerchantL2} from "script/base/BaseDeployment.sol";
import {JsonParser} from "script/base/JsonParser.sol";

import {ERC1967Proxy} from "openzeppelin-contracts/proxy/ERC1967/ERC1967Proxy.sol";
import {MockImplementation} from "script/Mock/MockImplementation.sol";

contract DeployMerchant is Script, BaseDeployment, JsonParser {
    using TypesLibrary for UniversalChain;

    Environment constant ENVIRONMENT = Environment.Production;

    uint32 constant ROUTE_ETHEREUM = 411;
    uint32 constant ROUTE_BASE = 429;

    address constant MULTISIG = 0x0000000000000000000000000000000000000000;
    address constant EXECUTOR = 0x0000000000000000000000000000000000000000;

    function run() public {
        vm.pauseGasMetering();

        UniversalChain[] memory chains = new UniversalChain[](2);
        chains[0] = UniversalChain.Ethereum;
        chains[1] = UniversalChain.Base;

        _deployMerchants(chains);
    }

    function _deployMerchants(UniversalChain[] memory chains) internal {
        UniversalContracts memory universalContracts = _readUniversalContracts(ENVIRONMENT);

        for (uint256 i; i < chains.length; ++i) {
            UniversalChain currentChain = chains[i];
            UniversalChain[] memory supportedChains = currentChain.remainingChains(chains);
            uint256[] memory supportedChainsIds = currentChain.remainingChainsIds(chains);
            address[] memory usdcs = _readUsdcs(ENVIRONMENT, supportedChains);
            address[] memory destinations = _predictDestinations(supportedChains.length);

            _deployMerchant(currentChain, universalContracts, supportedChainsIds, destinations, usdcs);
        }
    }

    function _deployMerchant(UniversalChain currentChain, UniversalContracts memory universalContracts, uint256[] memory supportedChains, address[] memory destinations, address[] memory usdcs) internal {
        console.log("\n-- Deploying merchant on %s --", currentChain.toString());
        vm.createSelectFork(vm.rpcUrl(currentChain.toString()));
        
        address mockImplementation = address(_deployMockImplementation());
        console.log("Mock implementation: %s", mockImplementation);

        ExternalContracts memory externalContracts = _readExternalContracts(ENVIRONMENT, currentChain);

        if (currentChain == UniversalChain.Ethereum) {
            MerchantL1 merchant = _deployMerchantL1(ROUTE_ETHEREUM, mockImplementation, MULTISIG, EXECUTOR, externalContracts, supportedChains, destinations, usdcs);
            console.log("Merchant: %s", address(merchant));
        } else if (currentChain == UniversalChain.Base) {
            MerchantL2 merchant = _deployMerchantL2(ROUTE_BASE, mockImplementation, universalContracts.merchantController, universalContracts.reactor, MULTISIG, EXECUTOR, externalContracts, supportedChains, destinations, usdcs);
            console.log("Merchant: %s", address(merchant));
        } else {
            revert("Unsupported chain");
        }
    }

    function _predictDestinations(uint256 length) internal view returns (address[] memory destinations) {
        address predictedImplementation = vm.computeCreate2Address(DEPLOY_SALT, keccak256(abi.encodePacked(type(MockImplementation).creationCode)));
        address predictedMerchant = vm.computeCreate2Address(DEPLOY_SALT, keccak256(abi.encodePacked(type(ERC1967Proxy).creationCode, abi.encodeWithSignature("constructor(address,bytes)", predictedImplementation, bytes("")))));

        destinations = new address[](length);
        for (uint256 i; i < length; ++i) {
            destinations[i] = predictedMerchant;
        }
    }
}
