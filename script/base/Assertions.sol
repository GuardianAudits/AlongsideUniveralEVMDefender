// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import {Test, console} from "forge-std/Test.sol";
import {UniversalContracts, Actor, Asset, FeedType} from "script/base/Types.sol";

import {WrapFactoryV2} from "src/WrappedAssets/WrapFactoryV2.sol";
import {WrappedAssetV2} from "src/WrappedAssets/WrappedAssetV2.sol";
import {UniversalOracle} from "src/Oracle/UniversalOracle.sol";
import {MerchantController} from "src/WrappedAssets/MerchantController.sol";

import {UpgradeableBeacon} from "openzeppelin-contracts/proxy/beacon/UpgradeableBeacon.sol";

contract Assertions is Test {
    function _assertContractsOwnership(UniversalContracts memory universalContracts, address expectedOwner) internal view {
        _assertFactoryOwnership(universalContracts.factory, expectedOwner);
        _assertBeaconOwnership(universalContracts.beacon, expectedOwner);
        _assertOracleOwnership(universalContracts.oracle, expectedOwner);
        _assertMerchantControllerOwnership(universalContracts.merchantController, expectedOwner);
    }

    function _assertOracleFeeds(address oracle, Asset[] memory assets) internal view {
        for (uint256 i = 0; i < assets.length; i++) {
            Asset memory asset = assets[i];

            (uint8 feedType, bytes31 oracleData) = UniversalOracle(oracle).getFeed(asset.assetAddr);

            assertEq(feedType, uint8(asset.feedType) + 1, "Feed type mismatch");
            assertEq(oracleData, asset.feed, "Feed data mismatch");

            if (asset.feedType == FeedType.Manual) {
                _assertOraclePrice(oracle, asset);
            }
        }
    }

    function _printPrices(address oracle, Asset[] memory assets) internal view {
        console.log("-- Printing oracle prices for testing purposes --\n");

        for (uint256 i = 0; i < assets.length; i++) {
            Asset memory asset = assets[i];
            uint256 price = UniversalOracle(oracle).getLatestPrice(asset.assetAddr);
            console.log("Price for %s: %s", asset.symbol, price);
        }
    }

    function _assertMerchantControllerOperators(address merchantController, Actor[] memory actors) internal view {
        for (uint256 i = 0; i < actors.length; i++) {
            Actor memory actor = actors[i];
            _assertMerchantControllerLimit(merchantController, actor.account, actor.limit);
            for (uint256 j = 0; j < actor.roles.length; j++) {
                _assertMerchantControllerRole(merchantController, actor.account, actor.roles[j]);
            }
        }
    }

    function _assertMerchantControllerAssets(address merchantController, Asset[] memory assets) internal view {
        for (uint256 i = 0; i < assets.length; i++) {
            Asset memory asset = assets[i];
            _assertMerchantControllerAssetWhitelisted(merchantController, asset.assetAddr);
        }
    }

    function _assertImplementationMerchantController(address implementation, address merchantController) internal view {
        assertEq(WrappedAssetV2(implementation).MERCHANT_CONTROLLER(), merchantController, "MerchantController mismatch");
    }

    function _assertFactoryOwnership(address factory, address expectedOwner) private view {
        address factoryOwner = WrapFactoryV2(factory).owner();
        address pendingOwner = WrapFactoryV2(factory).pendingOwner();
        assertTrue(factoryOwner == expectedOwner || pendingOwner == expectedOwner, "Factory owner mismatch");
    }

    function _assertBeaconOwnership(address beacon, address expectedOwner) private view {
        address beaconOwner = UpgradeableBeacon(beacon).owner();
        assertEq(beaconOwner, expectedOwner, "Beacon owner mismatch");
    }

    function _assertOracleOwnership(address oracle, address expectedOwner) private view {
        address oracleOwner = UniversalOracle(oracle).owner();
        address pendingOwner = UniversalOracle(oracle).pendingOwner();
        assertTrue(oracleOwner == expectedOwner || pendingOwner == expectedOwner, "Oracle owner mismatch");
    }

    function _assertMerchantControllerOwnership(address merchantController, address expectedOwner) private view {
        bytes32 role = MerchantController(merchantController).DEFAULT_ADMIN_ROLE();
        bool hasRole = MerchantController(merchantController).hasRole(role, expectedOwner);
        assertTrue(hasRole, "MerchantController owner mismatch");
    }

    function _assertOraclePrice(address oracle, Asset memory asset) private view {
        uint256 price = UniversalOracle(oracle).getLatestPrice(asset.assetAddr);
        assertEq(price, uint256(uint248(asset.feed)), "Oracle price mismatch");
    }

    function _assertMerchantControllerLimit(address merchantController, address account, uint256 limit) private view {
        assertEq(MerchantController(merchantController).mintLimit(account), limit, "MerchantController limit mismatch");
    }

    function _assertMerchantControllerRole(address merchantController, address account, bytes32 role) private view {
        bool hasRole = MerchantController(merchantController).hasRole(role, account);
        assertTrue(hasRole, "MerchantController role mismatch");
    }

    function _assertMerchantControllerAssetWhitelisted(address merchantController, address asset) private view {
        bool isWhitelisted = MerchantController(merchantController).assetsWhitelist(asset);
        assertTrue(isWhitelisted, "Asset not whitelisted on MerchantController ");
    }
}
