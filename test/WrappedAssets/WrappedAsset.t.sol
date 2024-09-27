// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.20;

import {Test, console2} from "forge-std/Test.sol";

import {WrapFactory} from "src/WrappedAssets/WrapFactory.sol";
import {WrappedAsset} from "src/WrappedAssets/WrappedAsset.sol";

import {UpgradeableBeacon} from "openzeppelin-contracts/proxy/beacon/UpgradeableBeacon.sol";

import {BaseScript} from "script/BaseScript.sol";

abstract contract WrappedAssetTests is Test {
    address public MULTISIG;
    uint256 public MULTISIG_KEY;
    address public MINTER;
    uint256 public MINTER_KEY;
    address public MINTER2;
    uint256 public MINTER2_KEY;
    address public BURNER;
    uint256 public BURNER_KEY;
    address public USER;
    uint256 public USER_KEY;
    address public USER2;
    uint256 public USER2_KEY;
    address public BLACKLISTED_USER;
    uint256 public BLACKLISTED_USER_KEY;
    address public WITNESS;
    uint256 public WITNESS_KEY;
    address public EXECUTOR;
    uint256 public EXECUTOR_KEY;
    address public RESPONDER;
    uint256 public RESPONDER_KEY;

    WrapFactory public factory;
    WrappedAsset public asset;

    /*
    Test a normal mint operation called by a minter
    */
    function test_mint_directly() public {
        uint256 timestamp = block.timestamp;
        _mint(50_000 ether);
        assertEq(asset.balanceOf(MINTER), 50_000 ether, "Balance mimsmatch");
        _assertLastEpoch(MINTER, timestamp, 50_000 ether);

        timestamp = block.timestamp;
        _mint(25_000 ether);
        assertEq(asset.balanceOf(MINTER), 75_000 ether, "Balance mimsmatch");
        _assertLastEpoch(MINTER, timestamp, 75_000 ether);
    }

    /*
    Test minting normal minting by a non-minter
    */
    function test_mint_directly_noMinter() public {
        vm.startPrank(MULTISIG);
        asset.revokeRole(asset.MINTER_ROLE(), MINTER);
        vm.stopPrank();

        uint256 amount = 100_000 ether;
        uint256 expiration = block.timestamp + 1 days;

        WrappedAsset.Operation memory op = WrappedAsset.Operation({
            opType: WrappedAsset.OperationType.Mint,
            account: MINTER,
            amount: amount,
            expiration: expiration,
            nonce: asset.nonces(MINTER)
        });

        bytes32 digest = asset.hash(op);
        bytes memory witnessSig = _sign(WITNESS_KEY, digest);

        vm.startPrank(MINTER);
        vm.expectRevert(
            abi.encodeWithSignature("AccessControlUnauthorizedAccount(address,bytes32)", MINTER, asset.MINTER_ROLE())
        );
        asset.mint(amount, expiration, witnessSig);
        vm.stopPrank();
    }

    /*
    Test minting with a signature delegated by a minter
    */
    function test_mint_signature() public {
        uint256 amount = 100_000 ether;
        uint256 expiration = block.timestamp + 1;

        WrappedAsset.Operation memory op = WrappedAsset.Operation({
            opType: WrappedAsset.OperationType.Mint,
            account: MINTER,
            amount: amount,
            expiration: expiration,
            nonce: asset.nonces(MINTER)
        });

        bytes32 digest = asset.hash(op);
        bytes memory minterSig = _sign(MINTER_KEY, digest);
        bytes memory witnessSig = _sign(WITNESS_KEY, digest);

        asset.mint(MINTER, amount, expiration, minterSig, witnessSig);
    }

    /*
    Test minting with a signature that has expired and check it reverts
    */
    function test_mint_signature_expired() public {
        uint256 amount = 100_000 ether;
        uint256 expiration = block.timestamp - 1;

        WrappedAsset.Operation memory op = WrappedAsset.Operation({
            opType: WrappedAsset.OperationType.Mint,
            account: MINTER,
            amount: amount,
            expiration: expiration,
            nonce: asset.nonces(MINTER)
        });

        bytes32 digest = asset.hash(op);
        bytes memory minterSig = _sign(MINTER_KEY, digest);
        bytes memory witnessSig = _sign(WITNESS_KEY, digest);

        vm.startPrank(MINTER);
        vm.expectRevert(WrappedAsset.SignatureExpired.selector);
        asset.mint(MINTER, amount, expiration, minterSig, witnessSig);
        vm.stopPrank();
    }

    /*
    Test minting with a nonce that has already been used and check it reverts
    */
    function test_mint_signature_usedNonce() public {
        uint256 amount = 100_000 ether;
        uint256 expiration = block.timestamp + 1 days;

        WrappedAsset.Operation memory op = WrappedAsset.Operation({
            opType: WrappedAsset.OperationType.Mint,
            account: MINTER,
            amount: amount,
            expiration: expiration,
            nonce: asset.nonces(MINTER)
        });

        bytes32 digest = asset.hash(op);
        bytes memory minterSig = _sign(MINTER_KEY, digest);
        bytes memory witnessSig = _sign(WITNESS_KEY, digest);

        asset.mint(MINTER, amount, expiration, minterSig, witnessSig);

        _assertNonce(MINTER, op.nonce + 1);
        _assertNonce(WITNESS, 0);

        vm.expectRevert();
        asset.mint(MINTER, amount, expiration, minterSig, witnessSig);
    }

    /*
    Test minting with a minter signature and specifying a different minter
    */
    function test_mint_signature_crossMinter() public {
        uint256 amount = 100_000 ether;
        uint256 expiration = block.timestamp + 1 days;

        WrappedAsset.Operation memory op = WrappedAsset.Operation({
            opType: WrappedAsset.OperationType.Mint,
            account: MINTER2,
            amount: amount,
            expiration: expiration,
            nonce: asset.nonces(MINTER2)
        });

        bytes32 digest = asset.hash(op);
        bytes memory minterSig = _sign(MINTER_KEY, digest);
        bytes memory witnessSig = _sign(WITNESS_KEY, digest);

        vm.expectRevert(WrappedAsset.CannotMintFromOtherAccounts.selector);
        asset.mint(MINTER2, amount, expiration, minterSig, witnessSig);
    }

    /*
    Minting with signature with an amount over the witness's mint limit
    */
    function test_mint_overLimit_witness() public {
        vm.prank(MULTISIG);
        asset.setMintLimit(MINTER, 300_000 ether);

        // Randomize first amount between 1 and whatever the minter limit is
        uint256 amount = 220_000 ether;

        // Calculate leftover and ensure the amount surpasses mint limit
        uint256 leftover = amount - asset.mintLimit(WITNESS);

        // Mint the amount
        uint256 timestamp = block.timestamp;
        _mint(amount);

        // Check that only dust has been minted
        assertEq(asset.balanceOf(MINTER), asset.mintLimit(WITNESS), "Balance mimsmatch");
        _assertLastEpoch(MINTER, timestamp, asset.mintLimit(WITNESS));
        _assertLastEpoch(WITNESS, timestamp, asset.mintLimit(WITNESS));
        _assertQueue(WrappedAsset.OperationState.Waiting, MINTER, leftover, timestamp, bytes32(0x0));
    }

    /*
    Test that the minted amount resets after 8 hours
    */
    function test_mint_resetLimit_minter_underLimit() public {
        _mint(50_000 ether);

        skip(asset.EPOCH_DURATION());

        uint256 timestamp = block.timestamp;
        _mint(60_000 ether);

        assertEq(asset.balanceOf(MINTER), 110_000 ether, "Balance mimsmatch");
        _assertLastEpoch(WITNESS, timestamp, 60_000 ether);
        _assertLastEpoch(MINTER, timestamp, 60_000 ether);
    }

    /*
    Test that the minted amount resets after 8 hours and mint limit still holds
    */
    function test_mint_resetLimit_minter_overLimit() public {
        _mint(150_000 ether);
        bytes32 id1 =
            _assertQueue(WrappedAsset.OperationState.Waiting, MINTER, 50_000 ether, block.timestamp, bytes32(0x0));

        skip(asset.EPOCH_DURATION());

        uint256 timestamp = block.timestamp;
        _mint(150_000 ether);

        assertEq(asset.balanceOf(MINTER), 200_000 ether, "Balance mimsmatch");
        _assertLastEpoch(WITNESS, timestamp, 100_000 ether);
        _assertLastEpoch(MINTER, timestamp, 100_000 ether);
        _assertQueue(WrappedAsset.OperationState.Waiting, MINTER, 50_000 ether, timestamp, id1);
    }

    /*
    Test that the epoch for both minter and witness can be reset by the executor
    */
    function test_mint_resetEpoch_minter() public {
        uint256 timestamp = block.timestamp;
        _mint(150_000 ether);
        _assertQueue(WrappedAsset.OperationState.Waiting, MINTER, 50_000 ether, timestamp, bytes32(0x0));

        vm.prank(EXECUTOR);
        asset.resetEpoch(MINTER);
        uint256 timestamp1 = block.timestamp;
        _assertLastEpoch(WITNESS, timestamp, 100_000 ether);
        _assertLastEpoch(MINTER, timestamp, 0);

        vm.prank(EXECUTOR);
        asset.resetEpoch(WITNESS);
        uint256 timestamp2 = block.timestamp;
        _assertLastEpoch(WITNESS, timestamp, 0);

        _mint(150_000 ether);

        assertEq(asset.balanceOf(MINTER), 200_000 ether, "Balance mimsmatch");
        _assertLastEpoch(MINTER, timestamp1, 100_000 ether);
        _assertLastEpoch(WITNESS, timestamp2, 100_000 ether);
    }

    /*
    Test that upon reducing an existing mint limit, mint operations still queue and don't underflow
    */
    function test_mint_setMintLimit_underflow() public {
        _mint(50_000 ether);

        vm.prank(MULTISIG);
        asset.setMintLimit(MINTER, 40_000 ether);

        uint256 timestamp = block.timestamp;
        _mint(25_000 ether);

        assertEq(asset.balanceOf(MINTER), 50_000 ether, "Balance mimsmatch");
        _assertLastEpoch(MINTER, timestamp, 50_000 ether);
        _assertQueue(WrappedAsset.OperationState.Waiting, MINTER, 25_000 ether, timestamp, bytes32(0x0));
    }

    /*
    Test executing a queued mint
    */
    function test_executeQueue() public {
        uint256 timestamp = block.timestamp;
        _mint(125_000 ether);

        assertEq(asset.balanceOf(MINTER), 100_000 ether, "Balance mimsmatch");
        _assertLastEpoch(MINTER, timestamp, 100_000 ether);
        _assertQueue(WrappedAsset.OperationState.Waiting, MINTER, 25_000 ether, timestamp, bytes32(0x0));

        vm.prank(EXECUTOR);
        asset.executeQueue(MINTER, 25_000 ether, timestamp, bytes32(0x0));

        assertEq(asset.balanceOf(MINTER), 125_000 ether, "Balance after queue mimsmatch");
        _assertQueue(WrappedAsset.OperationState.Minted, MINTER, 25_000 ether, timestamp, bytes32(0x0));
    }

    /*
    Test executing multiple queued mints
    */
    function test_executeQueue_multiple() public {
        uint256 timestamp1 = block.timestamp;
        _mint(125_000 ether);

        assertEq(asset.balanceOf(MINTER), 100_000 ether, "Balance mimsmatch");
        _assertLastEpoch(MINTER, timestamp1, 100_000 ether);
        bytes32 id1 = _assertQueue(WrappedAsset.OperationState.Waiting, MINTER, 25_000 ether, timestamp1, bytes32(0x0));

        uint256 timestamp2 = block.timestamp;
        _mint(50_000 ether);

        assertEq(asset.balanceOf(MINTER), 100_000 ether, "Balance after queue mimsmatch");
        _assertQueue(WrappedAsset.OperationState.Waiting, MINTER, 50_000 ether, timestamp2, id1);

        vm.prank(EXECUTOR);
        asset.executeQueue(MINTER, 25_000 ether, timestamp1, bytes32(0x0));
        assertEq(asset.balanceOf(MINTER), 125_000 ether, "Balance after queue mimsmatch");
        _assertQueue(WrappedAsset.OperationState.Minted, MINTER, 25_000 ether, timestamp1, bytes32(0x0));

        vm.prank(EXECUTOR);
        asset.executeQueue(MINTER, 50_000 ether, timestamp2, id1);
        assertEq(asset.balanceOf(MINTER), 175_000 ether, "Balance after queue mimsmatch");
        _assertQueue(WrappedAsset.OperationState.Minted, MINTER, 50_000 ether, timestamp2, id1);
    }

    /*
    Test that a queued mint operation already executed can't be executed again
    */
    function test_executeQueue_replay() public {
        uint256 timestamp = block.timestamp;
        _mint(125_000 ether);

        vm.startPrank(EXECUTOR);
        asset.executeQueue(MINTER, 25_000 ether, timestamp, bytes32(0x0));

        vm.expectRevert(WrappedAsset.OperationAlreadyMinted.selector);
        asset.executeQueue(MINTER, 25_000 ether, timestamp, bytes32(0x0));
        vm.stopPrank();

        assertEq(asset.balanceOf(MINTER), 125_000 ether, "Balance after queue mimsmatch");
        _assertQueue(WrappedAsset.OperationState.Minted, MINTER, 25_000 ether, timestamp, bytes32(0x0));
    }

    /*
    Test that operations in the queue can't be executed once they expire
    */
    function test_executeQueue_expired() public {
        uint256 timestamp = block.timestamp;
        _mint(125_000 ether);

        assertEq(asset.balanceOf(MINTER), 100_000 ether, "Balance mimsmatch");
        _assertLastEpoch(MINTER, timestamp, 100_000 ether);
        _assertQueue(WrappedAsset.OperationState.Waiting, MINTER, 25_000 ether, timestamp, bytes32(0x0));

        skip(asset.QUEUE_EXPIRATION());

        vm.startPrank(EXECUTOR);
        vm.expectRevert(WrappedAsset.OperationExpired.selector);
        asset.executeQueue(MINTER, 25_000 ether, timestamp, bytes32(0x0));
        vm.stopPrank();

        assertEq(asset.balanceOf(MINTER), 100_000 ether, "Balance mimsmatch");
        _assertQueue(WrappedAsset.OperationState.Expired, MINTER, 25_000 ether, timestamp, bytes32(0x0));
    }

    /*
    Test that a different account cannot be used to burn tokens on behalf of burner
    */
    function test_burn_signature_otherUser() public {
        uint256 amount = 100_000 ether;
        uint256 expiration = block.timestamp + 10 days;

        deal(address(asset), USER, amount);

        WrappedAsset.Operation memory op = WrappedAsset.Operation({
            opType: WrappedAsset.OperationType.Burn,
            account: USER,
            amount: amount,
            expiration: expiration,
            nonce: asset.nonces(USER)
        });

        bytes32 digest = asset.hash(op);
        bytes memory burnerSig = _sign(BURNER_KEY, digest);

        vm.expectRevert(WrappedAsset.CannotBurnFromOtherAccounts.selector);
        asset.burn(USER, amount, expiration, burnerSig);
    }

    /*
    Test that only the fee signed by the user can be used to initiate a bridge operation
    */
    function test_initiateBridge_changeFee() public {
        uint256 amount = 100_000 ether;

        deal(address(asset), USER, amount);

        WrappedAsset.BridgeOperation memory bridgeOp = WrappedAsset.BridgeOperation({
            operation: WrappedAsset.Operation({
                opType: WrappedAsset.OperationType.InitiateBridge,
                account: USER,
                amount: amount,
                expiration: block.timestamp + 5 days,
                nonce: asset.nonces(USER)
            }),
            fee: 5 ether,
            originChain: block.chainid,
            destinationChain: 42161
        });

        bytes32 digest = asset.hash(bridgeOp);
        bytes memory userSig = _sign(USER_KEY, digest);

        vm.startPrank(BURNER);
        vm.expectRevert();
        asset.initiateBridge(USER, amount, 6 ether, 42161, block.timestamp + 5 days, userSig);
        vm.stopPrank();
    }

    /*
    Test that only tokens from the user who signed can be burnt to initiate a bridge operation
    */
    function test_initiateBridge_otherUser() public {
        uint256 amount = 100_000 ether;

        deal(address(asset), USER, amount);

        WrappedAsset.BridgeOperation memory bridgeOp = WrappedAsset.BridgeOperation({
            operation: WrappedAsset.Operation({
                opType: WrappedAsset.OperationType.InitiateBridge,
                account: USER,
                amount: amount,
                expiration: block.timestamp + 5 days,
                nonce: asset.nonces(USER)
            }),
            fee: 0,
            originChain: block.chainid,
            destinationChain: 42161
        });

        bytes32 digest = asset.hash(bridgeOp);
        bytes memory userSig = _sign(USER_KEY, digest);

        vm.startPrank(BURNER);
        vm.expectRevert(WrappedAsset.CannotBurnFromOtherAccounts.selector);
        asset.initiateBridge(USER2, amount, 0, 42161, block.timestamp + 5 days, userSig);
        vm.stopPrank();
    }

    /*
    Test that bridging can only be initiated to whitelisted chains
    */
    function test_initiateBridge_blacklistedChain() public {
        uint256 amount = 100_000 ether;

        vm.prank(MULTISIG);
        asset.setChainWhitelist(42161, false);

        deal(address(asset), USER, amount);

        WrappedAsset.BridgeOperation memory bridgeOp = WrappedAsset.BridgeOperation({
            operation: WrappedAsset.Operation({
                opType: WrappedAsset.OperationType.InitiateBridge,
                account: USER,
                amount: amount,
                expiration: block.timestamp + 5 days,
                nonce: asset.nonces(USER)
            }),
            fee: 0,
            originChain: block.chainid,
            destinationChain: 42161
        });

        bytes32 digest = asset.hash(bridgeOp);
        bytes memory userSig = _sign(USER_KEY, digest);

        vm.startPrank(BURNER);
        vm.expectRevert(WrappedAsset.ChainNotSupported.selector);
        asset.initiateBridge(USER, amount, 0, 42161, block.timestamp + 5 days, userSig);
        vm.stopPrank();
    }

    /*
    Test that initiate bridging user signature cannot be replayed
    */
    function test_initiateBridge_replay() public {
        uint256 amount = 100_000 ether;

        deal(address(asset), USER, amount * 2);

        WrappedAsset.BridgeOperation memory bridgeOp = WrappedAsset.BridgeOperation({
            operation: WrappedAsset.Operation({
                opType: WrappedAsset.OperationType.InitiateBridge,
                account: USER,
                amount: amount,
                expiration: block.timestamp + 5 days,
                nonce: asset.nonces(USER)
            }),
            fee: 0,
            originChain: block.chainid,
            destinationChain: 42161
        });

        bytes32 digest = asset.hash(bridgeOp);
        bytes memory userSig = _sign(USER_KEY, digest);

        vm.startPrank(BURNER);
        asset.initiateBridge(USER, amount, 0, 42161, block.timestamp + 5 days, userSig);

        assertEq(asset.balanceOf(USER), amount, "Balance mismatch");
        _assertNonce(USER, 1);

        vm.expectRevert();
        asset.initiateBridge(USER, amount, 0, 42161, block.timestamp + 5 days, userSig);
        vm.stopPrank();
    }

    /*
    Test that the fee cannot be changed by the minter when finishing a bridge operation
    */
    function test_finishBridge_changeFee() public {
        uint256 amount = 100_000 ether;

        WrappedAsset.BridgeOperation memory bridgeOp = WrappedAsset.BridgeOperation({
            operation: WrappedAsset.Operation({
                opType: WrappedAsset.OperationType.FinishBridge,
                account: USER,
                amount: amount,
                expiration: block.timestamp + 5 days,
                nonce: asset.nonces(WITNESS)
            }),
            fee: 5 ether,
            originChain: 42161,
            destinationChain: block.chainid
        });

        bytes32 digest = asset.hash(bridgeOp);
        bytes memory witnessSig = _sign(WITNESS_KEY, digest);

        vm.startPrank(MINTER);
        vm.expectRevert();
        asset.finishBridge(USER, WITNESS, amount, 6 ether, 42161, block.timestamp + 5 days, witnessSig);
        vm.stopPrank();
    }

    /*
    Test that blacklisted users cannot transfer or receive tokens
    */
    function test_blacklisting() public {
        deal(address(asset), USER, 100 ether);
        deal(address(asset), BLACKLISTED_USER, 100 ether);

        // Blacklist a user
        vm.prank(MULTISIG);
        asset.setUserBlacklist(BLACKLISTED_USER, true);

        // Normal users can transfer tokens with both transfer and transferFrom
        vm.prank(USER);
        asset.transfer(USER2, 100 ether);
        assertEq(asset.balanceOf(USER), 0, "Wrong user balance");
        assertEq(asset.balanceOf(USER2), 100 ether, "Wrong user 2 balance");

        vm.prank(USER2);
        asset.approve(USER, 100 ether);
        vm.prank(USER);
        asset.transferFrom(USER2, USER, 100 ether);
        assertEq(asset.balanceOf(USER), 100 ether, "Wrong user balance");
        assertEq(asset.balanceOf(USER2), 0, "Wrong user 2 balance");

        // Blacklisted users cannot transfer tokens with neither transfer nor transferFrom
        vm.startPrank(USER);
        asset.approve(BLACKLISTED_USER, 100 ether);
        asset.approve(USER, 100 ether);
        vm.stopPrank();

        vm.startPrank(BLACKLISTED_USER);
        vm.expectRevert(WrappedAsset.BlacklistedAddress.selector);
        asset.transfer(USER, 100 ether);
        vm.expectRevert(WrappedAsset.BlacklistedAddress.selector);
        asset.transferFrom(USER, BLACKLISTED_USER, 100 ether);
        vm.expectRevert(WrappedAsset.BlacklistedAddress.selector);
        asset.transferFrom(USER, USER2, 100 ether);
        vm.stopPrank();

        // Whitelisted users cannot transfer tokens to or from a blacklisted address
        vm.prank(BLACKLISTED_USER);
        asset.approve(USER, 100 ether);

        vm.startPrank(USER);
        vm.expectRevert(WrappedAsset.BlacklistedAddress.selector);
        asset.transfer(BLACKLISTED_USER, 100 ether);
        vm.expectRevert(WrappedAsset.BlacklistedAddress.selector);
        asset.transferFrom(BLACKLISTED_USER, USER, 100 ether);
        vm.expectRevert(WrappedAsset.BlacklistedAddress.selector);
        asset.transferFrom(USER, BLACKLISTED_USER, 100 ether);
        vm.stopPrank();
    }

    /*
    Test that a paused minter cannot mint by calling mint himself
    */
    function test_pauseMinter_mint_direct() public {
        vm.prank(RESPONDER);
        asset.pauseAccount(MINTER);

        uint256 expiration = block.timestamp + 1 days;

        WrappedAsset.Operation memory op = WrappedAsset.Operation({
            opType: WrappedAsset.OperationType.Mint,
            account: MINTER,
            amount: 100_000 ether,
            expiration: expiration,
            nonce: asset.nonces(MINTER)
        });

        bytes32 digest = asset.hash(op);
        bytes memory witnessSig = _sign(WITNESS_KEY, digest);

        vm.expectRevert(WrappedAsset.AccountPaused.selector);
        vm.prank(MINTER);
        asset.mint(100_000 ether, expiration, witnessSig);
    }

    /*
    Test that a minter cannot mint directly if the witness is paused
    */
    function test_pauseWitness_mint_direct() public {
        vm.prank(RESPONDER);
        asset.pauseAccount(WITNESS);

        uint256 expiration = block.timestamp + 1 days;

        WrappedAsset.Operation memory op = WrappedAsset.Operation({
            opType: WrappedAsset.OperationType.Mint,
            account: MINTER,
            amount: 100_000 ether,
            expiration: expiration,
            nonce: asset.nonces(MINTER)
        });

        bytes32 digest = asset.hash(op);
        bytes memory witnessSig = _sign(WITNESS_KEY, digest);

        vm.expectRevert(WrappedAsset.AccountPaused.selector);
        vm.prank(MINTER);
        asset.mint(100_000 ether, expiration, witnessSig);
    }

    /*
    Test that a paused minter cannot mint by delegating the signature and have someone else call it
    */
    function test_pauseMinter_mint_sig() public {
        vm.prank(RESPONDER);
        asset.pauseAccount(MINTER);

        uint256 expiration = block.timestamp + 1 days;

        WrappedAsset.Operation memory op = WrappedAsset.Operation({
            opType: WrappedAsset.OperationType.Mint,
            account: MINTER,
            amount: 100_000 ether,
            expiration: expiration,
            nonce: asset.nonces(MINTER)
        });

        bytes32 digest = asset.hash(op);
        bytes memory witnessSig = _sign(WITNESS_KEY, digest);
        bytes memory minterSig = _sign(MINTER_KEY, digest);

        vm.expectRevert(WrappedAsset.AccountPaused.selector);
        asset.mint(MINTER, 100_000 ether, expiration, witnessSig, minterSig);
    }

    /*
    Test that a paused minter cannot finish bridging
    */
    function test_pauseMinter_finishBridge() public {
        vm.prank(RESPONDER);
        asset.pauseAccount(MINTER);

        uint256 amount = 100_000 ether;
        uint256 fee = 10 ether;

        WrappedAsset.BridgeOperation memory bridgeOp = WrappedAsset.BridgeOperation({
            operation: WrappedAsset.Operation({
                opType: WrappedAsset.OperationType.FinishBridge,
                account: USER,
                amount: amount,
                expiration: block.timestamp + 5 days,
                nonce: asset.nonces(WITNESS)
            }),
            fee: fee,
            originChain: 42161,
            destinationChain: block.chainid
        });

        bytes32 digest = asset.hash(bridgeOp);
        bytes memory witnessSig = _sign(WITNESS_KEY, digest);

        vm.expectRevert(WrappedAsset.AccountPaused.selector);
        vm.prank(MINTER);
        asset.finishBridge(USER, WITNESS, amount, fee, 42161, block.timestamp + 5 days, witnessSig);
    }

    /*
    Test that a paused witness cannot be used to finish bridging
    */
    function test_pauseWitness_finishBridge() public {
        vm.prank(RESPONDER);
        asset.pauseAccount(WITNESS);

        uint256 amount = 100_000 ether;
        uint256 fee = 10 ether;

        WrappedAsset.BridgeOperation memory bridgeOp = WrappedAsset.BridgeOperation({
            operation: WrappedAsset.Operation({
                opType: WrappedAsset.OperationType.FinishBridge,
                account: USER,
                amount: amount,
                expiration: block.timestamp + 5 days,
                nonce: asset.nonces(WITNESS)
            }),
            fee: fee,
            originChain: 42161,
            destinationChain: block.chainid
        });

        bytes32 digest = asset.hash(bridgeOp);
        bytes memory witnessSig = _sign(WITNESS_KEY, digest);

        vm.expectRevert(WrappedAsset.AccountPaused.selector);
        vm.prank(MINTER);
        asset.finishBridge(USER, WITNESS, amount, fee, 42161, block.timestamp + 5 days, witnessSig);
    }

    /*
    Test that a blacklisted user cannot receive tokens from finishing bridging
    */
    function test_blacklistedUser_finishBridge() public {
        vm.prank(MULTISIG);
        asset.setUserBlacklist(USER, true);

        uint256 amount = 100_000 ether;
        uint256 fee = 10 ether;

        WrappedAsset.BridgeOperation memory bridgeOp = WrappedAsset.BridgeOperation({
            operation: WrappedAsset.Operation({
                opType: WrappedAsset.OperationType.FinishBridge,
                account: USER,
                amount: amount,
                expiration: block.timestamp + 5 days,
                nonce: asset.nonces(WITNESS)
            }),
            fee: fee,
            originChain: 42161,
            destinationChain: block.chainid
        });

        bytes32 digest = asset.hash(bridgeOp);
        bytes memory witnessSig = _sign(WITNESS_KEY, digest);

        vm.expectRevert(WrappedAsset.BlacklistedAddress.selector);
        vm.prank(MINTER);
        asset.finishBridge(USER, WITNESS, amount, fee, 42161, block.timestamp + 5 days, witnessSig);
    }

    /*
    Test that no one can mint by having the minter delegate the signature if the witness is paused
    */
    function test_pauseWitness_mint_sig() public {
        vm.prank(RESPONDER);
        asset.pauseAccount(WITNESS);

        uint256 amount = 100_000 ether;
        uint256 expiration = block.timestamp + 1;

        WrappedAsset.Operation memory op = WrappedAsset.Operation({
            opType: WrappedAsset.OperationType.Mint,
            account: MINTER,
            amount: amount,
            expiration: expiration,
            nonce: asset.nonces(MINTER)
        });

        bytes32 digest = asset.hash(op);
        bytes memory minterSig = _sign(MINTER_KEY, digest);
        bytes memory witnessSig = _sign(WITNESS_KEY, digest);

        vm.expectRevert(WrappedAsset.AccountPaused.selector);
        asset.mint(MINTER, amount, expiration, minterSig, witnessSig);
    }

    /*
    Test that a paused burner cannot burn by calling burn himself
    */
    function test_pauseBurner_burn_direct() public {
        deal(address(asset), BURNER, 100_000 ether);

        vm.prank(RESPONDER);
        asset.pauseAccount(BURNER);

        vm.expectRevert(WrappedAsset.AccountPaused.selector);
        vm.prank(BURNER);
        asset.burn(100_000 ether);
    }

    /*
    Test that a paused burner cannot burn by delegating the signature and have someone else call it
    */
    function test_pauseBurner_burn_sig() public {
        deal(address(asset), BURNER, 100_000 ether);

        vm.prank(RESPONDER);
        asset.pauseAccount(BURNER);

        uint256 expiration = block.timestamp + 10 days;

        WrappedAsset.Operation memory op = WrappedAsset.Operation({
            opType: WrappedAsset.OperationType.Burn,
            account: BURNER,
            amount: 100_000 ether,
            expiration: expiration,
            nonce: asset.nonces(BURNER)
        });

        bytes32 digest = asset.hash(op);
        bytes memory burnerSig = _sign(BURNER_KEY, digest);

        vm.expectRevert(WrappedAsset.AccountPaused.selector);
        asset.burn(BURNER, 100_000 ether, expiration, burnerSig);
    }

    /*
    Test that a paused burner cannot initiate bridging
    */
    function test_pauseBurner_initiateBridge() public {
        vm.prank(RESPONDER);
        asset.pauseAccount(BURNER);

        uint256 amount = 100_000 ether;

        deal(address(asset), USER, amount);

        WrappedAsset.BridgeOperation memory bridgeOp = WrappedAsset.BridgeOperation({
            operation: WrappedAsset.Operation({
                opType: WrappedAsset.OperationType.InitiateBridge,
                account: USER,
                amount: amount,
                expiration: block.timestamp + 5 days,
                nonce: asset.nonces(USER)
            }),
            fee: 0,
            originChain: block.chainid,
            destinationChain: 42161
        });

        bytes32 digest = asset.hash(bridgeOp);
        bytes memory userSig = _sign(USER_KEY, digest);

        vm.expectRevert(WrappedAsset.AccountPaused.selector);
        vm.prank(BURNER);
        asset.initiateBridge(USER, amount, 0, 42161, block.timestamp + 5 days, userSig);
    }

    /*
    Test that bridging cannot be initiated for a blacklisted user
    */
    function test_blacklistedUser_initiateBridge() public {
        vm.prank(MULTISIG);
        asset.setUserBlacklist(USER, true);

        uint256 amount = 100_000 ether;

        deal(address(asset), USER, amount);

        WrappedAsset.BridgeOperation memory bridgeOp = WrappedAsset.BridgeOperation({
            operation: WrappedAsset.Operation({
                opType: WrappedAsset.OperationType.InitiateBridge,
                account: USER,
                amount: amount,
                expiration: block.timestamp + 5 days,
                nonce: asset.nonces(USER)
            }),
            fee: 0,
            originChain: block.chainid,
            destinationChain: 42161
        });

        bytes32 digest = asset.hash(bridgeOp);
        bytes memory userSig = _sign(USER_KEY, digest);

        vm.expectRevert(WrappedAsset.BlacklistedAddress.selector);
        vm.prank(BURNER);
        asset.initiateBridge(USER, amount, 0, 42161, block.timestamp + 5 days, userSig);
    }

    /*
        - HELPER FUNCTIONS -
    */
    function _mint(uint256 amount) internal {
        uint256 expiration = block.timestamp + 1 days;

        WrappedAsset.Operation memory op = WrappedAsset.Operation({
            opType: WrappedAsset.OperationType.Mint,
            account: MINTER,
            amount: amount,
            expiration: expiration,
            nonce: asset.nonces(MINTER)
        });

        bytes32 digest = asset.hash(op);
        bytes memory witnessSig = _sign(WITNESS_KEY, digest);

        vm.prank(MINTER);
        asset.mint(amount, expiration, witnessSig);
    }

    function _sign(uint256 key, bytes32 digest) internal pure returns (bytes memory) {
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(key, digest);
        return abi.encodePacked(r, s, v);
    }

    function _assertNonce(address account, uint256 nonce) internal view {
        assertEq(asset.nonces(account), nonce, "Nonce");
    }

    function _assertLastEpoch(address account, uint256 timestamp, uint256 minted) internal view {
        (uint48 epochTimestamp, uint208 epochMinted) = asset.lastEpoch(account);

        assertEq(epochTimestamp, uint48(timestamp), "Epoch timestamp");
        assertEq(epochMinted, uint192(minted), "Epoch minted");

        // Assert view functions
        uint256 limitAmt = asset.mintLimit(account);
        uint256 viewMinted = asset.getMintedAmountLastEpoch(account);
        uint256 viewRemaining = asset.getRemainingMintLimit(account);

        assertEq(viewMinted, minted, "Minted amount last epoch");
        assertEq(viewRemaining, minted < limitAmt ? limitAmt - minted : 0, "Remaining mint limit");
    }

    function _assertQueue(
        WrappedAsset.OperationState expectedState,
        address account,
        uint256 amount,
        uint256 timestamp,
        bytes32 predecessor
    ) internal view returns (bytes32) {
        (bytes32 id, WrappedAsset.OperationState state) =
            asset.getQueuedOperation(account, amount, timestamp, predecessor);
        assertEq(uint256(state), uint256(expectedState), "Queue State");

        return id;
    }
}

