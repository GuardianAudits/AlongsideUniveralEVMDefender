// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

abstract contract NoncesUpgradeable {
    error NonceUsed();

    struct NoncesStorage {
        mapping(address => mapping(uint256 => uint256)) _nonceBitmap;
    }

    // keccak256(abi.encode(uint256(keccak256("universal.storage.Nonces")) - 1)) & ~bytes32(uint256(0xff));
    bytes32 private constant NONCES_STORAGE_LOCATION =
        0x9fda4043e343028034f74a0c74b98e8f9361a40465e5a21df3af3d29ba3b8500;

    function isNonceUsed(address from, uint256 nonce) external view returns (bool) {
        // Get the storage
        NoncesStorage storage $ = _getNoncesStorage();

        (uint256 wordPos, uint256 bitPos) = _bitmapPositions(nonce);
        // Create a bitmask with 1 at the nonce position
        uint256 bit = 1 << bitPos;
        // Check if the bit is set in the bitmap
        return ($._nonceBitmap[from][wordPos] & bit) != 0;
    }

    function _useUnorderedNonce(address from, uint256 nonce) internal {
        // Get the storage
        NoncesStorage storage $ = _getNoncesStorage();

        // Get the bitmap positions for this nonce
        (uint256 wordPos, uint256 bitPos) = _bitmapPositions(nonce);
        // Create a bitmask with 1 at the nonce position
        uint256 bit = 1 << bitPos;
        // XOR the bitmap with the bit - if the bit was already set (nonce used),
        // this will clear it and the check below will fail
        uint256 flipped = $._nonceBitmap[from][wordPos] ^= bit;

        // If the bit is 0 after XOR, it means it was already set (nonce was used)
        if (flipped & bit == 0) revert NonceUsed();
    }

    function _bitmapPositions(uint256 nonce) private pure returns (uint256 wordPos, uint256 bitPos) {
        wordPos = uint248(nonce >> 8);
        bitPos = uint8(nonce);
    }

    function _getNoncesStorage() private pure returns (NoncesStorage storage $) {
        assembly {
            $.slot := NONCES_STORAGE_LOCATION
        }
    }
}
