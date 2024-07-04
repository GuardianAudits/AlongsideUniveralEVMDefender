// SPDX-License-Identifier: UNLICENSED
pragma solidity >=0.8.0;

import "script/BaseScript.sol";

import {Script, console2} from "forge-std/Script.sol";

import {ERC20Mock} from "test/Mocks/ERC20Mock.sol";
import {IERC20} from "openzeppelin-contracts/token/ERC20/IERC20.sol";

contract DevDeploymentScript is BaseScript {
    function run() public {
        run(vm.envUint("CHAIN"));
    }

    function run(uint256 chain) public {
        _loadEnv("development", chain);
        _deployChain();
    }

    function _deployChain() internal {
        (,, address[] memory assetsAddr) = _deployWrappedAssets();

        (address reactor,) = _deployAggregator();

        if (PERMIT2.code.length == 0) {
            _mockPermit2();
        }

        vm.startBroadcast(deployerKey);
        ERC20Mock usdcMock = new ERC20Mock{salt: deploySalt}("USD Coin", "USDC", 6);
        usdcMock.mint(minter, 200_000 ether);
        if (minter != burner) usdcMock.mint(minter, 200_000 ether);
        usdcMock.mint(user, 200_000 ether);
        vm.stopBroadcast();
        console2.log("Mock USDC: ", address(usdcMock));

        vm.startBroadcast(minterKey);
        usdcMock.approve(reactor, type(uint256).max);
        usdcMock.approve(PERMIT2, type(uint256).max);
        vm.stopBroadcast();

        if (minter != burner) {
            vm.startBroadcast(burnerKey);
            usdcMock.approve(reactor, type(uint256).max);
            usdcMock.approve(PERMIT2, type(uint256).max);
            vm.stopBroadcast();
        }

        vm.broadcast(userKey);
        usdcMock.approve(PERMIT2, type(uint256).max);

        for (uint256 i; i < assetsAddr.length; ++i) {
            vm.startBroadcast(minterKey);
            IERC20(assetsAddr[i]).approve(reactor, type(uint256).max);
            IERC20(assetsAddr[i]).approve(PERMIT2, type(uint256).max);
            vm.stopBroadcast();
            if (minter != burner) {
                vm.startBroadcast(burnerKey);
                IERC20(assetsAddr[i]).approve(reactor, type(uint256).max);
                IERC20(assetsAddr[i]).approve(PERMIT2, type(uint256).max);
                vm.stopBroadcast();
            }
            vm.startBroadcast(userKey);
            IERC20(assetsAddr[i]).approve(PERMIT2, type(uint256).max);
            vm.stopBroadcast();
        }
    }
}
