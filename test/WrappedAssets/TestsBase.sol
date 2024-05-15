// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.20;

import {Test, console2} from "forge-std/Test.sol";

import {DevDeploymentScript} from "script/DevDeployment.s.sol";

contract TestsBase is Test, DevDeploymentScript {
    function setUp() public virtual {
        run();
    }
}
