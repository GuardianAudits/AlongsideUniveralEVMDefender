// SPDX-License-Identifier: UNLICENSED
pragma solidity >=0.8.0;

import "script/BaseScript.sol";

import {Script, console2} from "forge-std/Script.sol";

import {ERC20Mock} from "test/Mocks/ERC20Mock.sol";
import {IERC20} from "openzeppelin-contracts/token/ERC20/IERC20.sol";

contract DevDeploymentScript is BaseScript {
    address minter;
    address burner;
    address user;

    uint256 minterKey;
    uint256 burnerKey;
    uint256 userKey;

    function run() public {
        run(vm.envUint("CHAIN"));
    }

    function run(uint256 chain) public {
        console2.logBytes32(0x0);
        console2.logBytes32(keccak256(abi.encodePacked("MINTER_ROLE")));
        console2.logBytes32(keccak256(abi.encodePacked("BURNER_ROLE")));
        console2.logBytes32(keccak256(abi.encodePacked("WITNESS_ROLE")));

        _loadEnv("development", chain);

        minterKey = vm.envUint("MERCHANT_KEY");
        burnerKey = vm.envUint("MERCHANT_KEY");
        userKey = vm.envUint("USER_KEY");

        minter = vm.addr(minterKey);
        burner = vm.addr(burnerKey);
        user = vm.addr(userKey);

        (address reactor,) = _deployAggregator();
        (,, address[] memory assetsAddr) = _deployWrappedAssets();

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
        usdcMock.approve(reactor, type(uint256).max);
        usdcMock.approve(PERMIT2, type(uint256).max);
        vm.stopBroadcast();

        if (minter != burner) {
            vm.startBroadcast(burnerKey);
            usdcMock.mint(burner, 200_000 ether);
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

        _assertRolesAndLimit();
        _assertWhitelistedChains();
    }

    function _mockPermit2() internal {
        bytes memory bytecode = vm.getDeployedCode("lib/UniswapX/lib/permit2/out/Permit2.sol/Permit2.json");

        vm.rpc(
            "anvil_setCode", string(abi.encodePacked('["', vm.toString(PERMIT2), '", "', vm.toString(bytecode), '"]'))
        );
    }

    function _assertRolesAndLimit() internal view {
        for (uint256 i; i < assets.length; ++i) {
            WrappedAsset asset = WrappedAsset(assets[i].development);

            for (uint256 j; j < actors.length; ++j) {
                for (uint256 k; k < roles[actors[j]].length; ++k) {
                    assertTrue(asset.hasRole(roles[actors[j]][k], actors[j]), "Missing role");

                    if (roles[actors[j]][k] == asset.MINTER_ROLE() || roles[actors[j]][k] == asset.WITNESS_ROLE()) {
                        bytes32 symbolHash = keccak256(abi.encodePacked(assets[i].symbol));
                        assertEq(asset.mintLimit(actors[j]), limits[actors[j]][symbolHash], "Wrong mint limit");
                    }
                }
            }
        }
    }

    function _assertWhitelistedChains() internal view {
        for (uint256 i; i < assets.length; ++i) {
            WrappedAsset asset = WrappedAsset(assets[i].development);
            for (uint256 j; j < supportedChains.length; ++j) {
                assertTrue(asset.chainsWhitelist(supportedChains[j]), "Chain not whitelisted");
            }
        }
    }
}
