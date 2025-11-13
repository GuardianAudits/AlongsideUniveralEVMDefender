// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {PoolId} from "@uniswap/v4-core/src/types/PoolId.sol";
import {ModifyLiquidityParams} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {BalanceDelta} from "@uniswap/v4-core/src/types/BalanceDelta.sol";

library TransientPosition {
    // Namespace to prevent collisions with other transient storage users
    bytes32 private constant NS = keccak256("UniversalJit.TransientPosition.v1");

    // Compute a base slot unique to (namespace, this contract, poolId)
    function _baseSlot(PoolId poolId) private view returns (bytes32) {
        return keccak256(abi.encode(NS, address(this), poolId));
    }

    // Persist ModifyLiquidityParams (subset) and balance delta to transient storage keyed by poolId
    function save(PoolId poolId, ModifyLiquidityParams memory params, BalanceDelta delta) internal {
        bytes32 slot = _baseSlot(poolId);
        int256 deltaValue = BalanceDelta.unwrap(delta);
        assembly ("memory-safe") {
            // Pack tickLower and tickUpper (int24 each)
            let tickLower := and(mload(add(params, 0)), 0xFFFFFF)
            let tickUpper := and(mload(add(params, 32)), 0xFFFFFF)
            let packedTicks := or(tickLower, shl(24, tickUpper))
            tstore(slot, packedTicks) // slot: packed int24 tickLower | int24 tickUpper

            // Store liquidityDelta (int256, 32 bytes)
            let liquidityDelta := mload(add(params, 64))
            tstore(add(slot, 1), liquidityDelta)

            // Store balance delta (int256, 32 bytes)
            tstore(add(slot, 2), deltaValue)
        }
    }

    // Load ModifyLiquidityParams (subset) from transient storage keyed by poolId
    function read(PoolId poolId) internal view returns (ModifyLiquidityParams memory params, BalanceDelta delta) {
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

            // Load liquidityDelta (int256)
            let liquidityDelta := tload(add(slot, 1))

            // Store in struct memory layout
            mstore(add(params, 0), tickLower) // int24 tickLower (offset 0)
            mstore(add(params, 32), tickUpper) // int24 tickUpper (offset 32)
            mstore(add(params, 64), liquidityDelta) // int256 liquidityDelta (offset 64)
            // bytes32 salt left as default (0)

            // Load stored balance delta
            deltaValue := tload(add(slot, 2))
        }
        delta = BalanceDelta.wrap(deltaValue);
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
        (ModifyLiquidityParams memory params,) = read(poolId);
        return params.liquidityDelta != 0;
    }
}
