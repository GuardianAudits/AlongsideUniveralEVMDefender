// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.20;

import {TestsBase, console2} from "./TestsBase.sol";

import {
    DEV_MINTER,
    DEV_MINTER_KEY,
    DEV_BURNER,
    DEV_BURNER_KEY,
    DEV_WITNESS,
    DEV_WITNESS_KEY,
    Asset
} from "script/Config.sol";
import {DevDeploymentScript} from "script/DevDeployment.s.sol";

import {WrappedAsset} from "src/WrappedAssets/WrappedAsset.sol";

contract WrappedAssetTest is TestsBase {
    address public WITNESS;
    uint256 public WITNESS_KEY;

    address public MINTER;
    uint256 public MINTER_KEY;

    address public BURNER;
    uint256 public BURNER_KEY;

    address public USER;
    uint256 public USER_KEY;

    function setUp() public override {
        super.run();

        (MINTER, MINTER_KEY) = (DEV_MINTER, DEV_MINTER_KEY);
        (BURNER, BURNER_KEY) = (DEV_BURNER, DEV_BURNER_KEY);
        (WITNESS, WITNESS_KEY) = (DEV_WITNESS, DEV_WITNESS_KEY);

        (USER, USER_KEY) = makeAddrAndKey("USER");
    }

    function test_fuzz_mint_signature(uint256 amount)
        public
        returns (bytes memory minterSig, bytes memory witnessSig)
    {
        console2.log(assets.length);
        WrappedAsset asset = WrappedAsset(assets[0].deployedAddress);
        amount = bound(amount, 1, type(uint256).max);

        if (amount > 100_000 ether) {
            vm.startPrank(multisig);
            asset.setMintLimit(MINTER, amount);
            asset.setMintLimit(WITNESS, amount);
            vm.stopPrank();
        }

        uint256 expiration = block.timestamp + 10 days;

        WrappedAsset.Operation memory op = WrappedAsset.Operation({
            operation: WrappedAsset.OperationType.Mint,
            merchant: MINTER,
            amount: amount,
            expiration: expiration,
            nonce: asset.nonces(MINTER)
        });

        bytes32 digest = asset.hashOperation(op);
        minterSig = _sign(MINTER_KEY, digest);
        witnessSig = _sign(WITNESS_KEY, digest);

        uint256 balBefore = asset.balanceOf(MINTER);

        asset.mint(MINTER, amount, expiration, minterSig, witnessSig);

        uint256 balAfter = asset.balanceOf(MINTER);

        assertEq(balBefore, balAfter - amount, "Balance mimsmatch");
    }

    function test_fuzz_burn_signature(uint256 amount) public returns (bytes memory burnerSig) {
        WrappedAsset asset = WrappedAsset(assets[0].deployedAddress);

        amount = bound(amount, 1, type(uint256).max);

        test_fuzz_mint_signature(amount);
        vm.prank(MINTER);
        asset.transfer(BURNER, amount);

        uint256 expiration = block.timestamp + 10 days;

        WrappedAsset.Operation memory op = WrappedAsset.Operation({
            operation: WrappedAsset.OperationType.Burn,
            merchant: BURNER,
            amount: amount,
            expiration: expiration,
            nonce: asset.nonces(BURNER)
        });

        bytes32 digest = asset.hashOperation(op);
        burnerSig = _sign(BURNER_KEY, digest);

        uint256 balBefore = asset.balanceOf(BURNER);

        asset.burn(BURNER, amount, expiration, burnerSig);

        uint256 balAfter = asset.balanceOf(BURNER);

        assertEq(balAfter, balBefore - amount, "Balance mimsmatch");
    }

    function _sign(uint256 key, bytes32 digest) internal pure returns (bytes memory) {
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(key, digest);
        return abi.encodePacked(r, s, v);
    }

    // function test_fuzz_mint_direct(uint256 amount) public {
    //     amount = bound(amount, 1, type(uint256).max);
    //     uint256 balBefore = asset.balanceOf(USER);

    //     _mintTokens(USER, amount);

    //     uint256 balAfter = asset.balanceOf(USER);

    //     assertEq(balBefore, balAfter - amount, "Balance mismatch");
    // }

    // function test_mint_direct_nonMinter() public {
    //     vm.expectRevert();
    //     asset.mint(USER, 20 ether);
    // }

    // function test_fuzz_mint_signature(uint256 amount) public returns (bytes memory signature) {
    //     address user = USER;
    //     amount = bound(amount, 1, type(uint256).max);
    //     uint256 expiration = block.timestamp + 10 days;

    //     signature = _createMintSignature(user, amount, expiration);

    //     uint256 balBefore = asset.balanceOf(user);

    //     asset.mint(user, amount, expiration, signature);

    //     uint256 balAfter = asset.balanceOf(user);

    //     assertEq(balBefore, balAfter - amount, "Balance mimsmatch");
    // }

    // function test_mint_signature_nonMinter() public {
    //     bytes32 messageHash = asset.computeHash(asset.MINT_TYPEHASH(), USER, 20 ether, block.timestamp + 10 days);

    //     (uint8 v, bytes32 r, bytes32 s) = vm.sign(BURNER_KEY, messageHash);
    //     bytes memory signature = abi.encodePacked(r, s, v);

    //     vm.expectRevert();
    //     asset.mint(USER, 20 ether, block.timestamp + 10 days, signature);
    // }

    // function test_mint_signature_expired() public {
    //     uint256 expiration = block.timestamp + 5 days;

    //     bytes32 messageHash = asset.computeHash(asset.MINT_TYPEHASH(), USER, 10 ether, expiration);

    //     (uint8 v, bytes32 r, bytes32 s) = vm.sign(MINTER_KEY, messageHash);
    //     bytes memory signature = abi.encodePacked(r, s, v);

    //     skip(5 days + 1);

    //     vm.expectRevert(WrappedAsset.SignatureExpired.selector);
    //     asset.mint(USER, 10 ether, expiration, signature);
    // }

    // function test_mint_signature_replay() public {
    //     bytes memory signature = test_fuzz_mint_signature(20 ether);

    //     vm.expectRevert(WrappedAsset.SignatureUsed.selector);
    //     asset.mint(USER, 20 ether, block.timestamp + 10 days, signature);
    // }

    // function test_mint_signature_reuse_diffAsset() public {
    //     WrappedAsset asset2 = WrappedAsset(_deployNewAsset("Test Wrapped Asset 2", "TWA2"));

    //     uint256 expiration = block.timestamp + 5 days;

    //     bytes32 messageHash = asset.computeHash(asset.MINT_TYPEHASH(), USER, 10 ether, expiration);

    //     (uint8 v, bytes32 r, bytes32 s) = vm.sign(MINTER_KEY, messageHash);
    //     bytes memory signature = abi.encodePacked(r, s, v);

    //     vm.expectRevert();
    //     asset2.mint(USER, 10 ether, expiration, signature);
    // }

    // function test_mint_signature_reuse_diffChain() public {
    //     uint256 expiration = block.timestamp + 5 days;

    //     bytes32 messageHash = asset.computeHash(asset.MINT_TYPEHASH(), USER, 10 ether, expiration);

    //     (uint8 v, bytes32 r, bytes32 s) = vm.sign(MINTER_KEY, messageHash);
    //     bytes memory signature = abi.encodePacked(r, s, v);

    //     vm.chainId(2);

    //     vm.expectRevert();
    //     asset.mint(USER, 10 ether, expiration, signature);
    // }

    // function test_mint_signature_change() public {
    //     uint256 expiration = block.timestamp + 5 days;

    //     bytes32 messageHash = asset.computeHash(asset.MINT_TYPEHASH(), USER, 10 ether, expiration);

    //     (uint8 v, bytes32 r, bytes32 s) = vm.sign(MINTER_KEY, messageHash);
    //     bytes memory signature = abi.encodePacked(r, s, v);

    //     vm.expectRevert();
    //     asset.mint(USER, 10 ether, expiration + 1, signature);

    //     vm.expectRevert();
    //     asset.mint(makeAddr("USER 2"), 10 ether, expiration, signature);

    //     vm.expectRevert();
    //     asset.mint(USER, 10 ether + 1, expiration, signature);
    // }

    // function test_fuzz_burn_direct(uint256 amount) public {
    //     amount = bound(amount, 2, type(uint256).max);
    //     _mintTokens(BURNER, amount);

    //     uint256 balBefore = asset.balanceOf(BURNER);

    //     vm.prank(BURNER);
    //     asset.burn(amount);

    //     uint256 balAfter = asset.balanceOf(BURNER);

    //     assertEq(balAfter, balBefore - amount, "Balance mismatch");
    // }

    // function test_burn_direct_nonBurner() public {
    //     _mintTokens(address(this), 20 ether);

    //     vm.expectRevert();
    //     asset.burn(20 ether);
    // }

    // function test_fuzz_burn_signature(uint256 amount) public returns (bytes memory signature) {
    //     amount = bound(amount, 1, type(uint256).max);

    //     _mintTokens(BURNER, amount);

    //     uint256 expiration = block.timestamp + 10 days;

    //     signature = _createBurnSignature(BURNER, amount, expiration);

    //     uint256 balBefore = asset.balanceOf(BURNER);

    //     asset.burn(BURNER, amount, expiration, signature);

    //     uint256 balAfter = asset.balanceOf(BURNER);

    //     assertEq(balAfter, balBefore - amount, "Balance mimsmatch");
    // }

    // function test_burn_signature_nonBurner() public {
    //     _mintTokens(BURNER, 20 ether);
    //     bytes32 messageHash = asset.computeHash(asset.BURN_TYPEHASH(), BURNER, 20 ether, block.timestamp + 10 days);

    //     (uint8 v, bytes32 r, bytes32 s) = vm.sign(MINTER_KEY, messageHash);
    //     bytes memory signature = abi.encodePacked(r, s, v);

    //     vm.expectRevert();
    //     asset.burn(BURNER, 20 ether, block.timestamp + 10 days, signature);
    // }

    // function test_burn_signature_expired() public {
    //     _mintTokens(BURNER, 10 ether);
    //     uint256 expiration = block.timestamp + 5 days;

    //     bytes32 messageHash = asset.computeHash(asset.BURN_TYPEHASH(), BURNER, 10 ether, expiration);

    //     (uint8 v, bytes32 r, bytes32 s) = vm.sign(BURNER_KEY, messageHash);
    //     bytes memory signature = abi.encodePacked(r, s, v);

    //     skip(5 days + 1);

    //     vm.expectRevert(WrappedAsset.SignatureExpired.selector);
    //     asset.burn(BURNER, 10 ether, expiration, signature);
    // }

    // function test_burn_signature_replay() public {
    //     _mintTokens(BURNER, 20 ether);
    //     bytes memory signature = test_fuzz_burn_signature(20 ether);

    //     vm.expectRevert(WrappedAsset.SignatureUsed.selector);
    //     asset.burn(BURNER, 20 ether, block.timestamp + 10 days, signature);
    // }

    // function test_burn_signature_reuse_diffAsset() public {
    //     _mintTokens(BURNER, 10 ether);
    //     WrappedAsset asset2 = WrappedAsset(_deployNewAsset("Test Wrapped Asset 2", "TWA2"));

    //     uint256 expiration = block.timestamp + 5 days;

    //     bytes32 messageHash = asset.computeHash(asset.BURN_TYPEHASH(), BURNER, 10 ether, expiration);

    //     (uint8 v, bytes32 r, bytes32 s) = vm.sign(BURNER_KEY, messageHash);
    //     bytes memory signature = abi.encodePacked(r, s, v);

    //     vm.expectRevert();
    //     asset2.burn(BURNER, 10 ether, expiration, signature);
    // }

    // function test_burn_signature_reuse_diffChain() public {
    //     uint256 expiration = block.timestamp + 5 days;

    //     bytes32 messageHash = asset.computeHash(asset.BURN_TYPEHASH(), USER, 10 ether, expiration);

    //     (uint8 v, bytes32 r, bytes32 s) = vm.sign(BURNER_KEY, messageHash);
    //     bytes memory signature = abi.encodePacked(r, s, v);

    //     vm.chainId(2);

    //     vm.expectRevert();
    //     asset.mint(BURNER, 10 ether, expiration, signature);
    // }

    // function test_burn_signature_change() public {
    //     uint256 expiration = block.timestamp + 5 days;

    //     bytes32 messageHash = asset.computeHash(asset.BURN_TYPEHASH(), USER, 10 ether, expiration);

    //     (uint8 v, bytes32 r, bytes32 s) = vm.sign(BURNER_KEY, messageHash);
    //     bytes memory signature = abi.encodePacked(r, s, v);

    //     vm.expectRevert();
    //     asset.burn(BURNER, 10 ether, expiration + 1, signature);

    //     vm.expectRevert();
    //     asset.burn(USER, 10 ether, expiration, signature);

    //     vm.expectRevert();
    //     asset.burn(BURNER, 10 ether + 1, expiration, signature);
    // }

    // function _mintTokens(address user, uint256 amount) internal {
    //     vm.prank(MINTER);
    //     asset.mint(user, amount);
    // }

    // function _createMintSignature(address user, uint256 amount, uint256 expiration)
    //     internal
    //     view
    //     returns (bytes memory)
    // {
    //     bytes32 messageHash = asset.computeHash(asset.MINT_TYPEHASH(), user, amount, expiration);

    //     (uint8 v, bytes32 r, bytes32 s) = vm.sign(MINTER_KEY, messageHash);
    //     return abi.encodePacked(r, s, v);
    // }

    // function _createBurnSignature(address user, uint256 amount, uint256 expiration)
    //     internal
    //     view
    //     returns (bytes memory)
    // {
    //     bytes32 messageHash = asset.computeHash(asset.BURN_TYPEHASH(), user, amount, expiration);

    //     (uint8 v, bytes32 r, bytes32 s) = vm.sign(BURNER_KEY, messageHash);
    //     return abi.encodePacked(r, s, v);
    // }
}
