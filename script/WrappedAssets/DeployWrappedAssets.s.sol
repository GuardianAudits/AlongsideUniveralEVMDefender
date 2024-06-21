// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.0;

import "script/BaseScript.sol";

import {DeployFactoryScript} from "./DeployFactory.s.sol";
import {DeployAssetScript} from "./DeployAsset.s.sol";
import {WrappedAsset} from "src/WrappedAssets/WrappedAsset.sol";

contract DeployWrappedAssetsScript is BaseScript {
    function run() public returns (address factoryAddr, address beacon, address[] memory assetsAddr) {
        return _deployWrappedAssets();
    }
}
