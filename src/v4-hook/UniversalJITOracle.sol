// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

// TODO: Remove before production
import {console2 as console} from "forge-std/console2.sol";

// OpenZeppelin Contracts
import {AccessControl} from "@openzeppelin/contracts/access/AccessControl.sol";

// Hook Interfaces
import {IMinimalJITOracle, OracleReport} from "./interfaces/IMinimalJITOracle.sol";
import {PoolId} from "@uniswap/v4-core/src/types/PoolId.sol";

// Hook Libraries
import {TickAlignment} from "./lib/TickAlignment.sol";

// Uniswap V4 Core Libraries
import {TickMath} from "@uniswap/v4-core/src/libraries/TickMath.sol";

contract UniversalJITOracle is AccessControl, IMinimalJITOracle {
    /* ---- Type Declarations ---- */
    struct OracleUpdate {
        PoolId poolId;
        int24 jitLowerTick;
        int24 jitUpperTick;
        uint16 jitLowerRange;
        uint16 jitUpperRange;
        uint128 liquidity;
    }

    struct OracleRound {
        int24 jitLowerTick;
        int24 jitUpperTick;
        uint16 jitLowerRange;
        uint16 jitUpperRange;
        uint128 liquidity;
        uint48 timestamp;
    }

    /* ---- Constants ---- */
    bytes32 public constant ORACLE_REPORTER_ROLE = keccak256("ORACLE_REPORTER_ROLE");

    uint256 public constant MIN_FREQUENCY = 5 seconds;
    uint256 public constant STALE_THRESHOLD = 30 seconds;

    address public immutable HOOK_ADDRESS;
    
    int24 public immutable MAX_DELTA_TICK;

    int24 private immutable TICK_SPACING_I;
    uint24 private immutable TICK_SPACING_U;
    
    /* ---- Errors ---- */
    error InvalidMaxDeltaTick();
    error InvalidTickSpacing();
    error MaxDeltaTickExceeded();
    error NotHook();
    error PriceOutOfBounds();
    error PriceFrequency();
    error SpreadTooLarge();
    error SpreadTooSmall();
    error StalePrice();

    error InvalidJitLowerTick();
    error InvalidJitUpperTick();
    error InvalidJitLowerRange();
    error InvalidJitUpperRange();

    /* ---- State Variables ---- */
    mapping(PoolId => OracleRound) private oracleReports;

    /* ---- Modifiers ---- */
    modifier onlyHook() {
        if (msg.sender != HOOK_ADDRESS) revert NotHook();
        _;
    }

    constructor(address hookAddress, int24 maxDeltaTick, uint24 tickSpacing) {
        HOOK_ADDRESS = hookAddress;

        // We can typecast safely since TICK_SPACING should always be positive
        // forge-lint: disable-next-line(unsafe-typecast)
        TICK_SPACING_I = int24(tickSpacing);
        TICK_SPACING_U = tickSpacing;
        MAX_DELTA_TICK = maxDeltaTick;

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
            jitLowerTick: oracleReports[poolId].jitLowerTick,
            jitUpperTick: oracleReports[poolId].jitUpperTick,
            jitLowerRange: uint24(oracleReports[poolId].jitLowerRange),
            jitUpperRange: uint24(oracleReports[poolId].jitUpperRange),
            liquidity: uint256(oracleReports[poolId].liquidity),
            timestamp: uint256(oracleReports[poolId].timestamp)
        });
    }

    function safeGetPrice(PoolId poolId) external view returns (OracleReport memory report) {
        console.log("Oracle safeGetPrice called with poolId:", uint256(PoolId.unwrap(poolId)));
        OracleRound memory round = oracleReports[poolId];
        console.log("Oracle round jitLowerTick:", round.jitLowerTick);
        console.log("Oracle round jitUpperTick:", round.jitUpperTick);
        console.log("Oracle round jitLowerRange:", round.jitLowerRange);
        console.log("Oracle round jitUpperRange:", round.jitUpperRange);
        console.log("Oracle round liquidity:", round.liquidity);
        console.log("Oracle round timestamp:", round.timestamp);
        report = getPrice(poolId);

        if (report.timestamp + STALE_THRESHOLD < block.timestamp) {
            revert StalePrice();
        }

        return report;
    }

    function _setPrice(OracleUpdate memory update) internal {
        // NOTE: Buy/Sell is considered  by zeroForOne, not uAsset-Pair
        if (update.jitLowerTick > update.jitUpperTick) revert InvalidJitLowerTick();

        if (!_checkTick(update.jitLowerTick)) revert InvalidJitLowerTick();
        if (!_checkTick(update.jitUpperTick)) revert InvalidJitUpperTick();

        if (!_checkRange(update.jitLowerRange)) revert InvalidJitLowerRange();
        if (!_checkRange(update.jitUpperRange)) revert InvalidJitUpperRange();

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
        int24 delta = update.jitLowerTick - currentRound.jitLowerTick;
        if (delta > MAX_DELTA_TICK || delta < -MAX_DELTA_TICK) {
            revert MaxDeltaTickExceeded();
        }

        // // Additional checks on spread and bounds:
        // // - Spread must be smaller than the range
        // // - Spread must be smaller than
        // // - tickPrice +/- spread within pool bounds
        // int24 absSpread = _abs(update.spread);
        // int24 absRange = _abs(update.range);
        // if (absSpread > absRange) revert SpreadTooSmall();
        // if (absSpread > TickMath.MAX_TICK) revert SpreadTooLarge();

        // int24 lower = update.tickPrice - absSpread;
        // int24 upper = update.tickPrice + absSpread;
        // if (lower < TickMath.MIN_TICK || upper > TickMath.MAX_TICK) revert PriceOutOfBounds();

        oracleReports[update.poolId] = OracleRound({
            jitLowerTick: update.jitLowerTick,
            jitUpperTick: update.jitUpperTick,
            jitLowerRange: update.jitLowerRange,
            jitUpperRange: update.jitUpperRange,
            liquidity: update.liquidity,
            timestamp: uint48(block.timestamp)
        });
    }

    function _checkRange(uint16 range) private view returns (bool) {
        return range != 0 && range % TICK_SPACING_U == 0;
    }

    function _checkTick(int24 tick) private view returns (bool) {
        return tick % TICK_SPACING_I == 0 && tick <= TickMath.MAX_TICK && tick >= TickMath.MIN_TICK;
    }

    function _abs(int24 value) private pure returns (int24) {
        return value >= 0 ? value : -value;
    }
}