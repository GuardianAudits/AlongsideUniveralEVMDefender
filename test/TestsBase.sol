// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.20;

import {Test} from "forge-std/Test.sol";

import {WrapFactory} from "src/WrapFactory.sol";
import {WrappedAsset} from "src/WrappedAsset.sol";

contract TestsBase is Test {
//     address public immutable MULTISIG = makeAddr("MULTISIG");

//     WrapFactory public factory;

//     function setUp() public virtual {
//         _deployFactory();
//     }

//     function _deployFactory() internal {
//         WrappedAsset implementation = new WrappedAsset();
//         factory = new WrapFactory(address(implementation), MULTISIG);
//     }

//     function _deployNewAsset(
//         string memory name,
//         string memory symbol
//     ) internal returns (address) {
//         bytes32 salt = keccak256(abi.encodePacked(name, symbol));

//         vm.prank(MULTISIG);
//         return factory.deployBeaconProxy(name, symbol, salt);
//     }
}
