// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.20;

import {Ownable2Step, Ownable} from "openzeppelin-contracts/access/Ownable2Step.sol";
import {UpgradeableBeacon} from "openzeppelin-contracts/proxy/beacon/UpgradeableBeacon.sol";
import {BeaconProxy} from "openzeppelin-contracts/proxy/beacon/BeaconProxy.sol";
import {WrappedAssetV2} from "./WrappedAssetV2.sol";

contract WrapFactoryV2 is Ownable2Step {
    error ZeroAddress();

    UpgradeableBeacon public immutable beacon;

    constructor(UpgradeableBeacon _beacon, address multisig) Ownable(multisig) {
        if (address(_beacon) == address(0)) revert ZeroAddress();
        beacon = _beacon;
    }

    function deployBeaconProxy(string memory name, string memory symbol, address multisig)
        external
        onlyOwner
        returns (address)
    {
        if (multisig == address(0)) revert ZeroAddress();

        bytes32 _salt = keccak256(abi.encodePacked(name, symbol));

        bytes memory data = abi.encodeWithSelector(WrappedAssetV2.initialize.selector, name, symbol, multisig);
        return address(new BeaconProxy{salt: _salt}(address(beacon), data));
    }
}
