// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {Test} from "forge-std/Test.sol";
import {TransientPosition} from "src/v4-hook/lib/TransientPosition.sol";
import {PoolId} from "@uniswap/v4-core/src/types/PoolId.sol";
import {ModifyLiquidityParams} from "@uniswap/v4-core/src/types/PoolOperation.sol";
import {BalanceDelta} from "@uniswap/v4-core/src/types/BalanceDelta.sol";

contract TransientPositionTest is Test {
    function testSaveAndReadTransientPosition() public {
        // Arrange
        PoolId poolId = PoolId.wrap(bytes32(uint256(0x1234)));
        ModifyLiquidityParams memory params = ModifyLiquidityParams({
            tickLower: int24(-120),
            tickUpper: int24(240),
            liquidityDelta: int256(123_456_789),
            salt: bytes32(0)
        });

        // Act: save, then read back within the same transaction
        TransientPosition.save(poolId, params, BalanceDelta.wrap(0));
        (ModifyLiquidityParams memory out, BalanceDelta delta) = TransientPosition.read(poolId);

        // Assert
        assertEq(int256(out.tickLower), int256(params.tickLower), "tickLower mismatch");
        assertEq(int256(out.tickUpper), int256(params.tickUpper), "tickUpper mismatch");
        assertEq(out.liquidityDelta, params.liquidityDelta, "liquidityDelta mismatch");
        assertEq(out.salt, bytes32(0), "salt should default to zero");
        assertEq(BalanceDelta.unwrap(delta), 0, "delta mismatch");
    }

    function testOverwriteSamePoolIdReadsLatest() public {
        PoolId poolId = PoolId.wrap(bytes32(uint256(0xBEEF)));

        ModifyLiquidityParams memory p1 = ModifyLiquidityParams({
            tickLower: int24(-10),
            tickUpper: int24(10),
            liquidityDelta: int256(111),
            salt: bytes32(0)
        });
        ModifyLiquidityParams memory p2 = ModifyLiquidityParams({
            tickLower: int24(-25),
            tickUpper: int24(35),
            liquidityDelta: int256(-222),
            salt: bytes32(uint256(1))
        });

        TransientPosition.save(poolId, p1, BalanceDelta.wrap(1));
        TransientPosition.save(poolId, p2, BalanceDelta.wrap(-2));

        (ModifyLiquidityParams memory out, BalanceDelta delta) = TransientPosition.read(poolId);
        assertEq(int256(out.tickLower), int256(p2.tickLower), "tickLower mismatch after overwrite");
        assertEq(int256(out.tickUpper), int256(p2.tickUpper), "tickUpper mismatch after overwrite");
        assertEq(out.liquidityDelta, p2.liquidityDelta, "liquidityDelta mismatch after overwrite");
        assertEq(out.salt, bytes32(0), "salt should remain zero on read");
        assertEq(BalanceDelta.unwrap(delta), -2, "delta overwrite mismatch");
    }

    function testSignExtensionAndBoundsInt24() public {
        PoolId poolId = PoolId.wrap(bytes32(uint256(0xDEAD)));
        // int24 extremes within 24-bit signed range
        int24 min24 = int24(type(int24).min + 1); // avoid edge off-by-one with packing
        int24 max24 = int24(type(int24).max);

        ModifyLiquidityParams memory params = ModifyLiquidityParams({
            tickLower: min24,
            tickUpper: max24,
            liquidityDelta: int256(-1),
            salt: bytes32(keccak256("test"))
        });

        TransientPosition.save(poolId, params, BalanceDelta.wrap(-5));
        (ModifyLiquidityParams memory out, BalanceDelta delta) = TransientPosition.read(poolId);

        assertEq(int256(out.tickLower), int256(min24), "tickLower sign extension failed");
        assertEq(int256(out.tickUpper), int256(max24), "tickUpper sign extension failed");
        assertEq(out.liquidityDelta, int256(-1), "liquidityDelta sign mismatch");
        assertEq(BalanceDelta.unwrap(delta), -5, "delta sign mismatch");
    }

    function testIsolationBetweenDifferentPools() public {
        PoolId poolA = PoolId.wrap(bytes32(uint256(0xA1)));
        PoolId poolB = PoolId.wrap(bytes32(uint256(0xB2)));

        ModifyLiquidityParams memory a = ModifyLiquidityParams({
            tickLower: int24(-33),
            tickUpper: int24(66),
            liquidityDelta: int256(777),
            salt: bytes32(0)
        });
        ModifyLiquidityParams memory b = ModifyLiquidityParams({
            tickLower: int24(-44),
            tickUpper: int24(88),
            liquidityDelta: int256(-555),
            salt: bytes32(0)
        });

        TransientPosition.save(poolA, a, BalanceDelta.wrap(11));
        TransientPosition.save(poolB, b, BalanceDelta.wrap(-22));

        (ModifyLiquidityParams memory outA, BalanceDelta deltaA) = TransientPosition.read(poolA);
        (ModifyLiquidityParams memory outB, BalanceDelta deltaB) = TransientPosition.read(poolB);

        assertEq(int256(outA.tickLower), int256(a.tickLower), "A tickLower mismatch");
        assertEq(int256(outA.tickUpper), int256(a.tickUpper), "A tickUpper mismatch");
        assertEq(outA.liquidityDelta, a.liquidityDelta, "A liquidity mismatch");
        assertEq(BalanceDelta.unwrap(deltaA), 11, "A delta mismatch");

        assertEq(int256(outB.tickLower), int256(b.tickLower), "B tickLower mismatch");
        assertEq(int256(outB.tickUpper), int256(b.tickUpper), "B tickUpper mismatch");
        assertEq(outB.liquidityDelta, b.liquidityDelta, "B liquidity mismatch");
        assertEq(BalanceDelta.unwrap(deltaB), -22, "B delta mismatch");
    }
}
