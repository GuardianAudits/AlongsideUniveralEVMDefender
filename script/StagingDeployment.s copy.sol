// SPDX-License-Identifier: UNLICENSED
pragma solidity >=0.8.0;

import "script/BaseScript.sol";

import {Script, console2} from "forge-std/Script.sol";

import {ERC20Mock} from "test/Mocks/ERC20Mock.sol";

contract StagingDeploymentScript is BaseScript {
    function run(uint256 chain) public {
        _loadEnv("staging", chain);
        _deployChain();
        _assertRoles();
        _assertMintLimits();
        _assertWhitelistedChains();
    }

    function _deployChain() internal {
        _deployWrappedAssets();
        _deployAggregator();

        vm.broadcast(deployerKey);
        ERC20Mock usdcMock = new ERC20Mock{salt: deploySalt}("USD Coin", "USDC", 6);

        console2.log("Mock USDC: ", address(usdcMock));
    }

    function _assertRoles() internal {
        for (uint256 i; i < assets.length; ++i) {
            WrappedAsset asset = WrappedAsset(assets[i].staging);

            assertTrue(asset.hasRole(asset.MINTER_ROLE(), minter), "Missing minter role");
            assertTrue(asset.hasRole(asset.BURNER_ROLE(), burner), "Missing burner role");
            assertTrue(asset.hasRole(asset.WITNESS_ROLE(), witness), "Missing witness role");
            assertTrue(asset.hasRole(asset.DEFAULT_ADMIN_ROLE(), multisig), "Missing multisig role");
        }
    }

    function _assertMintLimits() internal {
        for (uint256 i; i < assets.length; ++i) {
            WrappedAsset asset = WrappedAsset(assets[i].staging);

            assertEq(asset.mintLimit(minter), 100_000 ether, "Wrong mint limit for minter");
            assertEq(asset.mintLimit(witness), 200_000 ether, "Wrong mint limit for witness");
        }
    }

    function _assertWhitelistedChains() internal {
        for (uint256 i; i < assets.length; ++i) {
            WrappedAsset asset = WrappedAsset(assets[i].staging);
            for (uint256 j; j < supportedChains.length; ++j) {
                assertTrue(asset.chainsWhitelist(supportedChains[j]), "Chain not whitelisted");
            }
        }
    }
}
