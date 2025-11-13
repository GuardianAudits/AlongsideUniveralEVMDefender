// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {Test} from "forge-std/Test.sol";

import {UniversalJITOracle} from "src/v4-hook/UniversalJITOracle.sol";
import {MockMerchantController} from "../mocks/MockMerchantController.sol";

import {IMinimalJITOracle} from "src/v4-hook/interfaces/IMinimalJITOracle.sol";
import {IMinimalMerchantController} from "src/v4-hook/interfaces/IMinimalMerchantController.sol";

contract UniversalDeployers is Test {
    int24 public constant TICK_SPACING = 10;
    int24 public constant MAX_DELTA_TICK = 120;

    address public immutable ORACLE_REPORTER_ADDRESS;

    UniversalJITOracle universalOracle;
    IMinimalMerchantController merchantController;

    constructor() {
        ORACLE_REPORTER_ADDRESS = makeAddr("ORACLE_REPORTER");
    }

    function deployUniversalOracle(address hookAddress) internal {
        UniversalJITOracle oracle = new UniversalJITOracle(hookAddress, MAX_DELTA_TICK, uint24(uint24(TICK_SPACING)));
        universalOracle = oracle;

        oracle.grantRole(oracle.ORACLE_REPORTER_ROLE(), ORACLE_REPORTER_ADDRESS);
    }

    function deployMerchantController() internal {
        merchantController = IMinimalMerchantController(address(new MockMerchantController()));
    }

    function _oracleInterface() internal view returns (IMinimalJITOracle) {
        return IMinimalJITOracle(address(universalOracle));
    }
}
