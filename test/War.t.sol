pragma solidity ^0.8.20;
import {WrappedAsset} from "src/WrappedAsset.sol";

import {Test, console2} from "forge-std/Test.sol";
import {ECDSA} from "openzeppelin-contracts/contracts/utils/cryptography/ECDSA.sol";

contract WarTest is Test {
    function setUp() public {
        vm.createSelectFork("http://127.0.0.1:9001");
    }
}
