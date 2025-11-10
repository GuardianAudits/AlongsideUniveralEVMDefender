// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

abstract contract Nonces {
    error NonceUsed();

    mapping(address => mapping(uint256 => uint256)) private _nonceBitmap;


    function isNonceUsed(address from, uint256 nonce) external view returns (bool) {
        (uint256 wordPos, uint256 bitPos) = _bitmapPositions(nonce);
        // Create a bitmask with 1 at the nonce position
        uint256 bit = 1 << bitPos;
        // Check if the bit is set in the bitmap
        return (_nonceBitmap[from][wordPos] & bit) != 0;
    }

    function _useUnorderedNonce(address from, uint256 nonce) internal {
        // Get the bitmap positions for this nonce
        (uint256 wordPos, uint256 bitPos) = _bitmapPositions(nonce);
        // Create a bitmask with 1 at the nonce position
        uint256 bit = 1 << bitPos;
        // XOR the bitmap with the bit - if the bit was already set (nonce used),
        // this will clear it and the check below will fail
        uint256 flipped = _nonceBitmap[from][wordPos] ^= bit;

        // If the bit is 0 after XOR, it means it was already set (nonce was used)
        if (flipped & bit == 0) revert NonceUsed();
    }

    function _bitmapPositions(uint256 nonce) private pure returns (uint256 wordPos, uint256 bitPos) {
        wordPos = uint248(nonce >> 8);
        bitPos = uint8(nonce);
    }

}