contract WrappedAssetLocalTests is WrappedAssetTests {
    function setUp() public {
        (MULTISIG, MULTISIG_KEY) = makeAddrAndKey("MULTISIG");
        (MINTER, MINTER_KEY) = makeAddrAndKey("MINTER");
        (MINTER2, MINTER2_KEY) = makeAddrAndKey("MINTER 2");
        (BURNER, BURNER_KEY) = makeAddrAndKey("BURNER");
        (USER, USER_KEY) = makeAddrAndKey("USER");
        (USER2, USER2_KEY) = makeAddrAndKey("USER 2");
        (BLACKLISTED_USER, BLACKLISTED_USER_KEY) = makeAddrAndKey("BLACKLISTED USER");
        (WITNESS, WITNESS_KEY) = makeAddrAndKey("WITNESS");
        (EXECUTOR, EXECUTOR_KEY) = makeAddrAndKey("EXECUTOR");
        (RESPONDER, EXECUTOR_KEY) = makeAddrAndKey("RESPONDER");

        WrappedAsset assetImpl = new WrappedAsset();
        factory = new WrapFactory(address(assetImpl), MULTISIG);

        WrappedAsset.Operator[] memory operators = new WrappedAsset.Operator[](4);
        uint256[] memory chains = new uint256[](1);

        operators[0] = WrappedAsset.Operator(assetImpl.MINTER_ROLE(), MINTER, 100_000 ether);
        operators[1] = WrappedAsset.Operator(assetImpl.BURNER_ROLE(), BURNER, 0);
        operators[2] = WrappedAsset.Operator(assetImpl.WITNESS_ROLE(), WITNESS, 200_000 ether);
        operators[3] = WrappedAsset.Operator(assetImpl.EXECUTOR_ROLE(), EXECUTOR, 0);
        chains[0] = 42161;

        vm.startPrank(MULTISIG);
        address assetProxy = factory.deployBeaconProxy("Test Asset", "uAsset", MULTISIG, operators, chains);
        asset = WrappedAsset(assetProxy);

        asset.grantRole(asset.RESPONDER_ROLE(), RESPONDER);
        vm.stopPrank();

        skip(asset.EPOCH_DURATION());
    }

    /*
    Fuzz minting with signature with an amount under the minter's mint limit.
    */
    function test_fuzz_mint_signature_underLimit(uint256 amount) public {
        amount = bound(amount, 1, 100_000 ether);

        uint256 expiration = block.timestamp + 10 days;

        WrappedAsset.Operation memory op = WrappedAsset.Operation({
            opType: WrappedAsset.OperationType.Mint,
            account: MINTER,
            amount: amount,
            expiration: expiration,
            nonce: asset.nonces(MINTER)
        });

        bytes32 digest = asset.hash(op);
        bytes memory minterSig = _sign(MINTER_KEY, digest);
        bytes memory witnessSig = _sign(WITNESS_KEY, digest);

        uint256 balBefore = asset.balanceOf(MINTER);

        asset.mint(MINTER, amount, expiration, minterSig, witnessSig);

        uint256 balAfter = asset.balanceOf(MINTER);

        assertEq(balBefore, balAfter - amount, "Balance mimsmatch");
        _assertNonce(MINTER, op.nonce + 1);
        _assertNonce(WITNESS, 0);
    }

    /*
    Fuzz minting with signature with an amount over the minter's mint limit.
    */
    function test_fuzz_mint_overLimit_minter(uint256 amount1, uint256 amount2) public {
        // Randomize first amount between 1 and whatever the minter limit is
        amount1 = bound(amount1, 1, asset.mintLimit(MINTER));

        // Calculate dust and ensure second amount surpasses mint limit
        uint256 dust = asset.mintLimit(MINTER) - amount1;
        amount2 = bound(amount2, dust + 1, 1_000_000_000 ether);

        // Mint the first amount
        _mint(amount1);

        // Get balance after first amount
        uint256 balBefore = asset.balanceOf(MINTER);

        uint256 timestamp = block.timestamp;
        _mint(amount2);

        // Check that only dust has been minted
        assertEq(asset.mintLimit(MINTER), balBefore + dust, "Mint limit mismatch");
        assertEq(asset.balanceOf(MINTER), balBefore + dust, "Balance mimsmatch");
        _assertLastEpoch(MINTER, timestamp, balBefore + dust);
        _assertLastEpoch(WITNESS, timestamp, balBefore + dust);
        _assertQueue(WrappedAsset.OperationState.Waiting, MINTER, amount2 - dust, timestamp, bytes32(0x0));
    }

    function test_fuzz_burn_directly(uint256 amount) public {
        amount = bound(amount, 1, 100_000 ether);

        test_fuzz_mint_signature_underLimit(amount);
        vm.prank(MINTER);
        asset.transfer(BURNER, amount);
        assertEq(asset.balanceOf(BURNER), amount, "Balance mimsmatch");

        vm.prank(BURNER);
        asset.burn(amount);

        assertEq(asset.balanceOf(BURNER), 0, "Balance mimsmatch");
    }

    function test_fuzz_burn_directly_noBurner(uint256 amount) public {
        amount = bound(amount, 1, 100_000 ether);

        test_fuzz_mint_signature_underLimit(amount);
        vm.prank(MINTER);
        asset.transfer(BURNER, amount);
        assertEq(asset.balanceOf(BURNER), amount, "Balance mimsmatch");

        vm.expectRevert(
            abi.encodeWithSignature(
                "AccessControlUnauthorizedAccount(address,bytes32)", address(this), asset.BURNER_ROLE()
            )
        );
        asset.burn(amount);
    }

    function test_fuzz_burn_signature(uint256 amount) public {
        amount = bound(amount, 1, 100_000 ether);

        test_fuzz_mint_signature_underLimit(amount);
        vm.prank(MINTER);
        asset.transfer(BURNER, amount);

        uint256 expiration = block.timestamp + 10 days;

        WrappedAsset.Operation memory op = WrappedAsset.Operation({
            opType: WrappedAsset.OperationType.Burn,
            account: BURNER,
            amount: amount,
            expiration: expiration,
            nonce: asset.nonces(BURNER)
        });

        bytes32 digest = asset.hash(op);
        bytes memory burnerSig = _sign(BURNER_KEY, digest);

        uint256 balBefore = asset.balanceOf(BURNER);

        asset.burn(BURNER, amount, expiration, burnerSig);

        uint256 balAfter = asset.balanceOf(BURNER);

        assertEq(balAfter, balBefore - amount, "Balance mimsmatch");
    }

    function test_fuzz_initiateBridge(uint256 amount) public {
        amount = bound(amount, 1, type(uint256).max);

        deal(address(asset), USER, amount);

        WrappedAsset.BridgeOperation memory bridgeOp = WrappedAsset.BridgeOperation({
            operation: WrappedAsset.Operation({
                opType: WrappedAsset.OperationType.InitiateBridge,
                account: USER,
                amount: amount,
                expiration: block.timestamp + 5 days,
                nonce: asset.nonces(USER)
            }),
            fee: 0,
            originChain: block.chainid,
            destinationChain: 42161
        });

        bytes32 digest = asset.hash(bridgeOp);
        bytes memory userSig = _sign(USER_KEY, digest);

        vm.prank(BURNER);
        asset.initiateBridge(USER, amount, 0, 42161, block.timestamp + 5 days, userSig);

        assertEq(asset.balanceOf(USER), 0, "Balance mismatch");
        _assertNonce(USER, 1);
    }

    function test_fuzz_finishBridge(uint256 amount, uint256 fee) public {
        amount = bound(amount, 1, 100_000 ether);
        fee = bound(amount, 0, amount - 1);

        WrappedAsset.BridgeOperation memory bridgeOp = WrappedAsset.BridgeOperation({
            operation: WrappedAsset.Operation({
                opType: WrappedAsset.OperationType.FinishBridge,
                account: USER,
                amount: amount,
                expiration: block.timestamp + 5 days,
                nonce: asset.nonces(WITNESS)
            }),
            fee: fee,
            originChain: 42161,
            destinationChain: block.chainid
        });

        bytes32 digest = asset.hash(bridgeOp);
        bytes memory witnessSig = _sign(WITNESS_KEY, digest);

        vm.prank(MINTER);
        asset.finishBridge(USER, WITNESS, amount, fee, 42161, block.timestamp + 5 days, witnessSig);

        assertEq(asset.balanceOf(USER), amount - fee, "Balance mismatch");
        assertEq(asset.balanceOf(MINTER), fee, "Balance mismatch");
        _assertNonce(WITNESS, 1);
    }
}

