// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {OracleReport} from "src/v4-hook/interfaces/IMinimalJITOracle.sol";

library HookInvariants {
    function assertOracleRangeInvariant(int24 tickSpacing, OracleReport memory rpt) internal pure {
        require(tickSpacing > 0, "tickSpacing must be positive");

        int24 lowerBound = rpt.jitLowerTick - int24(uint24(rpt.jitLowerRange));
        int24 upperBound = rpt.jitUpperTick + int24(uint24(rpt.jitUpperRange));

        require(lowerBound < upperBound, "lower bound must be below upper bound");
        require(rpt.jitLowerTick < rpt.jitUpperTick, "jitLowerTick must be < jitUpperTick");

        if (rpt.jitLowerRange == 0) {
            require(lowerBound == rpt.jitLowerTick, "collapsed lower range mismatch");
        } else {
            require(_isAligned(lowerBound, tickSpacing), "lower bound must align");
            require(rpt.jitLowerTick > lowerBound, "jitLowerTick must be inside range");
        }

        if (rpt.jitUpperRange == 0) {
            require(upperBound == rpt.jitUpperTick, "collapsed upper range mismatch");
        } else {
            require(_isAligned(upperBound, tickSpacing), "upper bound must align");
            require(rpt.jitUpperTick < upperBound, "jitUpperTick must be inside range");
        }
    }

    function _isAligned(int24 tick, int24 tickSpacing) private pure returns (bool) {
        int24 rem = tick % tickSpacing;
        return rem == 0;
    }
}

