// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {PoolId} from "@uniswap/v4-core/src/types/PoolId.sol";
import {BalanceDelta} from "@uniswap/v4-core/src/types/BalanceDelta.sol";

struct TransientPosition {
    // The lower and upper tick of the position
    int24 tickLower;
    int24 tickUpper;
    // The pool sqrtPriceX96 before the swap
    uint160 initialSqrtPrice;
    // How the liquidity was modified
    int256 liquidityDelta;
    // Net balance delta observed while the JIT position is active
    BalanceDelta balanceDelta;
}

library TransientPositionLibrary {
    // Namespace to prevent collisions with other transient storage users
    bytes32 private constant NS = keccak256("UniversalJit.TransientPosition.v1");

    // Compute a base slot unique to (namespace, this contract, poolId)
    function _baseSlot(PoolId poolId) private view returns (bytes32) {
        return keccak256(abi.encode(NS, address(this), poolId));
    }

    // Persist TransientPosition (including balance delta) to transient storage keyed by poolId
    function save(PoolId poolId, TransientPosition memory position) internal {
        bytes32 slot = _baseSlot(poolId);
        int256 deltaValue = BalanceDelta.unwrap(position.balanceDelta);
        assembly ("memory-safe") {
            // Pack tickLower and tickUpper (int24 each)
            let tickLower := and(mload(add(position, 0)), 0xFFFFFF)
            let tickUpper := and(mload(add(position, 32)), 0xFFFFFF)
            let packedTicks := or(tickLower, shl(24, tickUpper))

            // Pack initial sqrt price (uint160) together with ticks
            let sqrtPrice := and(mload(add(position, 64)), 0xFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFF)
            let packed := or(packedTicks, shl(48, sqrtPrice))
            tstore(slot, packed) // slot: packed int24 tickLower | int24 tickUpper | uint160 sqrtPrice

            // Store liquidityDelta (int256, 32 bytes)
            let liquidityDelta := mload(add(position, 96))
            tstore(add(slot, 1), liquidityDelta)

            // Store balance delta (int256, 32 bytes)
            tstore(add(slot, 2), deltaValue)
        }
    }

    // Load TransientPosition from transient storage keyed by poolId
    function read(PoolId poolId) internal view returns (TransientPosition memory position) {
        bytes32 slot = _baseSlot(poolId);
        int256 deltaValue;
        assembly ("memory-safe") {
            // Load packed ticks
            let packedTicks := tload(slot)
            // Extract int24 tickLower
            let tickLower := and(packedTicks, 0xFFFFFF)
            tickLower := signextend(2, tickLower)
            // Extract int24 tickUpper
            let tickUpper := and(shr(24, packedTicks), 0xFFFFFF)
            tickUpper := signextend(2, tickUpper)
            // Extract uint160 sqrt price
            let sqrtPrice := and(shr(48, packedTicks), 0xFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFF)

            // Load liquidityDelta (int256)
            let liquidityDelta := tload(add(slot, 1))

            // Store in struct memory layout
            mstore(add(position, 0), tickLower) // int24 tickLower (offset 0)
            mstore(add(position, 32), tickUpper) // int24 tickUpper (offset 32)
            mstore(add(position, 64), sqrtPrice) // uint160 initialSqrtPrice (offset 64)
            mstore(add(position, 96), liquidityDelta) // int256 liquidityDelta (offset 96)

            // Load stored balance delta
            deltaValue := tload(add(slot, 2))
        }
        position.balanceDelta = BalanceDelta.wrap(deltaValue);
    }

    function clear(PoolId poolId) internal {
        bytes32 slot = _baseSlot(poolId);
        assembly ("memory-safe") {
            tstore(slot, 0)
            tstore(add(slot, 1), 0)
            tstore(add(slot, 2), 0)
        }
    }

    function hasActivePosition(PoolId poolId) internal view returns (bool) {
        TransientPosition memory position = read(poolId);
        return position.liquidityDelta != 0;
    }
}
