// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.0;

import "script/BaseScript.sol";

contract DeployAssetScript is BaseScript {
    function run(
        address factory,
        string memory name,
        string memory symbol,
        WrappedAsset.Operator[] calldata operators,
        uint256[] calldata chains
    ) public returns (address asset) {
        return _deployAsset(factory, name, symbol, operators, chains);
    }
}
