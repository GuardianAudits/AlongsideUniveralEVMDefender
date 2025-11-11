// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {console2 as console} from "forge-std/console2.sol";

import {IJITOracle, PoolId} from "./IJITOracle.sol";
import {AccessControl} from
    "lib/uniswap-hooks/lib/v4-core/lib/openzeppelin-contracts/contracts/access/AccessControl.sol";
import {TickMath} from "@uniswap/v4-core/src/libraries/TickMath.sol";

contract HookOracle is AccessControl, IJITOracle {
    bytes32 public constant ORACLE_REPORTER_ROLE = keccak256("ORACLE_REPORTER_ROLE");

    uint256 public constant SCALE_FACTOR = 10 ** 12;
    uint256 public constant MIN_FREQUENCY = 5 seconds;
    uint256 public constant STALE_THRESHOLD = 30 seconds;
    
    int24 public immutable MAX_DELTA_TICK;
    int24 public immutable TICK_SPACING;

    mapping(PoolId => OracleRound) private oracleReports;

    constructor(int24 maxDeltaTick, int24 tickSpacing) {
        if (maxDeltaTick % tickSpacing != 0) revert InvalidMaxDeltaTick();

        MAX_DELTA_TICK = maxDeltaTick;
        TICK_SPACING = tickSpacing;

        _grantRole(DEFAULT_ADMIN_ROLE, msg.sender);
    }

    function setPrice(OracleUpdate memory update) external onlyRole(ORACLE_REPORTER_ROLE) {
        _setPrice(update);
    }

    function setPrices(OracleUpdate[] memory updates) external onlyRole(ORACLE_REPORTER_ROLE) {
        uint256 length = updates.length;
        for (uint256 i = 0; i < length; i++) {
            _setPrice(updates[i]);
        }
    }

    function getPrice(PoolId poolId) public view returns (OracleReport memory) {
        return OracleReport({
            tickPrice: oracleReports[poolId].tickPrice,
            spread: oracleReports[poolId].spread,
            range: oracleReports[poolId].range,
            timestamp: uint256(oracleReports[poolId].timestamp),
            liquidity: uint256(oracleReports[poolId].liquidity * SCALE_FACTOR)
        });
    }

    function safeGetPrice(PoolId poolId) external view returns (OracleReport memory report) {
        console.log("Oracle safeGetPrice called with poolId:", uint256(PoolId.unwrap(poolId)));
        OracleRound memory round = oracleReports[poolId];
        console.log("Oracle round tickPrice:", round.tickPrice);
        console.log("Oracle round spread:", round.spread);
        console.log("Oracle round range:", round.range);
        console.log("Oracle round liquidity:", round.liquidity);
        console.log("Oracle round timestamp:", round.timestamp);
        report = getPrice(poolId);

        if (report.timestamp + STALE_THRESHOLD < block.timestamp) {
            revert StalePrice();
        }

        return report;
    }

    function _setPrice(OracleUpdate memory update) internal {
        if (update.tickPrice % TICK_SPACING != 0) revert InvalidTickSpacing();
        if (update.spread % TICK_SPACING != 0) revert InvalidSpreadSpacing();

        // Get the current oracle round
        OracleRound memory currentRound = oracleReports[update.poolId];

        // Check that at least MIN_FREQUENCY has passed since the last update
        console.log("Block timestamp:", block.timestamp);
        console.log("Current round timestamp:", currentRound.timestamp);
        console.log("MIN_FREQUENCY:", MIN_FREQUENCY);
        if (block.timestamp < currentRound.timestamp + MIN_FREQUENCY) {
            revert PriceFrequency();
        }

        // Check that the delta between the current and last tick price is less than MAX_DELTA_TICK
        int24 delta = update.tickPrice - currentRound.tickPrice;
        if (delta > MAX_DELTA_TICK || delta < -MAX_DELTA_TICK) {
            revert MaxDeltaTickExceeded();
        }

        // Additional checks on spread and bounds:
        // - Spread must be smaller than the range
        // - Spread must be smaller than
        // - tickPrice +/- spread within pool bounds
        int24 absSpread = _abs(update.spread);
        int24 absRange = _abs(update.range);
        if (absSpread > absRange) revert SpreadTooSmall();
        if (absSpread > TickMath.MAX_TICK) revert SpreadTooLarge();

        int24 lower = update.tickPrice - absSpread;
        int24 upper = update.tickPrice + absSpread;
        if (lower < TickMath.MIN_TICK || upper > TickMath.MAX_TICK) revert PriceOutOfBounds();

        oracleReports[update.poolId] = OracleRound({
            tickPrice: update.tickPrice,
            spread: update.spread,
            range: update.range,
            timestamp: uint56(block.timestamp),
            liquidity: update.liquidity
        });
    }

    function _abs(int24 value) private pure returns (int24) {
        return value >= 0 ? value : -value;
    }
}
