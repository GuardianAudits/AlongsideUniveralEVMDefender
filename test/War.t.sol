pragma solidity ^0.8.20;
import {WrappedAsset} from "src/WrappedAsset.sol";

import {Test} from "forge-std/Test.sol";
contract WarTest is Test {
    function setUp() public {
        vm.createSelectFork("http://127.0.0.1:9001");
    }

    function testNewTransaction() public {
        address admin = 0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266;
        vm.startPrank(admin);
        WrappedAsset wrappedAsset = WrappedAsset(
            0x5c8708fB8889619847d5a9e21497688ef0206C38
        );
        require(
            wrappedAsset.hasRole(wrappedAsset.MINTER_ROLE(), admin),
            "MINTER_ROLE not set"
        );
        // require(
        //     wrappedAsset.hasRole(wrappedAsset.MINTER_ROLE(), msg.sender),
        //     "MINTER_ROLE not set on sender"
        // );
        wrappedAsset.mint(
            10000000000000000,
            123978123872312,
            hex"81ce14b879ba7710bae48fbda70b0980ff9dd8231ddff16506f107307a9e866a79b73f0ac40486d0137efc250ba5a5eac1b8420bc3ec4d9e6b1e2a19487663ac1c"
        );
        vm.stopPrank();
    }
}
