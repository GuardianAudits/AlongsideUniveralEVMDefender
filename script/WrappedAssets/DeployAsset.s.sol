// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.0;

import "script/BaseScript.sol";

import {WrapFactory} from "src/WrappedAssets/WrapFactory.sol";

contract DeployAssetScript is BaseScript {
    function run(
        address _factory,
        string memory name,
        string memory symbol
    ) public returns (address asset) {
        require(_factory != address(0), "Zero Address");

        WrapFactory factory = WrapFactory(_factory);

        vm.broadcast(multisigKey);
        asset = factory.deployBeaconProxy(name, symbol);

        console2.log(name, "address: ", asset);
    }
}
