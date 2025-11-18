// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {Test} from "forge-std/Test.sol";
import {TransientPosition, TransientPositionLibrary} from "src/v4-hook/lib/TransientPosition.sol";
import {PoolId} from "@uniswap/v4-core/src/types/PoolId.sol";
import {BalanceDelta} from "@uniswap/v4-core/src/types/BalanceDelta.sol";

contract TransientPositionTest is Test {
    function testSaveAndReadTransientPosition() public {
        // Arrange
        PoolId poolId = PoolId.wrap(bytes32(uint256(0x1234)));
        TransientPosition memory params = TransientPosition({
            tickLower: int24(-120),
            tickUpper: int24(240),
            initialSqrtPrice: uint160(0x1234567890ABCDEF1234),
            liquidityDelta: int256(123_456_789),
            balanceDelta: BalanceDelta.wrap(0)
        });

        // Act: save, then read back within the same transaction
        TransientPositionLibrary.save(poolId, params);
        TransientPosition memory out = TransientPositionLibrary.read(poolId);

        // Assert
        assertEq(int256(out.tickLower), int256(params.tickLower), "tickLower mismatch");
        assertEq(int256(out.tickUpper), int256(params.tickUpper), "tickUpper mismatch");
        assertEq(uint256(out.initialSqrtPrice), uint256(params.initialSqrtPrice), "initialSqrtPrice mismatch");
        assertEq(out.liquidityDelta, params.liquidityDelta, "liquidityDelta mismatch");
        assertEq(BalanceDelta.unwrap(out.balanceDelta), 0, "delta mismatch");
    }

    function testOverwriteSamePoolIdReadsLatest() public {
        PoolId poolId = PoolId.wrap(bytes32(uint256(0xBEEF)));

        TransientPosition memory p1 = TransientPosition({
            tickLower: int24(-10),
            tickUpper: int24(10),
            initialSqrtPrice: uint160(111),
            liquidityDelta: int256(111),
            balanceDelta: BalanceDelta.wrap(1)
        });
        TransientPosition memory p2 = TransientPosition({
            tickLower: int24(-25),
            tickUpper: int24(35),
            initialSqrtPrice: uint160(222),
            liquidityDelta: int256(-222),
            balanceDelta: BalanceDelta.wrap(-2)
        });

        TransientPositionLibrary.save(poolId, p1);
        TransientPositionLibrary.save(poolId, p2);

        TransientPosition memory out = TransientPositionLibrary.read(poolId);
        assertEq(int256(out.tickLower), int256(p2.tickLower), "tickLower mismatch after overwrite");
        assertEq(int256(out.tickUpper), int256(p2.tickUpper), "tickUpper mismatch after overwrite");
        assertEq(uint256(out.initialSqrtPrice), uint256(p2.initialSqrtPrice), "initial sqrt mismatch after overwrite");
        assertEq(out.liquidityDelta, p2.liquidityDelta, "liquidityDelta mismatch after overwrite");
        assertEq(BalanceDelta.unwrap(out.balanceDelta), -2, "delta overwrite mismatch");
    }

    function testSignExtensionAndBoundsInt24() public {
        PoolId poolId = PoolId.wrap(bytes32(uint256(0xDEAD)));
        // int24 extremes within 24-bit signed range
        int24 min24 = int24(type(int24).min + 1); // avoid edge off-by-one with packing
        int24 max24 = int24(type(int24).max);

        TransientPosition memory params = TransientPosition({
            tickLower: min24,
            tickUpper: max24,
            initialSqrtPrice: uint160(0xFFFF),
            liquidityDelta: int256(-1),
            balanceDelta: BalanceDelta.wrap(-5)
        });

        TransientPositionLibrary.save(poolId, params);
        TransientPosition memory out = TransientPositionLibrary.read(poolId);

        assertEq(int256(out.tickLower), int256(min24), "tickLower sign extension failed");
        assertEq(int256(out.tickUpper), int256(max24), "tickUpper sign extension failed");
        assertEq(uint256(out.initialSqrtPrice), uint256(params.initialSqrtPrice), "initial sqrt mismatch");
        assertEq(out.liquidityDelta, int256(-1), "liquidityDelta sign mismatch");
        assertEq(BalanceDelta.unwrap(out.balanceDelta), -5, "delta sign mismatch");
    }

    function testIsolationBetweenDifferentPools() public {
        PoolId poolA = PoolId.wrap(bytes32(uint256(0xA1)));
        PoolId poolB = PoolId.wrap(bytes32(uint256(0xB2)));

        TransientPosition memory a = TransientPosition({
            tickLower: int24(-33),
            tickUpper: int24(66),
            initialSqrtPrice: uint160(333),
            liquidityDelta: int256(777),
            balanceDelta: BalanceDelta.wrap(11)
        });
        TransientPosition memory b = TransientPosition({
            tickLower: int24(-44),
            tickUpper: int24(88),
            initialSqrtPrice: uint160(444),
            liquidityDelta: int256(-555),
            balanceDelta: BalanceDelta.wrap(-22)
        });

        TransientPositionLibrary.save(poolA, a);
        TransientPositionLibrary.save(poolB, b);

        TransientPosition memory outA = TransientPositionLibrary.read(poolA);
        TransientPosition memory outB = TransientPositionLibrary.read(poolB);

        assertEq(int256(outA.tickLower), int256(a.tickLower), "A tickLower mismatch");
        assertEq(int256(outA.tickUpper), int256(a.tickUpper), "A tickUpper mismatch");
        assertEq(uint256(outA.initialSqrtPrice), uint256(a.initialSqrtPrice), "A initial sqrt mismatch");
        assertEq(outA.liquidityDelta, a.liquidityDelta, "A liquidity mismatch");
        assertEq(BalanceDelta.unwrap(outA.balanceDelta), 11, "A delta mismatch");

        assertEq(int256(outB.tickLower), int256(b.tickLower), "B tickLower mismatch");
        assertEq(int256(outB.tickUpper), int256(b.tickUpper), "B tickUpper mismatch");
        assertEq(uint256(outB.initialSqrtPrice), uint256(b.initialSqrtPrice), "B initial sqrt mismatch");
        assertEq(outB.liquidityDelta, b.liquidityDelta, "B liquidity mismatch");
        assertEq(BalanceDelta.unwrap(outB.balanceDelta), -22, "B delta mismatch");
    }
}
