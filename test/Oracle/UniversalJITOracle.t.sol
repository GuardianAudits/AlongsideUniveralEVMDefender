// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {Test} from "forge-std/Test.sol";
import {console2 as console} from "forge-std/console2.sol";

import {UniversalJITOracle} from "src/v4-hook/UniversalJITOracle.sol";
import {IMinimalJITOracle, OracleReport} from "src/v4-hook/interfaces/IMinimalJITOracle.sol";
import {HookInvariants} from "../V4-hook/Invariants.sol";
import {Random} from "../Helpers/Random.sol";
import {TickAlignment} from "src/v4-hook/lib/TickAlignment.sol";
import {TickMath} from "@uniswap/v4-core/src/libraries/TickMath.sol";
import {PoolId, PoolIdLibrary} from "@uniswap/v4-core/src/types/PoolId.sol";

contract DummyHook {
    // empty
}

contract UniversalJITOracleTest is Test {
    UniversalJITOracle oracle;
    address hook;
    address reporter;
    PoolId poolId;

    int24 constant TICK_SPACING = 10;
    uint24 constant TICK_SPACING_U = 10;
    int24 constant MAX_DELTA_TICK = 120;

    // Fuzzing constants
    uint256 constant MAX_RANGE_MULT = 200;
    int24 constant SAFE_MARGIN = int24(int256((MAX_RANGE_MULT + 10) * uint256(TICK_SPACING_U)));

    function setUp() public {
        // deploy dummy hook and oracle
        hook = address(new DummyHook());
        oracle = new UniversalJITOracle(hook, MAX_DELTA_TICK, uint24(uint24(TICK_SPACING)));
        reporter = makeAddr("REPORTER");
        oracle.grantRole(oracle.ORACLE_REPORTER_ROLE(), reporter);

        // create a pseudo poolId
        poolId = PoolId.wrap(bytes32(uint256(123)));

        // initial valid price
        vm.warp(1000);
        vm.prank(reporter);
        oracle.setPrice(UniversalJITOracle.OracleUpdate({
            poolId: poolId,
            jitLowerTick: -60,
            jitUpperTick: 60,
            jitLowerRange: 120,
            jitUpperRange: 120,
            liquidity: 1_000_000
        }));
    }

    // function test_OnlyHookOnUpdateRound() public {
    //     vm.expectRevert(UniversalJITOracle.NotHook.selector);
    //     oracle.updateRoundAfterSwap(poolId, 0, 0, true);
    // }

    function test_SetPriceOnlyReporter() public {
        vm.expectRevert(); // not reporter
        oracle.setPrice(UniversalJITOracle.OracleUpdate({
            poolId: poolId,
            jitLowerTick: -60,
            jitUpperTick: 60,
            jitLowerRange: 120,
            jitUpperRange: 120,
            liquidity: 1_000_000
        }));
    }

    function test_InvalidInputs() public {
        vm.warp(block.timestamp + 6);
        // invalid tick alignment
        vm.prank(reporter);
        vm.expectRevert(UniversalJITOracle.InvalidJitLowerTick.selector);
        oracle.setPrice(UniversalJITOracle.OracleUpdate({
            poolId: poolId,
            jitLowerTick: -65, // not multiple of spacing 10
            jitUpperTick: 60,
            jitLowerRange: 120,
            jitUpperRange: 120,
            liquidity: 1
        }));

        // invalid range (not multiple of spacing)
        vm.prank(reporter);
        vm.expectRevert(UniversalJITOracle.InvalidJitLowerRange.selector);
        oracle.setPrice(UniversalJITOracle.OracleUpdate({
            poolId: poolId,
            jitLowerTick: -60,
            jitUpperTick: 60,
            jitLowerRange: 0, // invalid
            jitUpperRange: 120,
            liquidity: 1
        }));
    }

    function test_MaxDeltaTickBoundary() public {
        // Advance time to pass MIN_FREQUENCY
        vm.warp(block.timestamp + 6);
        // delta == MAX_DELTA_TICK is allowed
        vm.prank(reporter);
        oracle.setPrice(UniversalJITOracle.OracleUpdate({
            poolId: poolId,
            jitLowerTick: -60 + MAX_DELTA_TICK,
            jitUpperTick: 60 + MAX_DELTA_TICK,
            jitLowerRange: 120,
            jitUpperRange: 120,
            liquidity: 1
        }));

        // Next update with delta = MAX_DELTA_TICK + 10 (aligned) should revert, measured from currentRound.jitLowerTick (which is -60 + MAX_DELTA_TICK)
        vm.warp(block.timestamp + 6);
        vm.prank(reporter);
        vm.expectRevert(UniversalJITOracle.MaxDeltaTickExceeded.selector);
        oracle.setPrice(UniversalJITOracle.OracleUpdate({
            poolId: poolId,
            jitLowerTick: (-60 + MAX_DELTA_TICK) + (MAX_DELTA_TICK + 10), // aligned and exceeds boundary
            jitUpperTick: (60 + MAX_DELTA_TICK) + (MAX_DELTA_TICK + 10),
            jitLowerRange: 120,
            jitUpperRange: 120,
            liquidity: 1
        }));
    }

    function test_SafeGetPriceNotStale() public view {
        OracleReport memory rpt = oracle.getPrice(poolId);
        // timestamp fresh due to setUp; ensure below stale threshold
        assertTrue(rpt.timestamp + oracle.STALE_THRESHOLD() >= block.timestamp, "should not be stale");
    }

    // function test_UpdateRoundNoChangeWhenOnBoundary() public {
    //     // Move time to avoid PriceFrequency issues later
    //     vm.warp(block.timestamp + 6);
    //     // Call as hook
    //     vm.prank(hook);
    //     oracle.updateRoundAfterSwap(poolId, 0, -60, true); // currentTick == jitLowerTick → no change
    //     OracleReport memory rpt = oracle.getPrice(poolId);
    //     assertEq(rpt.jitLowerTick, -60, "jitLowerTick unchanged");
    //     assertEq(rpt.jitLowerRange, 120, "jitLowerRange unchanged");
    // }

    // function test_UpdateRoundZeroForOnePartialRangeConsumption() public {
    //     vm.prank(hook);
    //     oracle.updateRoundAfterSwap(poolId, 0, -67, true);
    //     OracleReport memory rpt = oracle.getPrice(poolId);
    //     assertEq(rpt.jitLowerTick, -67, "jitLowerTick should move to current tick");
    //     assertEq(rpt.jitLowerRange, 113, "jitLowerRange should shrink by consumed ticks");
    //     HookInvariants.assertOracleRangeInvariant(TICK_SPACING, rpt);
    // }

    // function test_UpdateRoundZeroForOneFullRangeConsumption() public {
    //     OracleReport memory pre = oracle.getPrice(poolId);
    //     int24 targetTick = pre.jitLowerTick - int24(uint24(pre.jitLowerRange));

    //     vm.prank(hook);
    //     oracle.updateRoundAfterSwap(poolId, 0, targetTick, true);

    //     OracleReport memory post = oracle.getPrice(poolId);
    //     assertEq(post.jitLowerRange, 0, "jitLowerRange should collapse");
    //     assertEq(post.jitLowerTick, targetTick, "jitLowerTick should anchor to lower bound");
    //     HookInvariants.assertOracleRangeInvariant(TICK_SPACING, post);
    // }

    // function test_UpdateRoundOneToZeroPartialRangeConsumption() public {
    //     vm.prank(hook);
    //     oracle.updateRoundAfterSwap(poolId, 0, 65, false);
    //     OracleReport memory rpt = oracle.getPrice(poolId);
    //     assertEq(rpt.jitUpperTick, 65, "jitUpperTick should move to current tick");
    //     assertEq(rpt.jitUpperRange, 115, "jitUpperRange should shrink by consumed ticks");
    //     HookInvariants.assertOracleRangeInvariant(TICK_SPACING, rpt);
    // }

    // function test_UpdateRoundOneToZeroFullRangeConsumption() public {
    //     OracleReport memory pre = oracle.getPrice(poolId);
    //     int24 targetTick = pre.jitUpperTick + int24(uint24(pre.jitUpperRange));

    //     vm.prank(hook);
    //     oracle.updateRoundAfterSwap(poolId, 0, targetTick, false);

    //     OracleReport memory post = oracle.getPrice(poolId);
    //     assertEq(post.jitUpperRange, 0, "jitUpperRange should collapse");
    //     assertEq(post.jitUpperTick, targetTick, "jitUpperTick should anchor to upper bound");
    //     HookInvariants.assertOracleRangeInvariant(TICK_SPACING, post);
    // }

    // function testFuzz_UpdateRoundZeroForOneMaintainsInvariants(uint256 moveTicks) public {
    //     OracleReport memory pre = oracle.getPrice(poolId);
    //     vm.assume(pre.jitLowerRange > 0);
    //     uint256 bounded = bound(moveTicks, 1, uint256(pre.jitLowerRange));
    //     int24 targetTick = pre.jitLowerTick - int24(int256(bounded));

    //     vm.prank(hook);
    //     oracle.updateRoundAfterSwap(poolId, 0, targetTick, true);

    //     HookInvariants.assertOracleRangeInvariant(TICK_SPACING, oracle.getPrice(poolId));
    // }

    // function testFuzz_UpdateRoundOneToZeroMaintainsInvariants(uint256 moveTicks) public {
    //     OracleReport memory pre = oracle.getPrice(poolId);
    //     vm.assume(pre.jitUpperRange > 0);
    //     uint256 bounded = bound(moveTicks, 1, uint256(pre.jitUpperRange));
    //     int24 targetTick = pre.jitUpperTick + int24(int256(bounded));

    //     vm.prank(hook);
    //     oracle.updateRoundAfterSwap(poolId, 0, targetTick, false);

    //     HookInvariants.assertOracleRangeInvariant(TICK_SPACING, oracle.getPrice(poolId));
    // }

    // function testFuzz_RandomizedStateZeroForOne(uint256 seed, uint256 moveSeed, uint128 liquiditySeed) public {
    //     Random rand = new Random(bytes32(seed));
    //     _randomizeInitialOracleState(rand);

    //     OracleReport memory pre = oracle.getPrice(poolId);
    //     vm.assume(pre.jitLowerRange > 0);

    //     rand.setSeed(bytes32(moveSeed));
    //     uint24 move = _randomRange(rand, pre.jitLowerRange);
    //     int24 targetTick =
    //         TickAlignment.nearestUsableTickLower(pre.jitLowerTick - int24(int256(uint256(move))), TICK_SPACING);

    //     uint128 usedLiquidity = _randomUsedLiquidity(pre.liquidity, liquiditySeed);

    //     vm.prank(hook);
    //     oracle.updateRoundAfterSwap(poolId, usedLiquidity, targetTick, true);

    //     HookInvariants.assertOracleRangeInvariant(TICK_SPACING, oracle.getPrice(poolId));
    // }

    // function testFuzz_RandomizedStateOneToZero(uint256 seed, uint256 moveSeed, uint128 liquiditySeed) public {
    //     Random rand = new Random(bytes32(seed));
    //     _randomizeInitialOracleState(rand);

    //     OracleReport memory pre = oracle.getPrice(poolId);
    //     vm.assume(pre.jitUpperRange > 0);

    //     rand.setSeed(bytes32(moveSeed));
    //     uint24 move = _randomRange(rand, pre.jitUpperRange);
    //     int24 targetTick =
    //         TickAlignment.nearestUsableTickUpper(pre.jitUpperTick + int24(int256(uint256(move))), TICK_SPACING);

    //     uint128 usedLiquidity = _randomUsedLiquidity(pre.liquidity, liquiditySeed);

    //     vm.prank(hook);
    //     oracle.updateRoundAfterSwap(poolId, usedLiquidity, targetTick, false);

    //     HookInvariants.assertOracleRangeInvariant(TICK_SPACING, oracle.getPrice(poolId));
    // }

    function _randomizeInitialOracleState(Random rand) internal {
        int24 minTick = TickAlignment.nearestUsableTickUpper(TickMath.MIN_TICK + SAFE_MARGIN, TICK_SPACING);
        int24 maxTick = TickAlignment.nearestUsableTickLower(TickMath.MAX_TICK - SAFE_MARGIN, TICK_SPACING);
        if (minTick >= maxTick) {
            minTick = TickMath.MIN_TICK + TICK_SPACING;
            maxTick = TickMath.MAX_TICK - TICK_SPACING;
        }

        OracleReport memory current = oracle.getPrice(poolId);
        uint256 iterations = rand.randomUint256Bounded(5) + 1;
        int24 maxDeltaSlots = MAX_DELTA_TICK / TICK_SPACING;
        if (maxDeltaSlots == 0) maxDeltaSlots = 1;

        for (uint256 i = 0; i < iterations; i++) {
            int256 rawSlots = rand.randomInt256Bounded(-int256(maxDeltaSlots), int256(maxDeltaSlots + 1));
            if (rawSlots == 0) rawSlots = int256(int24(1));
            int24 nextLower = current.jitLowerTick + int24(rawSlots) * TICK_SPACING;
            if (nextLower < minTick) nextLower = minTick;
            if (nextLower > maxTick - TICK_SPACING) nextLower = maxTick - TICK_SPACING;
            nextLower = TickAlignment.nearestUsableTickLower(nextLower, TICK_SPACING);

            uint256 upperSlots = rand.randomUint256Bounded(200) + 1;
            int24 nextUpper = nextLower + int24(int256(upperSlots) * int256(int24(TICK_SPACING)));
            if (nextUpper > maxTick) {
                nextUpper = maxTick;
            }
            if (nextUpper <= nextLower) {
                nextUpper = nextLower + TICK_SPACING;
            }
            nextUpper = TickAlignment.nearestUsableTickUpper(nextUpper, TICK_SPACING);

            uint24 lowerRange = _randomRange(rand, uint24(MAX_RANGE_MULT * TICK_SPACING_U));
            uint24 upperRange = _randomRange(rand, uint24(MAX_RANGE_MULT * TICK_SPACING_U));
            uint128 liquidity = _randomUsedLiquidity(type(uint128).max - 1, uint128(rand.randomUint256()));
            if (liquidity == 0) liquidity = 1;

            _transitionOracleState(nextLower, nextUpper, lowerRange, upperRange, liquidity);
            current = oracle.getPrice(poolId);
        }
    }

    function _randomRange(Random rand, uint24 maxRange) internal returns (uint24) {
        uint24 slots = maxRange / TICK_SPACING_U;
        if (slots == 0) return TICK_SPACING_U;
        uint24 slot = uint24(rand.randomUint256Bounded(slots)) + 1;
        return slot * TICK_SPACING_U;
    }

    function _randomUsedLiquidity(uint256 roundLiquidity, uint128 seed) internal pure returns (uint128) {
        if (roundLiquidity == 0) return 0;
        uint256 cap = roundLiquidity;
        if (cap > type(uint128).max) cap = type(uint128).max;
        return uint128(uint256(seed) % (cap + 1));
    }

    function _transitionOracleState(
        int24 targetLowerTick,
        int24 targetUpperTick,
        uint24 targetLowerRange,
        uint24 targetUpperRange,
        uint128 liquidity
    ) internal {
        OracleReport memory current = oracle.getPrice(poolId);

        while (current.jitLowerTick != targetLowerTick) {
            int24 diff = targetLowerTick - current.jitLowerTick;
            int24 step;
            int24 spacing = TICK_SPACING;
            int24 maxStep = (MAX_DELTA_TICK / spacing) * spacing;
            if (maxStep == 0) maxStep = spacing;
            int24 absDiff = diff >= 0 ? diff : -diff;
            int24 bounded = absDiff < maxStep ? absDiff : maxStep;
            if (bounded == 0) bounded = spacing;
            step = diff >= 0 ? bounded : -bounded;

            if (step == 0) break;

            int24 nextLower = current.jitLowerTick + step;
            _writeOracleState(nextLower, targetUpperTick, targetLowerRange, targetUpperRange, liquidity);
            current = oracle.getPrice(poolId);
        }

        _writeOracleState(targetLowerTick, targetUpperTick, targetLowerRange, targetUpperRange, liquidity);
    }

    function _writeOracleState(
        int24 lowerTick,
        int24 upperTick,
        uint24 lowerRange,
        uint24 upperRange,
        uint128 liquidity
    ) internal {
        if (liquidity == 0) liquidity = 1;
        vm.warp(block.timestamp + oracle.MIN_FREQUENCY() + 1);
        vm.prank(reporter);
        oracle.setPrice(
            UniversalJITOracle.OracleUpdate({
                poolId: poolId,
                jitLowerTick: lowerTick,
                jitUpperTick: upperTick,
                jitLowerRange: uint16(lowerRange),
                jitUpperRange: uint16(upperRange),
                liquidity: liquidity
            })
        );
    }

}
