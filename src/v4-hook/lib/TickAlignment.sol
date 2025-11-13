// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

/**
 * @title TickAlignment
 * @notice Utility library for tick calculations and alignment
 * @dev Provides functions to calculate nearest usable ticks based on tick spacing
 */
library TickAlignment {
    /**
     * @notice Calculates the nearest usable tick based on tick spacing
     * @param tick The desired tick
     * @param tickSpacing The tick spacing of the pool
     * @return The nearest usable tick aligned with the tick spacing
     */
    function nearestUsableTick(int24 tick, int24 tickSpacing) internal pure returns (int24) {
        require(tickSpacing > 0, "TickSpacing must be positive");

        // Calculate the remainder when dividing tick by tickSpacing
        int24 remainder = tick % tickSpacing;

        // If remainder is 0, the tick is already aligned
        if (remainder == 0) {
            return tick;
        }

        // Calculate the nearest aligned tick
        if (remainder > 0) {
            // If remainder is positive, round up to the next aligned tick
            return tick + (tickSpacing - remainder);
        } else {
            // If remainder is negative, round down to the previous aligned tick
            return tick - remainder;
        }
    }

    /**
     * @notice Calculates the nearest usable tick lower bound
     * @param tick The desired tick
     * @param tickSpacing The tick spacing of the pool
     * @return The nearest usable tick that is <= the desired tick
     */
    function nearestUsableTickLower(int24 tick, int24 tickSpacing) internal pure returns (int24) {
        require(tickSpacing > 0, "TickSpacing must be positive");

        // Calculate the remainder when dividing tick by tickSpacing
        int24 remainder = tick % tickSpacing;

        // If remainder is 0, the tick is already aligned
        if (remainder == 0) {
            return tick;
        }

        // Round down to the nearest aligned tick (floor division semantics for negatives)
        // Example: tick = -61, spacing = 10, remainder = -1 -> lower = -70
        return remainder > 0 ? (tick - remainder) : (tick - (remainder + tickSpacing));
    }

    /**
     * @notice Calculates the nearest usable tick upper bound
     * @param tick The desired tick
     * @param tickSpacing The tick spacing of the pool
     * @return The nearest usable tick that is >= the desired tick
     */
    function nearestUsableTickUpper(int24 tick, int24 tickSpacing) internal pure returns (int24) {
        require(tickSpacing > 0, "TickSpacing must be positive");

        // Calculate the remainder when dividing tick by tickSpacing
        int24 remainder = tick % tickSpacing;

        // If remainder is 0, the tick is already aligned
        if (remainder == 0) {
            return tick;
        }

        // Round up to the nearest aligned tick
        // Example: tick = -61, spacing = 10, remainder = -1 -> upper = -60
        return remainder > 0 ? (tick + (tickSpacing - remainder)) : (tick - remainder);
    }

    /**
     * @notice Checks if a tick is aligned with the tick spacing
     * @param tick The tick to check
     * @param tickSpacing The tick spacing of the pool
     * @return True if the tick is aligned, false otherwise
     */
    function isTickAligned(int24 tick, int24 tickSpacing) internal pure returns (bool) {
        return tick % tickSpacing == 0;
    }
}
