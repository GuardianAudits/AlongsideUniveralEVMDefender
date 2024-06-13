// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.0;

import "script/BaseScript.sol";

import {WrappedAsset} from "src/WrappedAssets/WrappedAsset.sol";
import {WrapFactory} from "src/WrappedAssets/WrapFactory.sol";

contract DeployFactoryScript is BaseScript {
    function run() public returns (address factoryAddr, address beacon) {
        return _deployFactory();
    }
}
