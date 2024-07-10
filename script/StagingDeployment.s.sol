// SPDX-License-Identifier: UNLICENSED
pragma solidity >=0.8.0;

import "script/BaseScript.sol";

import {Script, console2} from "forge-std/Script.sol";

import {ERC20Mock} from "test/Mocks/ERC20Mock.sol";

contract StagingDeploymentScript is BaseScript {
    function run() public {
        run(vm.envUint("CHAIN"));
    }

    function run(uint256 chain) public {
        // DEPLOY
        _loadEnv("staging", chain);
        _deployWrappedAssets();
        _deployAggregator();

        // MOCK
        _mockSetup();

        // ASSERTS
        _checkAsserts(chain);
    }

    function _mockSetup() internal returns (address) {
        vm.broadcast(deployerKey);
        ERC20Mock usdcMock = new ERC20Mock{salt: deploySalt}("USD Coin", "USDC", 6);
        console2.log("Mock USDC: ", address(usdcMock));
        return address(usdcMock);
    }

    function _checkAsserts(uint256 currentChain) internal {
        address knownMerchant = address(0xF3B29c86F584FCdBbb008CFD0F9D57D24e57E863);
        address knownWitness = address(0x3E1d6223614beB882144509E451c64605bc7c8D4);
        address knownAdmin = address(0x66595ccF4D1Af8D522827D63E1B127b03877BAD7);
        uint256[4] memory knownChains = [uint256(421614), uint256(84532), uint256(43113), uint256(80002)];

        _assertRolesAndLimit();
        _assertWhitelistedChains();
        _manuallyAssertRoles(knownMerchant, knownWitness, knownAdmin);
        _manuallyAssertChains(knownChains, currentChain);

        SymbolLimit[] memory symbolLimits = new SymbolLimit[](10);
        symbolLimits[0] = SymbolLimit("uBTC", 100001000000000000000000);
        symbolLimits[1] = SymbolLimit("uSOL", 100002000000000000000000);
        symbolLimits[2] = SymbolLimit("uXRP", 100003000000000000000000);
        symbolLimits[3] = SymbolLimit("uADA", 100004000000000000000000);
        symbolLimits[4] = SymbolLimit("uDOGE", 100005000000000000000000);
        symbolLimits[5] = SymbolLimit("uDOT", 100006000000000000000000);
        symbolLimits[6] = SymbolLimit("uNEAR", 100007000000000000000000);
        symbolLimits[7] = SymbolLimit("uLTC", 100008000000000000000000);
        symbolLimits[8] = SymbolLimit("uBCH", 100009000000000000000000);
        symbolLimits[9] = SymbolLimit("uALGO", 100010000000000000000000);
        _manuallyAssertLimits(knownMerchant, knownWitness, symbolLimits);
    }
}
