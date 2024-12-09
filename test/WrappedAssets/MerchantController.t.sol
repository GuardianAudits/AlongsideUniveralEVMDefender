// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.20;

import {Test, console2} from "forge-std/Test.sol";

import {UniversalOracle} from "src/Oracle/UniversalOracle.sol";
import {MerchantController} from "src/WrappedAssets/MerchantController.sol";
import {WrapFactoryV2} from "src/WrappedAssets/WrapFactoryV2.sol";
import {WrappedAssetV2} from "src/WrappedAssets/WrappedAssetV2.sol";

import {UpgradeableBeacon} from "openzeppelin-contracts/proxy/beacon/UpgradeableBeacon.sol";

abstract contract MerchantControllerTests is Test {
    uint256 internal constant ORACLE_DECIMALS = 1 ether;

    bytes32 public constant MINTER_ROLE = keccak256("MINTER_ROLE");
    bytes32 public constant BURNER_ROLE = keccak256("BURNER_ROLE");
    bytes32 public constant WITNESS_ROLE = keccak256("WITNESS_ROLE");
    bytes32 public constant RESPONDER_ROLE = keccak256("RESPONDER_ROLE");
    bytes32 public constant EXECUTOR_ROLE = keccak256("EXECUTOR_ROLE");

    address public constant SEQUENCER_FEED_ARB = address(0x1);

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

    UniversalOracle public oracle;
    MerchantController public merchantController;
    WrapFactoryV2 public factory;
    WrappedAssetV2 public asset;

    /*
    Test a normal mint operation called by a minter
    */
    function test_mint_directly() public {
        uint256 timestamp = block.timestamp;
        uint256 nonce = 0;
        uint256 value = _mint(300 ether, nonce);
        assertEq(asset.balanceOf(MINTER), 300 ether, "Balance mimsmatch");
        _assertLastEpoch(MINTER, timestamp, value);

        value += _mint(150 ether, ++nonce);
        assertEq(asset.balanceOf(MINTER), 450 ether, "Balance mimsmatch");
        _assertLastEpoch(MINTER, timestamp, value);
    }

    /*
    Test minting normal minting by a non-minter and check it reverts
    */
    function test_mint_directly_noMinter() public {
        vm.startPrank(MULTISIG);
        merchantController.revokeRole(merchantController.MINTER_ROLE(), MINTER);
        vm.stopPrank();

        uint256 amount = 500 ether;
        uint256 expiration = block.timestamp + 1 days;
        uint256 nonce = 0;

        MerchantController.Operation memory op = MerchantController.Operation({
            opType: MerchantController.OperationType.Mint,
            asset: address(asset),
            account: MINTER,
            amount: amount,
            expiration: expiration,
            nonce: nonce
        });

        bytes32 digest = merchantController.hash(op);
        bytes memory witnessSig = _sign(WITNESS_KEY, digest);

        vm.startPrank(MINTER);
        vm.expectRevert(
            abi.encodeWithSignature(
                "AccessControlUnauthorizedAccount(address,bytes32)", MINTER, merchantController.MINTER_ROLE()
            )
        );
        merchantController.mint(address(asset), nonce, amount, expiration, witnessSig);
        vm.stopPrank();
    }

    /*
    Test minting normal minting on a blacklisted asset and check it reverts
    */
    function test_mint_directly_blacklistedAsset() public {
        vm.startPrank(MULTISIG);
        merchantController.setAssetWhitelist(address(asset), false);
        vm.stopPrank();

        uint256 amount = 500 ether;
        uint256 expiration = block.timestamp + 1 days;
        uint256 nonce = 0;

        MerchantController.Operation memory op = MerchantController.Operation({
            opType: MerchantController.OperationType.Mint,
            asset: address(asset),
            account: MINTER,
            amount: amount,
            expiration: expiration,
            nonce: nonce
        });

        bytes32 digest = merchantController.hash(op);
        bytes memory witnessSig = _sign(WITNESS_KEY, digest);

        vm.startPrank(MINTER);
        vm.expectRevert(MerchantController.AssetNotSupported.selector);
        merchantController.mint(address(asset), nonce, amount, expiration, witnessSig);
        vm.stopPrank();
    }

    /*
    Minting with signature with an amount over the minter's mint limit
    */
    function test_mint_overLimit_minter() public {
        vm.startPrank(MULTISIG);
        merchantController.setMintLimit(MINTER, 30_000 ether); // Value of 30k USD
        merchantController.setMintLimit(WITNESS, 60_000 ether); // Value of 60k USD
        vm.stopPrank();

        uint256 amount = 250 ether;
        uint256 value = merchantController.amountToUsd(address(asset), amount); // 250 uSOL at 150$ = 37.5k USD
        uint256 nonce = 0;

        // Calculate leftover and ensure the amount surpasses mint limit
        uint256 leftover = merchantController.usdToAmount(address(asset), merchantController.mintLimit(MINTER));
        uint256 leftoverValue = merchantController.amountToUsd(address(asset), leftover);

        // Mint the amount
        uint256 timestamp = block.timestamp;
        uint256 expiration = block.timestamp + 1 days;

        MerchantController.Operation memory op = MerchantController.Operation({
            opType: MerchantController.OperationType.Mint,
            asset: address(asset),
            account: MINTER,
            amount: amount,
            expiration: expiration,
            nonce: nonce
        });

        bytes32 digest = merchantController.hash(op);
        bytes memory witnessSig = _sign(WITNESS_KEY, digest);

        vm.startPrank(MINTER);
        vm.expectRevert(MerchantController.MintLimitReached.selector);
        merchantController.mint(address(asset), nonce, amount, expiration, witnessSig);
        vm.stopPrank();
    }

    /*
    Minting with signature with an amount over the minter's mint limit
    */
    function test_mint_overLimit_witness() public {
        vm.startPrank(MULTISIG);
        merchantController.setMintLimit(MINTER, 60_000 ether); // Value of 30k USD
        merchantController.setMintLimit(WITNESS, 30_000 ether); // Value of 60k USD
        vm.stopPrank();

        uint256 amount = 250 ether;
        uint256 value = merchantController.amountToUsd(address(asset), amount); // 250 uSOL at 150$ = 37.5k USD
        uint256 nonce = 0;

        // Calculate leftover and ensure the amount surpasses mint limit
        uint256 leftover = merchantController.usdToAmount(address(asset), merchantController.mintLimit(WITNESS));
        uint256 leftoverValue = merchantController.amountToUsd(address(asset), leftover);

        // Mint the amount
        uint256 timestamp = block.timestamp;
        uint256 expiration = block.timestamp + 1 days;

        MerchantController.Operation memory op = MerchantController.Operation({
            opType: MerchantController.OperationType.Mint,
            asset: address(asset),
            account: MINTER,
            amount: amount,
            expiration: expiration,
            nonce: nonce
        });

        bytes32 digest = merchantController.hash(op);
        bytes memory witnessSig = _sign(WITNESS_KEY, digest);

        vm.startPrank(MINTER);
        vm.expectRevert(MerchantController.MintLimitReached.selector);
        merchantController.mint(address(asset), nonce, amount, expiration, witnessSig);
        vm.stopPrank();
    }

    /*
    Test that the minted amount resets after 8 hours
    */
    function test_mint_resetLimit_minter_underLimit() public {
        uint256 amount1 = 500 ether;
        uint256 amount2 = 600 ether;
        uint256 value2 = merchantController.amountToUsd(address(asset), amount2);
        uint256 nonce = 0;
        _mint(amount1, nonce);

        skip(merchantController.EPOCH_DURATION());

        uint256 timestamp = block.timestamp;
        _mint(amount2, ++nonce);

        assertEq(asset.balanceOf(MINTER), 1100 ether, "Balance mimsmatch");
        _assertLastEpoch(WITNESS, timestamp, value2);
        _assertLastEpoch(MINTER, timestamp, value2);
    }

    /*
    Test that the epoch for both minter and witness can be reset by the executor
    */
    function test_mint_resetEpoch_minter() public {
        uint256 amount1 = 100 ether;
        uint256 value1 = merchantController.amountToUsd(address(asset), amount1);
        uint256 amount2 = 150 ether;
        uint256 value2 = merchantController.amountToUsd(address(asset), amount2);
        uint256 timestamp = block.timestamp;
        uint256 nonce = 0;
        _mint(amount1, nonce);

        vm.prank(EXECUTOR);
        merchantController.resetEpoch(MINTER);
        uint256 timestamp1 = block.timestamp;
        _assertLastEpoch(WITNESS, timestamp, value1);
        _assertLastEpoch(MINTER, timestamp, 0);

        vm.prank(EXECUTOR);
        merchantController.resetEpoch(WITNESS);
        uint256 timestamp2 = block.timestamp;
        _assertLastEpoch(WITNESS, timestamp, 0);

        _mint(amount2, ++nonce);

        assertEq(asset.balanceOf(MINTER), amount1 + amount2, "Balance mimsmatch");
        _assertLastEpoch(MINTER, timestamp1, value2);
        _assertLastEpoch(WITNESS, timestamp2, value2);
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
        vm.expectRevert(WrappedAssetV2.BlacklistedAddress.selector);
        asset.transfer(USER, 100 ether);
        vm.expectRevert(WrappedAssetV2.BlacklistedAddress.selector);
        asset.transferFrom(USER, BLACKLISTED_USER, 100 ether);
        vm.expectRevert(WrappedAssetV2.BlacklistedAddress.selector);
        asset.transferFrom(USER, USER2, 100 ether);
        vm.stopPrank();

        // Whitelisted users cannot transfer tokens to or from a blacklisted address
        vm.prank(BLACKLISTED_USER);
        asset.approve(USER, 100 ether);

        vm.startPrank(USER);
        vm.expectRevert(WrappedAssetV2.BlacklistedAddress.selector);
        asset.transfer(BLACKLISTED_USER, 100 ether);
        vm.expectRevert(WrappedAssetV2.BlacklistedAddress.selector);
        asset.transferFrom(BLACKLISTED_USER, USER, 100 ether);
        vm.expectRevert(WrappedAssetV2.BlacklistedAddress.selector);
        asset.transferFrom(USER, BLACKLISTED_USER, 100 ether);
        vm.stopPrank();
    }

    /*
    Test that a paused minter cannot mint by calling mint himself
    */
    function test_pauseMinter_mint_direct() public {
        vm.prank(RESPONDER);
        merchantController.pauseAccount(MINTER);

        uint256 amount = 100 ether;
        uint256 expiration = block.timestamp + 1 days;
        uint256 nonce = 0;

        MerchantController.Operation memory op = MerchantController.Operation({
            opType: MerchantController.OperationType.Mint,
            asset: address(asset),
            account: MINTER,
            amount: amount,
            expiration: expiration,
            nonce: nonce
        });

        bytes32 digest = merchantController.hash(op);
        bytes memory witnessSig = _sign(WITNESS_KEY, digest);

        vm.expectRevert(MerchantController.AccountPaused.selector);
        vm.prank(MINTER);
        merchantController.mint(address(asset), nonce, amount, expiration, witnessSig);
    }

    /*
    Test that a minter cannot mint directly if the witness is paused
    */
    function test_pauseWitness_mint_direct() public {
        vm.prank(RESPONDER);
        merchantController.pauseAccount(WITNESS);

        uint256 amount = 100 ether;
        uint256 expiration = block.timestamp + 1 days;
        uint256 nonce = 0;

        MerchantController.Operation memory op = MerchantController.Operation({
            opType: MerchantController.OperationType.Mint,
            asset: address(asset),
            account: MINTER,
            amount: amount,
            expiration: expiration,
            nonce: nonce
        });

        bytes32 digest = merchantController.hash(op);
        bytes memory witnessSig = _sign(WITNESS_KEY, digest);

        vm.expectRevert(MerchantController.AccountPaused.selector);
        vm.prank(MINTER);
        merchantController.mint(address(asset), nonce, amount, expiration, witnessSig);
    }

    /*
    Test that a paused burner cannot burn by calling burn himself
    */
    function test_pauseBurner_burn_direct() public {
        uint256 amount = 100 ether;
        deal(address(asset), BURNER, amount);

        vm.prank(RESPONDER);
        merchantController.pauseAccount(BURNER);

        vm.expectRevert(MerchantController.AccountPaused.selector);
        vm.prank(BURNER);
        merchantController.burn(address(asset), 100 ether);
    }

    /*
        - HELPER FUNCTIONS -
    */
    function _mint(uint256 amount, uint256 nonce) internal returns (uint256 value) {
        value = oracle.getLatestPrice(address(asset)) * amount / ORACLE_DECIMALS;

        uint256 expiration = block.timestamp + 1 days;

        MerchantController.Operation memory op = MerchantController.Operation({
            opType: MerchantController.OperationType.Mint,
            asset: address(asset),
            account: MINTER,
            amount: amount,
            expiration: expiration,
            nonce: nonce
        });

        bytes32 digest = merchantController.hash(op);
        bytes memory witnessSig = _sign(WITNESS_KEY, digest);

        vm.prank(MINTER);
        merchantController.mint(address(asset), nonce, amount, expiration, witnessSig);
    }

    function _sign(uint256 key, bytes32 digest) internal pure returns (bytes memory) {
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(key, digest);
        return abi.encodePacked(r, s, v);
    }

    function _assertLastEpoch(address account, uint256 timestamp, uint256 mintedValue) internal view {
        (uint48 epochTimestamp, uint208 epochMinted) = merchantController.lastEpoch(account);

        assertEq(epochTimestamp, uint48(timestamp), "Epoch timestamp");
        assertEq(epochMinted, uint192(mintedValue), "Epoch minted");

        // Assert view functions
        uint256 limitAmt = merchantController.mintLimit(account);
        uint256 viewMinted = merchantController.getMintedAmountLastEpoch(account);
        uint256 viewRemaining = merchantController.getRemainingMintLimit(account);

        assertEq(viewMinted, mintedValue, "Minted amount last epoch");
        assertEq(viewRemaining, mintedValue < limitAmt ? limitAmt - mintedValue : 0, "Remaining mint limit");
    }
}

