// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {Test} from "forge-std/Test.sol";

import {HookOracle} from "src/Oracle/HookOracle.sol";
import {MockMerchantController} from "../mocks/MockMerchantController.sol";

import {IJITOracle} from "src/Oracle/IJITOracle.sol";
import {IMerchantController} from "src/interfaces/IMerchantController.sol";

contract UniversalDeployers is Test {
    int24 public constant TICK_SPACING = 10;
    int24 public constant MAX_DELTA_TICK = 120;

    address public immutable ORACLE_REPORTER_ADDRESS;

    HookOracle universalOracle;
    IMerchantController merchantController;

    constructor() {
        ORACLE_REPORTER_ADDRESS = makeAddr("ORACLE_REPORTER");
    }

    function deployUniversalOracle(address hookAddress) internal {
        HookOracle oracle = new HookOracle(hookAddress, MAX_DELTA_TICK, uint24(uint24(TICK_SPACING)));
        universalOracle = oracle;

        oracle.grantRole(oracle.ORACLE_REPORTER_ROLE(), ORACLE_REPORTER_ADDRESS);
    }

    function deployMerchantController() internal {
        merchantController = IMerchantController(address(new MockMerchantController()));
    }

    function _oracleInterface() internal view returns (IJITOracle) {
        return IJITOracle(address(universalOracle));
    }
}
