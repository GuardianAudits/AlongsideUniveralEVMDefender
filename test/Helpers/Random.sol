// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

/// @title Random
/// @notice Deterministic pseudo-random generator for fuzz helpers/tests
contract Random {
    bytes32 internal _seed;

    constructor(bytes32 seed_) {
        _seed = seed_;
    }

    function setSeed(bytes32 seed_) public {
        _seed = seed_;
    }

    function seed() public view returns (bytes32) {
        return _seed;
    }

    function randomUint256() public returns (uint256 value) {
        _seed = keccak256(abi.encode(_seed));
        value = uint256(_seed);
    }

    function randomInt256() public returns (int256 value) {
        _seed = keccak256(abi.encode(_seed));
        value = int256(uint256(_seed));
    }

    function randomBool() public returns (bool value) {
        _seed = keccak256(abi.encode(_seed));
        value = uint256(_seed) & 1 == 1;
    }

    function randomAddress() public returns (address value) {
        _seed = keccak256(abi.encode(_seed));
        value = address(uint160(uint256(_seed)));
    }

    function randomUint256Bounded(uint256 maxExclusive) public returns (uint256 value) {
        require(maxExclusive > 0, "maxExclusive must be > 0");
        _seed = keccak256(abi.encode(_seed));
        value = uint256(_seed) % maxExclusive;
    }

    function randomInt256Bounded(int256 minInclusive, int256 maxExclusive) public returns (int256 value) {
        require(maxExclusive > minInclusive, "invalid bounds");
        _seed = keccak256(abi.encode(_seed));
        uint256 span = uint256(int256(maxExclusive - minInclusive));
        value = int256(uint256(_seed) % span) + minInclusive;
    }
}

