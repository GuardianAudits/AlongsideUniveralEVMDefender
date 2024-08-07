// SPDX-License-Identifier: UNLICENSED
pragma solidity >=0.8.0;

import "script/BaseScript.sol";

import {Script, console2} from "forge-std/Script.sol";

import {ERC20Mock} from "test/Mocks/ERC20Mock.sol";
import {IERC20} from "openzeppelin-contracts/token/ERC20/IERC20.sol";

contract DevDeploymentScript is BaseScript {
    string public constant ENVIRONMENT = "development";

    function run() public {
        run(vm.envUint("CHAIN"));
    }

    function run(uint256 chain) public usingEnvironment(ENVIRONMENT, chain) {
        // DEPLOY
        (address newReactor,) = _deployAggregator();
        address[] memory assetsAddr = _deployWrappedAssets();

        // MOCK
        _mockSetup(newReactor, assetsAddr);

        // ASSERTS
        _checkAsserts(chain);
    }

    function _mockSetup(address newReactor, address[] memory assetsAddr) internal {
        uint256 minterKey = 0x49ae9d5750ee8551a67587949012b47f1191c659dc09be629d0e4592b3262226;
        uint256 burnerKey = 0x49ae9d5750ee8551a67587949012b47f1191c659dc09be629d0e4592b3262226;
        uint256 userKey = 0x5a82e6f494ed31063b44da8c22ec3ab7bf9a99c0c9ebee95211435e88a9e1042;

        address minter = vm.addr(minterKey);
        address burner = vm.addr(burnerKey);
        address user = vm.addr(userKey);

        if (PERMIT2.code.length == 0) {
            _mockPermit2();
        }

        vm.startBroadcast(deployerKey);
        ERC20Mock usdcMock = new ERC20Mock{salt: deploySalt}("USD Coin", "USDC", 6);
        usdcMock.mint(minter, 200_000 ether);
        usdcMock.mint(user, 200_000 ether);
        vm.stopBroadcast();

        console2.log("Mock USDC: ", address(usdcMock));

        vm.startBroadcast(minterKey);
        usdcMock.approve(newReactor, type(uint256).max);
        usdcMock.approve(PERMIT2, type(uint256).max);
        vm.stopBroadcast();

        if (minter != burner) {
            vm.startBroadcast(burnerKey);
            usdcMock.mint(burner, 200_000 ether);
            usdcMock.approve(newReactor, type(uint256).max);
            usdcMock.approve(PERMIT2, type(uint256).max);
            vm.stopBroadcast();
        }

        vm.broadcast(userKey);
        usdcMock.approve(PERMIT2, type(uint256).max);

        for (uint256 i; i < assetsAddr.length; ++i) {
            vm.startBroadcast(minterKey);
            IERC20(assetsAddr[i]).approve(newReactor, type(uint256).max);
            IERC20(assetsAddr[i]).approve(PERMIT2, type(uint256).max);
            vm.stopBroadcast();
            if (minter != burner) {
                vm.startBroadcast(burnerKey);
                IERC20(assetsAddr[i]).approve(newReactor, type(uint256).max);
                IERC20(assetsAddr[i]).approve(PERMIT2, type(uint256).max);
                vm.stopBroadcast();
            }
            vm.startBroadcast(userKey);
            IERC20(assetsAddr[i]).approve(PERMIT2, type(uint256).max);
            vm.stopBroadcast();
        }
    }

    function _mockPermit2() internal {
        bytes memory bytecode = vm.getDeployedCode("lib/UniswapX/lib/permit2/out/Permit2.sol/Permit2.json");

        vm.rpc(
            "anvil_setCode", string(abi.encodePacked('["', vm.toString(PERMIT2), '", "', vm.toString(bytecode), '"]'))
        );
    }

    function _checkAsserts(uint256 currentChain) internal view {
        address knownMerchant = address(0x1e95aCCf28e32090D7CD2501362E1E5b7Fb6F577);
        address knownWitness = address(0x701fbB21fBdc05F0651a8eBaE3C384172BA7ECe2);
        address knownAdmin = address(0xCff845E47CB55Bd611cC4517a80e9CB571aDc5b0);

        uint256[] memory knownChains = new uint256[](4);
        knownChains[0] = uint256(4216142);
        knownChains[1] = uint256(845321);
        knownChains[2] = uint256(431133);
        knownChains[3] = uint256(800011);

        SymbolLimit[] memory symbolLimits = new SymbolLimit[](20);
        // Batch 0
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
        symbolLimits[14] = SymbolLimit("uUNI", 100015000000000000000000);
        symbolLimits[15] = SymbolLimit("uMATIC", 100016000000000000000000);
        symbolLimits[16] = SymbolLimit("uAPT", 100017000000000000000000);
        symbolLimits[17] = SymbolLimit("uSTX", 100018000000000000000000);
        symbolLimits[18] = SymbolLimit("uMKR", 100019000000000000000000);
        symbolLimits[19] = SymbolLimit("uRNDR", 100020000000000000000000);

        _assertAll(currentChain, knownMerchant, knownWitness, knownAdmin, knownChains, symbolLimits);
    }
}
