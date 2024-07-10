// SPDX-License-Identifier: UNLICENSED
pragma solidity >=0.8.0;

import "script/BaseScript.sol";

import {Script, console2} from "forge-std/Script.sol";

import {ERC20Mock} from "test/Mocks/ERC20Mock.sol";
import {IERC20} from "openzeppelin-contracts/token/ERC20/IERC20.sol";

contract DevDeploymentScript is BaseScript {
    address knownMerchant = address(0x1e95aCCf28e32090D7CD2501362E1E5b7Fb6F577);
    address knownWitness = address(0x701fbB21fBdc05F0651a8eBaE3C384172BA7ECe2);
    address knownAdmin = address(0xCff845E47CB55Bd611cC4517a80e9CB571aDc5b0);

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

        minterKey = 0x49ae9d5750ee8551a67587949012b47f1191c659dc09be629d0e4592b3262226;
        burnerKey = 0x49ae9d5750ee8551a67587949012b47f1191c659dc09be629d0e4592b3262226;
        userKey = 0x5a82e6f494ed31063b44da8c22ec3ab7bf9a99c0c9ebee95211435e88a9e1042;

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
        _manuallyAssertRoles();
        _manuallyAssertLimits();
        _manuallyAssertChains(chain);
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

    function _manuallyAssertRoles() internal {
        for (uint256 i; i < assets.length; ++i) {
            WrappedAsset asset = WrappedAsset(assets[i].development);

            assertTrue(asset.hasRole(asset.MINTER_ROLE(), knownMerchant), "Missing minter role");
            assertTrue(asset.hasRole(asset.BURNER_ROLE(), knownMerchant), "Missing burner role");
            assertTrue(asset.hasRole(asset.WITNESS_ROLE(), knownWitness), "Missing witness role");
            assertTrue(asset.hasRole(asset.DEFAULT_ADMIN_ROLE(), knownAdmin), "Missing multisig role");
        }
    }

    function _manuallyAssertLimits() internal {
        for (uint256 i; i < assets.length; ++i) {
            WrappedAsset asset = WrappedAsset(assets[i].development);
            bytes32 symbolHash = keccak256(abi.encodePacked(assets[i].symbol));
            if (symbolHash == keccak256(abi.encodePacked("uBTC"))) {
                assertEq(asset.mintLimit(knownMerchant), 100001000000000000000000, "Wrong mint limit for minter");
                assertEq(asset.mintLimit(knownWitness), 100001000000000000000000, "Wrong mint limit for witness");
            } else if (symbolHash == keccak256(abi.encodePacked("uSOL"))) {
                assertEq(asset.mintLimit(knownMerchant), 100002000000000000000000, "Wrong mint limit for minter");
                assertEq(asset.mintLimit(knownWitness), 100002000000000000000000, "Wrong mint limit for witness");
            } else if (symbolHash == keccak256(abi.encodePacked("uETH"))) {
                assertEq(asset.mintLimit(knownMerchant), 100003000000000000000000, "Wrong mint limit for minter");
                assertEq(asset.mintLimit(knownWitness), 100003000000000000000000, "Wrong mint limit for witness");
            } else if (symbolHash == keccak256(abi.encodePacked("uXRP"))) {
                assertEq(asset.mintLimit(knownMerchant), 100003000000000000000000, "Wrong mint limit for minter");
                assertEq(asset.mintLimit(knownWitness), 100003000000000000000000, "Wrong mint limit for witness");
            } else if (symbolHash == keccak256(abi.encodePacked("uADA"))) {
                assertEq(asset.mintLimit(knownMerchant), 100004000000000000000000, "Wrong mint limit for minter");
                assertEq(asset.mintLimit(knownWitness), 100004000000000000000000, "Wrong mint limit for witness");
            } else if (symbolHash == keccak256(abi.encodePacked("uDOGE"))) {
                assertEq(asset.mintLimit(knownMerchant), 100005000000000000000000, "Wrong mint limit for minter");
                assertEq(asset.mintLimit(knownWitness), 100005000000000000000000, "Wrong mint limit for witness");
            } else if (symbolHash == keccak256(abi.encodePacked("uDOT"))) {
                assertEq(asset.mintLimit(knownMerchant), 100006000000000000000000, "Wrong mint limit for minter");
                assertEq(asset.mintLimit(knownWitness), 100006000000000000000000, "Wrong mint limit for witness");
            } else if (symbolHash == keccak256(abi.encodePacked("uNEAR"))) {
                assertEq(asset.mintLimit(knownMerchant), 100007000000000000000000, "Wrong mint limit for minter");
                assertEq(asset.mintLimit(knownWitness), 100007000000000000000000, "Wrong mint limit for witness");
            } else if (symbolHash == keccak256(abi.encodePacked("uLTC"))) {
                assertEq(asset.mintLimit(knownMerchant), 100008000000000000000000, "Wrong mint limit for minter");
                assertEq(asset.mintLimit(knownWitness), 100008000000000000000000, "Wrong mint limit for witness");
            } else if (symbolHash == keccak256(abi.encodePacked("uBCH"))) {
                assertEq(asset.mintLimit(knownMerchant), 100009000000000000000000, "Wrong mint limit for minter");
                assertEq(asset.mintLimit(knownWitness), 100009000000000000000000, "Wrong mint limit for witness");
            } else if (symbolHash == keccak256(abi.encodePacked("uALGO"))) {
                assertEq(asset.mintLimit(knownMerchant), 100010000000000000000000, "Wrong mint limit for minter");
                assertEq(asset.mintLimit(knownWitness), 100010000000000000000000, "Wrong mint limit for witness");
            }
        }
    }

    function _manuallyAssertChains(uint256 currentChain) internal {
        uint256[4] memory chains = [uint256(4216142), uint256(845321), uint256(431133), uint256(800011)];
        for (uint256 i; i < assets.length; ++i) {
            WrappedAsset asset = WrappedAsset(assets[i].development);
            for (uint256 j; j < chains.length; ++j) {
                if (chains[j] != currentChain) {
                    console2.log("checking whitelist");
                    console2.log(chains[j]);
                    console2.log(asset.chainsWhitelist(chains[j]));
                    assertTrue(asset.chainsWhitelist(chains[j]), "Chain not whitelisted");
                }
            }
            assertFalse(asset.chainsWhitelist(9999), "Wrong chain whitelisted");
        }
    }
}