contract MerchantControllerLocalTests is MerchantControllerTests {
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
        (RESPONDER, RESPONDER_KEY) = makeAddrAndKey("RESPONDER");

        oracle = new UniversalOracle(MULTISIG);
        oracle.initialize(makeAddr("SEQUENCER FEED"), new address[](0), new UniversalOracle.Feed[](0));

        MerchantController.Operator[] memory operators = new MerchantController.Operator[](6);
        operators[0] = MerchantController.Operator(MINTER_ROLE, MINTER, 100_000 ether);
        operators[1] = MerchantController.Operator(MINTER_ROLE, MINTER2, 120_000 ether);
        operators[2] = MerchantController.Operator(BURNER_ROLE, BURNER, 0);
        operators[3] = MerchantController.Operator(WITNESS_ROLE, WITNESS, 220_000 ether);
        operators[4] = MerchantController.Operator(EXECUTOR_ROLE, EXECUTOR, 0);
        operators[5] = MerchantController.Operator(RESPONDER_ROLE, RESPONDER, 0);

        uint256[] memory chains = new uint256[](2);
        chains[0] = 42161;
        chains[1] = 8453;

        address[] memory assets;
        merchantController = new MerchantController(MULTISIG);
        merchantController.initialize(address(oracle), operators, assets);

        WrappedAssetV2 assetImpl = new WrappedAssetV2(address(merchantController));
        UpgradeableBeacon beacon = new UpgradeableBeacon(address(assetImpl), MULTISIG);
        factory = new WrapFactoryV2(beacon, MULTISIG);

        vm.startPrank(MULTISIG);
        asset = WrappedAssetV2(factory.deployBeaconProxy("Solana (Universal)", "uSOL", MULTISIG));
        merchantController.setAssetWhitelist(address(asset), true);
        vm.stopPrank();

        oracle.setFeed(address(asset), UniversalOracle.FeedType.Manual, bytes31(uint248(150 ether)));

        skip(1 days);
    }
}
