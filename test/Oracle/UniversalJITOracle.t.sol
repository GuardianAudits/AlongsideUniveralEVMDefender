// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {Test} from "forge-std/Test.sol";
import {console2 as console} from "forge-std/console2.sol";

import {UniversalJITOracle} from "src/v4-hook/UniversalJITOracle.sol";
import {IMinimalJITOracle, OracleReport} from "src/v4-hook/interfaces/IMinimalJITOracle.sol";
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
    int24 constant MAX_DELTA_TICK = 120;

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
            buyTick: -60,
            sellTick: 60,
            buyRange: 120,
            sellRange: 120,
            liquidity: 1_000_000
        }));
    }

    function test_OnlyHookOnUpdateRound() public {
        vm.expectRevert(UniversalJITOracle.NotHook.selector);
        oracle.updateRoundAfterSwap(poolId, 0, 0, true);
    }

    function test_SetPriceOnlyReporter() public {
        vm.expectRevert(); // not reporter
        oracle.setPrice(UniversalJITOracle.OracleUpdate({
            poolId: poolId,
            buyTick: -60,
            sellTick: 60,
            buyRange: 120,
            sellRange: 120,
            liquidity: 1_000_000
        }));
    }

    function test_InvalidInputs() public {
        vm.warp(block.timestamp + 6);
        // invalid tick alignment
        vm.prank(reporter);
        vm.expectRevert(UniversalJITOracle.InvalidBuyTick.selector);
        oracle.setPrice(UniversalJITOracle.OracleUpdate({
            poolId: poolId,
            buyTick: -65, // not multiple of spacing 10
            sellTick: 60,
            buyRange: 120,
            sellRange: 120,
            liquidity: 1
        }));

        // invalid range (not multiple of spacing)
        vm.prank(reporter);
        vm.expectRevert(UniversalJITOracle.InvalidBuyRange.selector);
        oracle.setPrice(UniversalJITOracle.OracleUpdate({
            poolId: poolId,
            buyTick: -60,
            sellTick: 60,
            buyRange: 0, // invalid
            sellRange: 120,
            liquidity: 1
        }));
    }

    function test_UpdateRoundNoChangeWhenOnBoundary() public {
        // Move time to avoid PriceFrequency issues later
        vm.warp(block.timestamp + 6);
        // Call as hook
        vm.prank(hook);
        oracle.updateRoundAfterSwap(poolId, 0, -60, true); // currentTick == buyTick → no change
        OracleReport memory rpt = oracle.getPrice(poolId);
        assertEq(rpt.buyTick, -60, "buyTick unchanged");
        assertEq(rpt.buyRange, 120, "buyRange unchanged");
    }

    function test_UpdateRoundRangeCeilsToSpacing() public {
        vm.prank(hook);
        oracle.updateRoundAfterSwap(poolId, 0, -67, true);
        OracleReport memory rpt = oracle.getPrice(poolId);
        assertEq(rpt.buyRange, 120, "buyRange should floor to multiple of spacing");

        vm.prank(hook);
        oracle.updateRoundAfterSwap(poolId, 0, -71, true);
        OracleReport memory rpt2 = oracle.getPrice(poolId);
        assertEq(rpt2.buyRange, 110, "buyRange should ceil to multiple of spacing");
    }

    function test_MaxDeltaTickBoundary() public {
        // Advance time to pass MIN_FREQUENCY
        vm.warp(block.timestamp + 6);
        // delta == MAX_DELTA_TICK is allowed
        vm.prank(reporter);
        oracle.setPrice(UniversalJITOracle.OracleUpdate({
            poolId: poolId,
            buyTick: -60 + MAX_DELTA_TICK,
            sellTick: 60 + MAX_DELTA_TICK,
            buyRange: 120,
            sellRange: 120,
            liquidity: 1
        }));

        // Next update with delta = MAX_DELTA_TICK + 10 (aligned) should revert, measured from currentRound.buyTick (which is -60 + MAX_DELTA_TICK)
        vm.warp(block.timestamp + 6);
        vm.prank(reporter);
        vm.expectRevert(UniversalJITOracle.MaxDeltaTickExceeded.selector);
        oracle.setPrice(UniversalJITOracle.OracleUpdate({
            poolId: poolId,
            buyTick: (-60 + MAX_DELTA_TICK) + (MAX_DELTA_TICK + 10), // aligned and exceeds boundary
            sellTick: (60 + MAX_DELTA_TICK) + (MAX_DELTA_TICK + 10),
            buyRange: 120,
            sellRange: 120,
            liquidity: 1
        }));
    }

    function test_SafeGetPriceNotStale() public view {
        OracleReport memory rpt = oracle.getPrice(poolId);
        // timestamp fresh due to setUp; ensure below stale threshold
        assertTrue(rpt.timestamp + oracle.STALE_THRESHOLD() >= block.timestamp, "should not be stale");
    }
}