contract WrappedAssetForkTests is WrappedAssetTests {
    string public constant FORK_ENVIRONMENT = "production";
    uint256 public constant FORK_CHAIN = 8453;

    function setUp() public {
        BaseScript script = new BaseScript();
        script.loadEnv(FORK_ENVIRONMENT, FORK_CHAIN);

        factory = script.factory();
        UpgradeableBeacon beacon = script.beacon();

        (,, address assetAddr) = script.assets(0);
        asset = WrappedAsset(assetAddr);

        MULTISIG = script.multisig();

        (MINTER, MINTER_KEY) = makeAddrAndKey("MINTER");
        (MINTER2, MINTER2_KEY) = makeAddrAndKey("MINTER 2");
        (BURNER, BURNER_KEY) = makeAddrAndKey("BURNER");
        (USER, USER_KEY) = makeAddrAndKey("USER");
        (USER2, USER2_KEY) = makeAddrAndKey("USER 2");
        (BLACKLISTED_USER, BLACKLISTED_USER_KEY) = makeAddrAndKey("BLACKLISTED USER");
        (WITNESS, WITNESS_KEY) = makeAddrAndKey("WITNESS");
        (EXECUTOR, EXECUTOR_KEY) = makeAddrAndKey("EXECUTOR");
        (RESPONDER, RESPONDER_KEY) = makeAddrAndKey("RESPONDER");

        address newImplementation = address(new WrappedAsset());

        vm.startPrank(MULTISIG);
        beacon.upgradeTo(newImplementation);

        asset.grantRole(asset.MINTER_ROLE(), MINTER);
        asset.grantRole(asset.MINTER_ROLE(), MINTER2);
        asset.grantRole(asset.BURNER_ROLE(), BURNER);
        asset.grantRole(asset.WITNESS_ROLE(), WITNESS);
        asset.grantRole(asset.EXECUTOR_ROLE(), EXECUTOR);
        asset.grantRole(asset.RESPONDER_ROLE(), RESPONDER);

        asset.setMintLimit(MINTER, 100_000 ether);
        asset.setMintLimit(WITNESS, 200_000 ether);

        asset.setUserBlacklist(BLACKLISTED_USER, true);
        vm.stopPrank();
    }

    function test_assertEpochTime() public {
        assertEq(asset.EPOCH_DURATION(), 8 hours, "Epoch Duration not updated.");
    }
}
