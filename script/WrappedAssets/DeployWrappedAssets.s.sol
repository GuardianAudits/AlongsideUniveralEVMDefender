// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.0;

import "script/BaseScript.sol";

import {AssetsHelper, Asset} from "script/Config.sol";
import {DeployFactoryScript} from "./DeployFactory.s.sol";
import {DeployAssetScript} from "./DeployAsset.s.sol";

contract DeployWrappedAssetsScript is BaseScript {
    function run(address multisig) public returns (address factoryAddr, address beacon, Asset[] memory assets) {
        DeployFactoryScript factoryScript = new DeployFactoryScript();
        DeployAssetScript assetScript = new DeployAssetScript();

        (factoryAddr, beacon) = factoryScript.run(multisig);

        AssetsHelper assetsHelper = new AssetsHelper(factoryAddr, beacon, multisig);
        assets = assetsHelper.getAssets();

        uint256 length = assets.length;

        for (uint256 i; i < length; ++i) {
            address asset = assetScript.run(factoryAddr, assets[i].name, assets[i].symbol);
            require(asset == assets[i].deployedAddress, "Asset address mimatch");
        }
    }
}
