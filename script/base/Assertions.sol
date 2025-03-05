// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import {Test, console} from "forge-std/Test.sol";
import "script/base/Types.sol";

import {WrapFactoryV2} from "src/WrappedAssets/WrapFactoryV2.sol";
import {WrappedAssetV2} from "src/WrappedAssets/WrappedAssetV2.sol";
import {UniversalOracle} from "src/Oracle/UniversalOracle.sol";
import {MerchantController} from "src/WrappedAssets/MerchantController.sol";
import {MerchantL2} from "src/Merchant/MerchantL2.sol";

import {UpgradeableBeacon} from "openzeppelin-contracts/proxy/beacon/UpgradeableBeacon.sol";
import {IERC20} from "openzeppelin-contracts/token/ERC20/IERC20.sol";

contract ManualData {
    // Universal Assets
    address public constant UBTC_PROD = 0xF1143f3A8D76f1Ca740d29D5671d365F66C44eD1;

    function getUniversalContracts(Environment environment) public pure returns (UniversalContracts memory universalContracts) {
        if (environment == Environment.Production) return _productionUniversalContracts();
        else if (environment == Environment.Staging) return _stagingUniversalContracts();
        else if (environment == Environment.Development) return _developmentUniversalContracts();
        else revert("Invalid environment");
    }

    function _productionUniversalContracts() internal pure returns (UniversalContracts memory universalContracts) {
        return UniversalContracts({
            factory: address(0),
            beacon: address(0),
            reactor: address(0),
            quoter: address(0),
            oracle: address(0),
            merchantController: address(0)
        });
    }

    function _stagingUniversalContracts() internal pure returns (UniversalContracts memory) {
        return UniversalContracts({
            factory: address(0),
            beacon: address(0),
            reactor: address(0),
            quoter: address(0),
            oracle: address(0),
            merchantController: address(0)
        });
    }

    function _developmentUniversalContracts() internal pure returns (UniversalContracts memory) {
        return UniversalContracts({
            factory: address(0),
            beacon: address(0),
            reactor: address(0),
            quoter: address(0),
            oracle: address(0),
            merchantController: address(0)
        });
    }

    function getExternalContracts(Environment environment, UniversalChain chain) public pure returns (ExternalContracts memory externalContracts) {
        if (environment == Environment.Production) return _productionExternalContracts(chain);
        else if (environment == Environment.Staging) return _stagingExternalContracts(chain);
        else if (environment == Environment.Development) return _developmentExternalContracts(chain);
        else revert("Invalid environment");
    }

    function _productionExternalContracts(UniversalChain chain) internal pure returns (ExternalContracts memory externalContracts) {
        if (chain == UniversalChain.Ethereum) return ExternalContracts({
            usdc: address(0),
            socket: address(0),
            sequencerUpTimeFeed: address(0)
        });
        else if (chain == UniversalChain.Arbitrum) return ExternalContracts({
            usdc: address(0),
            socket: address(0),
            sequencerUpTimeFeed: address(0)
        });
        else if (chain == UniversalChain.Base) return ExternalContracts({
            usdc: address(0),
            socket: address(0),
            sequencerUpTimeFeed: address(0)
        });
        else if (chain == UniversalChain.Avalanche) return ExternalContracts({
            usdc: address(0),
            socket: address(0),
            sequencerUpTimeFeed: address(0)
        });
        else if (chain == UniversalChain.Polygon) return ExternalContracts({
            usdc: address(0),
            socket: address(0),
            sequencerUpTimeFeed: address(0)
        });
        else if (chain == UniversalChain.World) return ExternalContracts({
            usdc: address(0),
            socket: address(0),
            sequencerUpTimeFeed: address(0)
        });
        else revert("Invalid chain");
    }

    function _stagingExternalContracts(UniversalChain chain) internal pure returns (ExternalContracts memory externalContracts) {
        if (chain == UniversalChain.Arbitrum) return ExternalContracts({
            usdc: address(0),
            socket: address(0),
            sequencerUpTimeFeed: address(0)
        });
        else if (chain == UniversalChain.Base) return ExternalContracts({
            usdc: address(0),
            socket: address(0),
            sequencerUpTimeFeed: address(0)
        });
        else if (chain == UniversalChain.Avalanche) return ExternalContracts({
            usdc: address(0),
            socket: address(0),
            sequencerUpTimeFeed: address(0)
        });
        else if (chain == UniversalChain.Polygon) return ExternalContracts({
            usdc: address(0),
            socket: address(0),
            sequencerUpTimeFeed: address(0)
        });
        else if (chain == UniversalChain.World) return ExternalContracts({
            usdc: address(0),
            socket: address(0),
            sequencerUpTimeFeed: address(0)
        });
        else revert("Invalid chain");
    }

    function _developmentExternalContracts(UniversalChain chain) internal pure returns (ExternalContracts memory externalContracts) {
        if (chain == UniversalChain.Arbitrum) return ExternalContracts({
            usdc: address(0),
            socket: address(0),
            sequencerUpTimeFeed: address(0)
        });
        else if (chain == UniversalChain.Base) return ExternalContracts({
            usdc: address(0),
            socket: address(0),
            sequencerUpTimeFeed: address(0)
        });
        else if (chain == UniversalChain.Avalanche) return ExternalContracts({
            usdc: address(0),
            socket: address(0),
            sequencerUpTimeFeed: address(0)
        });
        else if (chain == UniversalChain.Polygon) return ExternalContracts({
            usdc: address(0),
            socket: address(0),
            sequencerUpTimeFeed: address(0)
        });
        else if (chain == UniversalChain.World) return ExternalContracts({
            usdc: address(0),
            socket: address(0),
            sequencerUpTimeFeed: address(0)
        });
        else revert("Invalid chain");
    }

    function getAssets(Environment environment) public pure returns (Asset[] memory assets) {
        if (environment == Environment.Production) return _productionAssets();
        else if (environment == Environment.Staging) return _stagingAssets();
        else if (environment == Environment.Development) return _developmentAssets();
        else revert("Invalid environment");
    }

    function _productionAssets() internal pure returns (Asset[] memory assets) {
        assets = new Asset[](0);
        return assets;
    }

    function _stagingAssets() internal pure returns (Asset[] memory assets) {
        assets = new Asset[](0);
        return assets;
    }

    function _developmentAssets() internal pure returns (Asset[] memory assets) {
        assets = new Asset[](0);
        return assets;
    }

    function getMerchantControllerActors(Environment environment, UniversalChain chain) public pure returns (Actor[] memory actors) {
        if (environment == Environment.Production) return _productionMCActors(chain);
        else if (environment == Environment.Staging) return _stagingMCActors(chain);
        else if (environment == Environment.Development) return _developmentMCActors(chain);
        else revert("Invalid environment");
    }

    function _productionMCActors(UniversalChain chain) internal pure returns (Actor[] memory actors) {
        actors = new Actor[](0);
        return actors;
    }

    function _stagingMCActors(UniversalChain chain) internal pure returns (Actor[] memory actors) {
        actors = new Actor[](0);
        return actors;
    }

    function _developmentMCActors(UniversalChain chain) internal pure returns (Actor[] memory actors) {
        actors = new Actor[](0);

        return actors;
    }

    function getMerchants(Environment environment, UniversalChain chain) public pure returns (Merchant[] memory merchants) {
        if (environment == Environment.Production) return _productionMerchants(chain);
        else if (environment == Environment.Staging) return _stagingMerchants(chain);
        else if (environment == Environment.Development) return _developmentMerchants(chain);
        else revert("Invalid environment");
    }

    function _productionMerchants(UniversalChain chain) internal pure returns (Merchant[] memory merchants) {
        merchants = new Merchant[](0);
        return merchants;
    }

    function _stagingMerchants(UniversalChain chain) internal pure returns (Merchant[] memory merchants) {
        merchants = new Merchant[](0);
        return merchants;
    }

    function _developmentMerchants(UniversalChain chain) internal pure returns (Merchant[] memory merchants) {
        merchants = new Merchant[](0);
        return merchants;
    }
}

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

            assertEq(feedType, uint8(asset.feedType) + 1, string.concat("Feed type mismatch for asset ", asset.name));
            assertEq(oracleData, asset.feed, string.concat("Feed data mismatch for asset ", asset.name));

            if (asset.feedType == FeedType.Manual) {
                _assertOraclePrice(oracle, asset);
            }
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

    function _assertUniversalContracts(UniversalContracts memory expected, UniversalContracts memory actual) internal view {
        assertEq(expected.factory, actual.factory, "Factory mismatch");
        assertEq(expected.beacon, actual.beacon, "Beacon mismatch");
        assertEq(expected.oracle, actual.oracle, "Oracle mismatch");
        assertEq(expected.merchantController, actual.merchantController, "MerchantController mismatch");
    }

    function _assertExternalContracts(ExternalContracts memory expected, ExternalContracts memory actual) internal view {
        assertEq(expected.usdc, actual.usdc, "USDC mismatch");
        assertEq(expected.socket, actual.socket, "Socket mismatch");
        assertEq(expected.sequencerUpTimeFeed, actual.sequencerUpTimeFeed, "Sequencer Up Time Feed mismatch");
    }

    function _assertMerchantsAddresses(Merchant[] memory expected, MerchantL2[] memory actual) internal view {
        for (uint256 i = 0; i < expected.length; i++) {
            assertEq(expected[i].merchantAddr, address(actual[i]), "Merchant address mismatch");
        }
    }

    function _assertMerchants(Merchant[] memory merchants, UniversalContracts memory universalContracts) internal view {
        for (uint256 i = 0; i < merchants.length; i++) {
            Merchant memory merchant = merchants[i];

            _assertControllerForMerchant(merchant, universalContracts.merchantController);
        }
    }
    
    function _assertControllerForMerchant(Merchant memory merchant, address controller) internal view {
        assertEq(address(MerchantL2(merchant.merchantAddr).controller()), controller, "Merchant controller mismatch");
    }

    function _assertAssetsAddress(Asset[] memory expected, Asset[] memory actual) internal view {
        for (uint256 i = 0; i < expected.length; i++) {
            assertEq(expected[i].assetAddr, actual[i].assetAddr, "Asset address mismatch");
        }
    }

    function _assertTransfer(Asset[] memory assets) internal {
        address mockUser1 = makeAddr("Mock User 1");
        address mockUser2 = makeAddr("Mock User 2");

        for(uint256 i; i < assets.length; ++i) {
            WrappedAssetV2 asset = WrappedAssetV2(assets[i].assetAddr);

            deal(address(asset), mockUser1, 1000 ether);

            assertEq(asset.balanceOf(mockUser1), 1000 ether);

            vm.prank(mockUser1);
            IERC20(assets[i].assetAddr).transfer(mockUser2, 1000 ether);

            assertEq(asset.balanceOf(mockUser1), 0 ether);
            assertEq(asset.balanceOf(mockUser2), 1000 ether);
        }
    }

    function _assertMintAndBurn(Asset[] memory assets, address merchantController) internal {
        address mockUser = makeAddr("Mock User");

        for(uint256 i; i < assets.length; ++i) {
            WrappedAssetV2 asset = WrappedAssetV2(assets[i].assetAddr);

            vm.prank(merchantController);
            asset.mint(mockUser, 1000 ether);

            assertEq(asset.balanceOf(mockUser), 1000 ether, "Balance after minting");

            vm.prank(merchantController);
            asset.burn(mockUser, 1000 ether);

            assertEq(asset.balanceOf(mockUser), 0, "Balance after burning");
        }
    }

    function _assertBlacklist(Asset[] memory assets, address multisig) internal {
        address mockUser = makeAddr("Mock Blacklisted User");

        for(uint256 i; i < assets.length; ++i) {
            WrappedAssetV2 asset = WrappedAssetV2(assets[i].assetAddr);

            vm.startPrank(multisig);
            asset.grantRole(asset.RESPONDER_ROLE(), multisig);
            asset.setUserBlacklist(mockUser, true);
            vm.stopPrank();

            assertTrue(asset.getUserBlacklist(mockUser), "User should be blacklisted");
        }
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
        assertEq(price, uint256(uint248(asset.feed)), string.concat("Oracle price mismatch for asset ", asset.name));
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
