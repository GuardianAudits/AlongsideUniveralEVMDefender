// SPDX-License-Identifier: UNLICENSED
pragma solidity >=0.8.0;

import "script/BaseScript.sol";

import {Script, console2} from "forge-std/Script.sol";

import {ERC20Mock} from "test/Mocks/ERC20Mock.sol";

contract ProductionDeploymentScript is BaseScript {
    string public constant ENVIRONMENT = "production";

    function run() public {
        run(vm.envUint("CHAIN"));
    }

    function run(uint256 chain) public usingEnvironment(ENVIRONMENT, chain) {
        // DEPLOY
        _deployWrappedAssets();
        _deployAggregator();

        // ASSERTS
        _checkAsserts(chain);
    }

    function _checkAsserts(uint256 currentChain) internal view {
        address knownMerchant = address(0xA44f15Ddb0Db136D1516f4FA58c535889b1c9201);
        address knownWitness = address(0x3F03f469c8CB1EDe015f282a219E84016c850c8B);
        address knownAdmin = address(0x74eD5ED72Df3BFF374e4C87B8ff4bdEbCA954Abe);

        uint256[] memory knownChains = new uint256[](4);
        knownChains[0] = uint256(42161);
        knownChains[1] = uint256(8453);
        knownChains[2] = uint256(43114);
        knownChains[3] = uint256(137);

        SymbolLimit[] memory symbolLimits = new SymbolLimit[](10);
        symbolLimits[0] = SymbolLimit("uBTC", 200000000000000000);
        symbolLimits[1] = SymbolLimit("uSOL", 35000000000000000000);
        symbolLimits[2] = SymbolLimit("uXRP", 4500000000000000000000);
        symbolLimits[3] = SymbolLimit("uADA", 5000000000000000000000);
        symbolLimits[4] = SymbolLimit("uDOGE", 18000000000000000000000);
        symbolLimits[5] = SymbolLimit("uDOT", 165000000000000000000);
        symbolLimits[6] = SymbolLimit("uNEAR", 220000000000000000000);
        symbolLimits[7] = SymbolLimit("uLTC", 115000000000000000000);
        symbolLimits[8] = SymbolLimit("uBCH", 3000000000000000000);
        symbolLimits[9] = SymbolLimit("uALGO", 7000000000000000000000);

        _assertAll(currentChain, knownMerchant, knownWitness, knownAdmin, knownChains, symbolLimits);
    }
}
