// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.20;

import {Ownable2Step, Ownable} from "openzeppelin-contracts/access/Ownable2Step.sol";
import {UpgradeableBeacon} from "openzeppelin-contracts/proxy/beacon/UpgradeableBeacon.sol";
import {BeaconProxy} from "openzeppelin-contracts/proxy/beacon/BeaconProxy.sol";
import {WrappedAsset} from "./WrappedAsset.sol";

contract WrapFactory is Ownable2Step {
    UpgradeableBeacon public immutable beacon;

    constructor(address implementation, address multisig) Ownable(multisig) {
        beacon = new UpgradeableBeacon(implementation, multisig);
    }

    function deployBeaconProxy(
        string memory name,
        string memory symbol,
        address multisig,
        WrappedAsset.Operator[] calldata operators,
        uint256[] calldata chains
    ) external onlyOwner returns (address) {
        bytes32 _salt = keccak256(abi.encodePacked(name, symbol));

        bytes memory data =
            abi.encodeWithSelector(WrappedAsset.initialize.selector, name, symbol, multisig, operators, chains);
        return address(new BeaconProxy{salt: _salt}(address(beacon), data));
    }
}
