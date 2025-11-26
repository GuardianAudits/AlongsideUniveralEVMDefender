// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

// TODO: Remove before production
import {console2 as console} from "forge-std/console2.sol";

// OpenZeppelin Contracts
import {AccessControl} from "@openzeppelin/contracts/access/AccessControl.sol";

// Hook Interfaces
import {IMinimalJITOracle, OracleReport} from "./interfaces/IMinimalJITOracle.sol";
import {PoolId} from "@uniswap/v4-core/src/types/PoolId.sol";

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
        uint72 uAssetLiquidity;
        uint72 usdcLiquidity;
    }

    struct OracleRound {
        int24 jitLowerTick;
        int24 jitUpperTick;
        uint16 jitLowerRange;
        uint16 jitUpperRange;
        uint72 uAssetLiquidity;
        uint72 usdcLiquidity;
        uint32 timestamp;
    }

    /* ---- Constants ---- */
    bytes32 public constant ORACLE_REPORTER_ROLE = keccak256("ORACLE_REPORTER_ROLE");

    uint256 public constant UASSET_SCALE = 1e12;

    uint256 public constant MIN_FREQUENCY = 5 seconds;
    uint256 public constant STALE_THRESHOLD = 30 seconds;

    address public immutable HOOK_ADDRESS;
    
    int24 public immutable MAX_DELTA_TICK;
    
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

    error InvalidTicks();
    error InvalidJitLowerRange();
    error InvalidJitUpperRange();
    error ZeroLiquidity();

    /* ---- State Variables ---- */
    mapping(PoolId => OracleRound) private oracleReports;

    /* ---- Modifiers ---- */
    constructor(address hookAddress, int24 maxDeltaTick, uint24 tickSpacing) {
        HOOK_ADDRESS = hookAddress;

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
            uAssetLiquidity: _scaleuAssetLiquidity(oracleReports[poolId].uAssetLiquidity),
            usdcLiquidity: uint256(oracleReports[poolId].usdcLiquidity),
            timestamp: uint256(oracleReports[poolId].timestamp)
        });
    }

    function safeGetPrice(PoolId poolId) external view returns (OracleReport memory report) {
        OracleRound memory round = oracleReports[poolId];
        report = getPrice(poolId);

        if (report.uAssetLiquidity == 0 || report.usdcLiquidity == 0) revert ZeroLiquidity();

        // Check that price is not stale
        if (report.timestamp + STALE_THRESHOLD < block.timestamp) {
            revert StalePrice();
        }

        return report;
    }

    function _setPrice(OracleUpdate memory update) internal {
        // Check that the ticks and ranges are valid
        _checkTicksAndRange(update);

        // Get the current oracle round
        OracleRound memory currentRound = oracleReports[update.poolId];

        // Check that at least MIN_FREQUENCY has passed since the last update
        console.log("Block timestamp:", block.timestamp);
        console.log("Current round timestamp:", currentRound.timestamp);
        console.log("MIN_FREQUENCY:", MIN_FREQUENCY);
        if (block.timestamp < currentRound.timestamp + MIN_FREQUENCY) {
            revert PriceFrequency();
        }

        // If not the first time being updated, check that the delta between the current and last tick price is less than MAX_DELTA_TICK
        if (currentRound.timestamp != 0) {
            int24 delta = update.jitLowerTick - currentRound.jitLowerTick;
            if (delta > MAX_DELTA_TICK || delta < -MAX_DELTA_TICK) {
                revert MaxDeltaTickExceeded();
            }
        }

        oracleReports[update.poolId] = OracleRound({
            jitLowerTick: update.jitLowerTick,
            jitUpperTick: update.jitUpperTick,
            jitLowerRange: update.jitLowerRange,
            jitUpperRange: update.jitUpperRange,
            uAssetLiquidity: update.uAssetLiquidity,
            usdcLiquidity: update.usdcLiquidity,
            timestamp: uint32(block.timestamp)
        });
    }

    function _checkTicksAndRange(OracleUpdate memory update) internal view {
        if (update.jitLowerTick > update.jitUpperTick) revert InvalidTicks();
        if (update.jitLowerRange == 0) revert InvalidJitLowerRange();
        if (update.jitUpperRange == 0) revert InvalidJitUpperRange();
        if (update.jitLowerTick - int24(uint24(update.jitLowerRange)) < TickMath.MIN_TICK) revert InvalidJitLowerRange();
        if (update.jitUpperTick + int24(uint24(update.jitUpperRange)) > TickMath.MAX_TICK) revert InvalidJitUpperRange();
    }

    function _scaleuAssetLiquidity(uint72 liquidity) internal pure returns (uint256) {
        uint256 scaledLiquidity = uint256(liquidity) * UASSET_SCALE;
        return scaledLiquidity;
    }
}