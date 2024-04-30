// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.20;

import {Ownable2Step, Ownable} from "openzeppelin-contracts/contracts/access/Ownable2Step.sol";
import {UpgradeableBeacon} from "openzeppelin-contracts/contracts/proxy/beacon/UpgradeableBeacon.sol";
import {BeaconProxy} from "openzeppelin-contracts/contracts/proxy/beacon/BeaconProxy.sol";

contract WrapFactory is Ownable2Step {
    UpgradeableBeacon public immutable beacon;

    constructor(address implementation, address multisig) Ownable(multisig) {
        beacon = new UpgradeableBeacon(implementation, msg.sender);
    }

    function deployBeaconProxy(string memory name, string memory symbol, bytes32 _salt)
        external
        onlyOwner
        returns (address)
    {
        bytes memory data = abi.encodeWithSignature("initialize(string,string,address)", name, symbol, owner());
        return address(new BeaconProxy{salt: _salt}(address(beacon), data));
    }
}
