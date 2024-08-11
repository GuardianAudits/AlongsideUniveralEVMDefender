// SPDX-License-Identifier: UNLICENSED
pragma solidity >=0.8.0;

import "script/BaseScript.sol";

import {Script, console2} from "forge-std/Script.sol";

import {ERC20Mock} from "test/Mocks/ERC20Mock.sol";

contract StagingDeploymentScript is BaseScript {
    string public constant ENVIRONMENT = "staging";

    function run() public {
        run(vm.envUint("CHAIN"));
    }

    function run(uint256 chain) public usingEnvironment(ENVIRONMENT, chain) {
        // DEPLOY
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

    function _checkAsserts(uint256 chain) internal view {
        address knownMerchant = address(0xF3B29c86F584FCdBbb008CFD0F9D57D24e57E863);
        address knownWitness = address(0x3E1d6223614beB882144509E451c64605bc7c8D4);
        address knownAdmin = address(0x66595ccF4D1Af8D522827D63E1B127b03877BAD7);

        uint256[] memory knownChains = new uint256[](4);
        knownChains[0] = uint256(421614);
        knownChains[1] = uint256(84532);
        knownChains[2] = uint256(43113);
        knownChains[3] = uint256(80002);

        SymbolLimit[] memory symbolLimits = new SymbolLimit[](20);
        // Bath 0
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
        // Batch 1
        symbolLimits[10] = SymbolLimit("uETH", 100011000000000000000000);
        symbolLimits[11] = SymbolLimit("uAVAX", 100012000000000000000000);
        symbolLimits[12] = SymbolLimit("uSHIB", 10001300000000000000000000000);
        symbolLimits[13] = SymbolLimit("uLINK", 100014000000000000000000);
        symbolLimits[14] = SymbolLimit("uMATIC", 100016000000000000000000);
        symbolLimits[15] = SymbolLimit("uUNI", 100015000000000000000000);
        symbolLimits[16] = SymbolLimit("uAPT", 100017000000000000000000);
        symbolLimits[17] = SymbolLimit("uSTX", 100018000000000000000000);
        symbolLimits[18] = SymbolLimit("uMKR", 100019000000000000000000);
        symbolLimits[19] = SymbolLimit("uRNDR", 100020000000000000000000);

        _assertAll(block.chainid, knownMerchant, knownWitness, knownAdmin, knownChains, symbolLimits);
    }
}
