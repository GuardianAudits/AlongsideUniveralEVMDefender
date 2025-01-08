// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import {console, Test} from "forge-std/Test.sol";

import "script/base/Types.sol";

contract Logger is Test {
    using TypesLibrary for UniversalChain;

    function _printUniversalContracts(UniversalContracts memory contracts) public view {
        console.log("Factory: ", contracts.factory);
        console.log("Beacon: ", contracts.beacon);
        console.log("Reactor: ", contracts.reactor);
        console.log("Quoter: ", contracts.quoter);
        console.log("Oracle: ", contracts.oracle);
        console.log("Merchant Controller: ", contracts.merchantController);
    }

    function _printExternalContracts(ExternalContracts memory contracts) public view {
        console.log("USDC: ", contracts.usdc);
        console.log("Socket: ", contracts.socket);
        console.log("Sequencer Up Time Feed: ", contracts.sequencerUpTimeFeed);
    }

    function _printUsdcs(UniversalChain[] memory chains, address[] memory usdcs) public view {
        assertEq(chains.length, usdcs.length, "Chains and USDcs length mismatch");

        for (uint256 i = 0; i < usdcs.length; i++) {
            console.log("%s USDC: %s", chains[i].toString(), usdcs[i]);
        }
    }

    function _printAssets(Asset[] memory assets) public view {
        for (uint256 i = 0; i < assets.length; i++) {
            console.log("- %s", assets[i].name);
            console.log("  - Symbol: %s", assets[i].symbol);
            console.log("  - Address: %s", assets[i].assetAddr);
            console.log("  - Feed Type: %s", assets[i].feedType == FeedType.Chainlink ? "Chainlink" : "Manual");
            console.log("  - Feed Data: %s", vm.toString(assets[i].feed));
        }
    }

    function _printActors(Actor[] memory actors, string memory padding) public view {
        for (uint256 i = 0; i < actors.length; i++) {
            console.log("%s- %s", padding, actors[i].name);
            console.log("%s  - Account: %s", padding, actors[i].account);
            console.log("%s  - Roles:", padding);
            for (uint256 j = 0; j < actors[i].roles.length; j++) {
                console.log("%s    - %s (%s)", padding, vm.toString(actors[i].roles[j]), TypesLibrary.roleToString(actors[i].roles[j]));
            }
            console.log("%s  - Limit: %s", padding, actors[i].limit);
        }
    }

    function _printMerchants(Merchant[] memory merchants) public view {
        for (uint256 i = 0; i < merchants.length; i++) {
            console.log("- %s", merchants[i].name);
            console.log("  - Merchant Type: %s", merchants[i].merchantType == MerchantType.L1 ? "L1" : "L2");
            console.log("  - Merchant Address: %s", merchants[i].merchantAddr);
            console.log("  - CB Address: %s", merchants[i].cbAddr);
            console.log("  - Limit: %s", merchants[i].limit);
            console.log("  - Actors:");
            _printActors(merchants[i].actors, "    ");
        }
    }

    function _printAll(UniversalContracts memory universalContracts, ExternalContracts memory externalContracts, Actor[] memory operators, Asset[] memory assets, Merchant[] memory merchants) public view {
        console.log("-- Universal Contracts --");
        _printUniversalContracts(universalContracts);
        console.log("-- External Contracts --");
        _printExternalContracts(externalContracts);
        console.log("-- Merchant Controller Operators --");
        _printActors(operators, "");
        console.log("-- Merchants --");
        _printMerchants(merchants);
        console.log("-- Assets --");
        _printAssets(assets);
    }
}