// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {Test} from "forge-std/Test.sol";
import {console2 as console} from "forge-std/console2.sol";

import {UniversalJITOracle} from "src/v4-hook/UniversalJITOracle.sol";
import {IMinimalJITOracle, OracleReport} from "src/v4-hook/interfaces/IMinimalJITOracle.sol";
import {HookInvariants} from "../V4-hook/Invariants.sol";
import {Random} from "../Helpers/Random.sol";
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

        // Initial valid timestamp
        vm.warp(1000);
    }

    // Ensure the price is set and retrieved correctly
    function test_SetAndGetPriceReportValues() public {
        // Prepare valid ticks and ranges
        int24 testLowerTick = -12345;
        int24 testUpperTick = 45678;
        uint16 testLowerRange = 101;
        uint16 testUpperRange = 202;
        uint128 testLiquidity = 100_000 ether;

        // Advance time to pass MIN_FREQUENCY
        vm.warp(block.timestamp + 7);
        uint256 setTimestamp = block.timestamp;

        // Set as reporter
        vm.prank(reporter);
        oracle.setPrice(UniversalJITOracle.OracleUpdate({
            poolId: poolId,
            jitLowerTick: testLowerTick,
            jitUpperTick: testUpperTick,
            jitLowerRange: testLowerRange,
            jitUpperRange: testUpperRange,
            liquidity: testLiquidity
        }));

        // Check getPrice
        OracleReport memory rpt = oracle.getPrice(poolId);
        assertEq(rpt.jitLowerTick, testLowerTick, "jitLowerTick mismatch");
        assertEq(rpt.jitUpperTick, testUpperTick, "jitUpperTick mismatch");
        assertEq(rpt.jitLowerRange, testLowerRange, "jitLowerRange mismatch");
        assertEq(rpt.jitUpperRange, testUpperRange, "jitUpperRange mismatch");
        assertEq(rpt.liquidity, testLiquidity, "liquidity mismatch");
        assertApproxEqAbs(rpt.timestamp, setTimestamp, 1, "timestamp mismatch (small block drift ok)");

        // Check safeGetPrice returns same values & not stale/zero
        OracleReport memory rpt2 = oracle.safeGetPrice(poolId);
        assertEq(rpt2.jitLowerTick, testLowerTick, "jitLowerTick (safeGetPrice) mismatch");
        assertEq(rpt2.jitUpperTick, testUpperTick, "jitUpperTick (safeGetPrice) mismatch");
        assertEq(rpt2.jitLowerRange, testLowerRange, "jitLowerRange (safeGetPrice) mismatch");
        assertEq(rpt2.jitUpperRange, testUpperRange, "jitUpperRange (safeGetPrice) mismatch");
        assertEq(rpt2.liquidity, testLiquidity, "liquidity (safeGetPrice) mismatch");
        assertApproxEqAbs(rpt2.timestamp, setTimestamp, 1, "timestamp (safeGetPrice) mismatch");
    }

    function test_SetAndGetMultiplePriceReports() public {
        // Advance time to pass MIN_FREQUENCY for this block
        vm.warp(block.timestamp + 9);
        uint256 setTimestamp = block.timestamp;

        UniversalJITOracle.OracleUpdate[] memory updates = new UniversalJITOracle.OracleUpdate[](3);
        updates[0] = UniversalJITOracle.OracleUpdate({
            poolId: PoolId.wrap(bytes32(uint256(1001))),
            jitLowerTick: -123,
            jitUpperTick: 456,
            jitLowerRange: 10,
            jitUpperRange: 20,
            liquidity: 111 ether
        });
        updates[1] = UniversalJITOracle.OracleUpdate({
            poolId: PoolId.wrap(bytes32(uint256(1002))),
            jitLowerTick: -789,
            jitUpperTick: 1011,
            jitLowerRange: 15,
            jitUpperRange: 25,
            liquidity: 222 ether
        });
        updates[2] = UniversalJITOracle.OracleUpdate({
            poolId: PoolId.wrap(bytes32(uint256(1003))),
            jitLowerTick: 250,
            jitUpperTick: 370,
            jitLowerRange: 12,
            jitUpperRange: 36,
            liquidity: 333 ether
        });

        // Set with reporter
        vm.prank(reporter);
        oracle.setPrices(updates);

        // Check all prices
        for (uint256 i = 0; i < updates.length; i++) {
            OracleReport memory rpt = oracle.getPrice(updates[i].poolId);
            _assertReportMatches(rpt, updates[i], setTimestamp);

            OracleReport memory safeRpt = oracle.safeGetPrice(updates[i].poolId);
            _assertReportMatches(safeRpt, updates[i], setTimestamp);
        }
    }

    function _assertReportMatches(
        OracleReport memory rpt,
        UniversalJITOracle.OracleUpdate memory expected,
        uint256 timestamp
    ) internal {
        assertEq(rpt.jitLowerTick, expected.jitLowerTick, "jitLowerTick mismatch");
        assertEq(rpt.jitUpperTick, expected.jitUpperTick, "jitUpperTick mismatch");
        assertEq(rpt.jitLowerRange, expected.jitLowerRange, "jitLowerRange mismatch");
        assertEq(rpt.jitUpperRange, expected.jitUpperRange, "jitUpperRange mismatch");
        assertEq(rpt.liquidity, expected.liquidity, "liquidity mismatch");
        assertApproxEqAbs(rpt.timestamp, timestamp, 1, "timestamp mismatch");
    }

    // Ensure only the reporter can set the price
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

    // Ensure the minimum frequency between oracle updates is enforced
    function test_MinFrequencyAndLiquidityEnforced() public {

        // Set up initial oracle price at timestamp 1000
        vm.startPrank(reporter);
        oracle.setPrice(UniversalJITOracle.OracleUpdate({
            poolId: poolId,
            jitLowerTick: -60,
            jitUpperTick: 60,
            jitLowerRange: 120,
            jitUpperRange: 120,
            liquidity: 1_000_000
        }));
        vm.stopPrank();

        // Try to update at exactly the same timestamp, should revert
        vm.startPrank(reporter);

        vm.expectRevert(UniversalJITOracle.PriceFrequency.selector);
        oracle.setPrice(UniversalJITOracle.OracleUpdate({
            poolId: poolId,
            jitLowerTick: -50,
            jitUpperTick: 70,
            jitLowerRange: 120,
            jitUpperRange: 120,
            liquidity: 2_000_000
        }));

        // Try to update at less than MIN_FREQUENCY after last update
        vm.warp(1004); // MIN_FREQUENCY is 5, so 1000+5=1005 needed
        vm.expectRevert(UniversalJITOracle.PriceFrequency.selector);
        oracle.setPrice(UniversalJITOracle.OracleUpdate({
            poolId: poolId,
            jitLowerTick: -40,
            jitUpperTick: 80,
            jitLowerRange: 120,
            jitUpperRange: 120,
            liquidity: 3_000_000
        }));

        vm.stopPrank();

        // Now warp just enough to pass threshold, should succeed
        vm.warp(1005);
        vm.prank(reporter);
        oracle.setPrice(UniversalJITOracle.OracleUpdate({
            poolId: poolId,
            jitLowerTick: -40,
            jitUpperTick: 80,
            jitLowerRange: 120,
            jitUpperRange: 120,
            liquidity: 3_000_000
        }));
    }

    // Ensure invalid ticks and ranges revert
    function test_InvalidTicksAndRanges() public {
        // Advance time so we pass MIN_FREQUENCY check
        vm.warp(block.timestamp + 10);

        // 1. Test InvalidTicks: jitLowerTick > jitUpperTick
        vm.prank(reporter);
        vm.expectRevert(UniversalJITOracle.InvalidTicks.selector);
        oracle.setPrice(UniversalJITOracle.OracleUpdate({
            poolId: poolId,
            jitLowerTick: 100,
            jitUpperTick: 99,
            jitLowerRange: 120,
            jitUpperRange: 120,
            liquidity: 1
        }));

        // 2. Test InvalidJitLowerRange: jitLowerRange == 0
        vm.prank(reporter);
        vm.expectRevert(UniversalJITOracle.InvalidJitLowerRange.selector);
        oracle.setPrice(UniversalJITOracle.OracleUpdate({
            poolId: poolId,
            jitLowerTick: -60,
            jitUpperTick: 60,
            jitLowerRange: 0,
            jitUpperRange: 120,
            liquidity: 1
        }));

        // 3. Test InvalidJitUpperRange: jitUpperRange == 0
        vm.prank(reporter);
        vm.expectRevert(UniversalJITOracle.InvalidJitUpperRange.selector);
        oracle.setPrice(UniversalJITOracle.OracleUpdate({
            poolId: poolId,
            jitLowerTick: -60,
            jitUpperTick: 60,
            jitLowerRange: 120,
            jitUpperRange: 0,
            liquidity: 1
        }));

        // 4. Test InvalidJitLowerRange: jitLowerTick - jitLowerRange < MIN_TICK
        int24 badLowerTick = TickMath.MIN_TICK + 10;
        uint16 largeLowerRange = 20;
        vm.prank(reporter);
        vm.expectRevert(UniversalJITOracle.InvalidJitLowerRange.selector);
        oracle.setPrice(UniversalJITOracle.OracleUpdate({
            poolId: poolId,
            jitLowerTick: badLowerTick,
            jitUpperTick: 100,
            jitLowerRange: largeLowerRange,
            jitUpperRange: 120,
            liquidity: 1
        }));

        // 5. Test InvalidJitUpperRange: jitUpperTick + jitUpperRange > MAX_TICK
        int24 badUpperTick = TickMath.MAX_TICK - 10;
        uint16 largeUpperRange = 20;
        vm.prank(reporter);
        vm.expectRevert(UniversalJITOracle.InvalidJitUpperRange.selector);
        oracle.setPrice(UniversalJITOracle.OracleUpdate({
            poolId: poolId,
            jitLowerTick: -100,
            jitUpperTick: badUpperTick,
            jitLowerRange: 120,
            jitUpperRange: largeUpperRange,
            liquidity: 1
        }));
    }

    // Ensure safeGetPrice reverts if the price is stale
    function test_SafeGetPriceRevertsIfStale() public {
        // Set up fresh price, should not revert
        vm.warp(1005);
        vm.prank(reporter);
        oracle.setPrice(UniversalJITOracle.OracleUpdate({
            poolId: poolId,
            jitLowerTick: -80,
            jitUpperTick: 90,
            jitLowerRange: 120,
            jitUpperRange: 120,
            liquidity: 1_234_567
        }));

        // safeGetPrice should work now
        oracle.safeGetPrice(poolId);

        // Advance time past the STALE_THRESHOLD (30 seconds)
        vm.warp(1005 + 31);

        // Now safeGetPrice should revert with StalePrice
        vm.expectRevert(UniversalJITOracle.StalePrice.selector);
        oracle.safeGetPrice(poolId);
    }

    // Ensure the max delta tick boundary is enforced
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

    // Ensure safeGetPrice reverts if the liquidity is zero
    function test_SafeGetPriceRevertsIfZeroLiquidity() public {
        // Set price with zero liquidity
        vm.warp(1005);
        vm.prank(reporter);
        oracle.setPrice(UniversalJITOracle.OracleUpdate({
            poolId: poolId,
            jitLowerTick: -80,
            jitUpperTick: 90,
            jitLowerRange: 120,
            jitUpperRange: 120,
            liquidity: 0 // zero liquidity
        }));

        // safeGetPrice should revert with ZeroLiquidity
        vm.expectRevert(UniversalJITOracle.ZeroLiquidity.selector);
        oracle.safeGetPrice(poolId);
    }
}
