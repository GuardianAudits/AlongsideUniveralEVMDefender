// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.20;

import {UniversalTestsBase, console} from "test/UniversalTestsBase.sol";

import {UniversalOracle} from "src/Oracle/UniversalOracle.sol";
import {MerchantController} from "src/WrappedAssets/MerchantController.sol";
import {MerchantL2} from "src/Merchant/MerchantL2.sol";
import {WrapFactoryV2} from "src/WrappedAssets/WrapFactoryV2.sol";
import {WrappedAssetV2} from "src/WrappedAssets/WrappedAssetV2.sol";

import {UpgradeableBeacon} from "openzeppelin-contracts/proxy/beacon/UpgradeableBeacon.sol";

abstract contract MerchantControllerTests is UniversalTestsBase {
    struct AccountState {
        uint256 usdcBalance;
        uint256 assetBalance;
    }

    /*
        Test a normal mint and sell operation
    */
    function test_mint_and_sell() public {
        uint256 usdcAmount = 1_000 * 1e6;
        uint256 assetAmount = 100 ether;
        address asset = address(assets[0]);
        uint256 assetValue = merchantController.amountToUsd(asset, assetAmount);

        // Deal the tokens
        deal(address(usdcBase), USER, usdcAmount);

        (AccountState memory preUserState, AccountState memory preMerchantState) = _getAccountStates();

        uint256 timestamp = block.timestamp;
        _mintAndSell(asset, assetAmount, usdcAmount, 1);

        _assertPostMintAndSell(preUserState, preMerchantState, usdcAmount, assetAmount, assetValue, timestamp);
    }

    function test_fuzz_mint_and_sell_under_limit(uint256 usdcAmount, uint256 assetAmount) public {
        address asset = address(assets[0]);
        uint256 mintLimitValue = _getMinMintLimit(address(merchantBase), WITNESS);
        uint256 mintLimitAsset = merchantController.usdToAmount(asset, mintLimitValue);

        usdcAmount = bound(usdcAmount, 1, 100_000_000 * 1e6);
        assetAmount = bound(assetAmount, 1, mintLimitAsset);

        uint256 assetValue = merchantController.amountToUsd(asset, assetAmount);

        // Deal the tokens
        deal(address(usdcBase), USER, usdcAmount);

        (AccountState memory preUserState, AccountState memory preMerchantState) = _getAccountStates();

        uint256 timestamp = block.timestamp;
        _mintAndSell(asset, assetAmount, usdcAmount, 1);

        _assertPostMintAndSell(preUserState, preMerchantState, usdcAmount, assetAmount, assetValue, timestamp);
    }

    /*
        Test a normal mint and sell operation
    */
    function test_buy_and_burn() public {
        uint256 usdcAmount = 1_000 * 1e6;
        uint256 assetAmount = 100 ether;
        address asset = address(assets[0]);
        uint256 assetValue = merchantController.amountToUsd(asset, assetAmount);

        // Deal the tokens
        deal(asset, USER, assetAmount);
        deal(address(usdcBase), address(merchantBase), usdcAmount);

        (AccountState memory preUserState, AccountState memory preMerchantState) = _getAccountStates();

        uint256 timestamp = block.timestamp;
        _buyAndBurn(asset, assetAmount, usdcAmount, 1);

        _assertPostBuyAndBurn(preUserState, preMerchantState, usdcAmount, assetAmount);
    }

    function test_fuzz_buy_and_burn(uint256 usdcAmount, uint256 assetAmount) public {
        usdcAmount = bound(usdcAmount, 1, 100_000_000 * 1e6);
        assetAmount = bound(assetAmount, 1, 100_000_000 ether);

        address asset = address(assets[0]);
        uint256 assetValue = merchantController.amountToUsd(asset, assetAmount);

        // Deal the tokens
        deal(asset, USER, assetAmount);
        deal(address(usdcBase), address(merchantBase), usdcAmount);

        (AccountState memory preUserState, AccountState memory preMerchantState) = _getAccountStates();

        uint256 timestamp = block.timestamp;
        _buyAndBurn(asset, assetAmount, usdcAmount, 1);

        _assertPostBuyAndBurn(preUserState, preMerchantState, usdcAmount, assetAmount);
    }

    /*
        UTILITY FUNCTIONS
    */

    function _assertPostMintAndSell(AccountState memory preUserState, AccountState memory preMerchantState, uint256 usdcAmount, uint256 assetAmount, uint256 assetValue, uint256 timestamp) internal {
        (AccountState memory postUserState, AccountState memory postMerchantState) = _getAccountStates();

        assertEq(preUserState.usdcBalance - usdcAmount, postUserState.usdcBalance, "User USDC Balance not decreased");
        assertEq(preUserState.assetBalance + assetAmount, postUserState.assetBalance, "User Asset Balance not increased");

        assertEq(preMerchantState.usdcBalance + usdcAmount, postMerchantState.usdcBalance, "Merchant USDC Balance not increased");
        assertEq(preMerchantState.assetBalance, 0, "Merchant has leftover assets");

        _assertLastEpoch(WITNESS, timestamp, assetValue);
        _assertLastEpoch(address(merchantBase), timestamp, assetValue);
    }

    function _assertPostBuyAndBurn(AccountState memory preUserState, AccountState memory preMerchantState, uint256 usdcAmount, uint256 assetAmount) internal {
        (AccountState memory postUserState, AccountState memory postMerchantState) = _getAccountStates();

        assertEq(preUserState.usdcBalance + usdcAmount, postUserState.usdcBalance, "User USDC Balance not decreased");
        assertEq(preUserState.assetBalance - assetAmount, postUserState.assetBalance, "User Asset Balance not increased");

        assertEq(preMerchantState.usdcBalance - usdcAmount, postMerchantState.usdcBalance, "Merchant USDC Balance not increased");
        assertEq(preMerchantState.assetBalance, 0, "Merchant has leftover assets");
    }

    function _getMinMintLimit(address account1, address account2) internal view returns (uint256) {
        uint256 mintLimit1 = merchantController.mintLimit(account1);
        uint256 mintLimit2 = merchantController.mintLimit(account2);
        return mintLimit1 < mintLimit2 ? mintLimit1 : mintLimit2;
    }

    function _getAccountStates() internal view returns (AccountState memory preUserState, AccountState memory preMerchantState) {
        preUserState = _getAccountState(USER);
        preMerchantState = _getAccountState(address(merchantBase));

        if (!VERBOSE) return (preUserState, preMerchantState);
        console.log("--- User State: ---");
        _printAccountState(preUserState);
        console.log("--- Merchant State: ---");
        _printAccountState(preMerchantState);
    }

    function _getAccountState(address account) internal view returns (AccountState memory) {
        return AccountState({
            usdcBalance: usdcBase.balanceOf(account),
            assetBalance: assets[0].balanceOf(account)
        });
    }

    function _printAccountState(AccountState memory state) internal view {
        if (!VERBOSE) return;
        console.log("USDC Balance:", state.usdcBalance);
        console.log("Asset Balance:", state.assetBalance);
    }

    // /*
    // Test minting normal minting by a non-minter and check it reverts
    // */
    // function test_mint_directly_noMinter() public {
    //     vm.startPrank(MULTISIG);
    //     merchantController.revokeRole(MERCHANT_ROLE, MERCHANT);
    //     vm.stopPrank();

    //     uint256 amount = 500 ether;
    //     uint256 expiration = block.timestamp + 1 days;
    //     uint256 nonce = 0;

    //     MerchantController.Operation memory op = MerchantController.Operation({
    //         opType: MerchantController.OperationType.Mint,
    //         asset: address(asset),
    //         account: MERCHANT,
    //         amount: amount,
    //         expiration: expiration,
    //         nonce: nonce
    //     });

    //     bytes32 digest = merchantController.hash(op);
    //     bytes memory witnessSig = _sign(WITNESS_KEY, digest);

    //     vm.startPrank(MERCHANT);
    //     vm.expectRevert(
    //         abi.encodeWithSignature(
    //             "AccessControlUnauthorizedAccount(address,bytes32)", MERCHANT, MERCHANT_ROLE
    //         )
    //     );
    //     merchantController.mint(address(asset), nonce, amount, expiration, witnessSig);
    //     vm.stopPrank();
    // }

    // /*
    // Test minting normal minting on a blacklisted asset and check it reverts
    // */
    // function test_mint_directly_blacklistedAsset() public {
    //     vm.startPrank(MULTISIG);
    //     merchantController.setAssetWhitelist(address(asset), false);
    //     vm.stopPrank();

    //     uint256 amount = 500 ether;
    //     uint256 expiration = block.timestamp + 1 days;
    //     uint256 nonce = 0;

    //     MerchantController.Operation memory op = MerchantController.Operation({
    //         opType: MerchantController.OperationType.Mint,
    //         asset: address(asset),
    //         account: MERCHANT,
    //         amount: amount,
    //         expiration: expiration,
    //         nonce: nonce
    //     });

    //     bytes32 digest = merchantController.hash(op);
    //     bytes memory witnessSig = _sign(WITNESS_KEY, digest);

    //     vm.startPrank(MERCHANT);
    //     vm.expectRevert(MerchantController.AssetNotSupported.selector);
    //     merchantController.mint(address(asset), nonce, amount, expiration, witnessSig);
    //     vm.stopPrank();
    // }

    // /*
    // Minting with signature with an amount over the minter's mint limit
    // */
    // function test_mint_overLimit_minter() public {
    //     vm.startPrank(MULTISIG);
    //     merchantController.setMintLimit(MERCHANT, 30_000 ether); // Value of 30k USD
    //     merchantController.setMintLimit(WITNESS, 60_000 ether); // Value of 60k USD
    //     vm.stopPrank();

    //     uint256 amount = 250 ether;
    //     uint256 value = merchantController.amountToUsd(address(asset), amount); // 250 uSOL at 150$ = 37.5k USD
    //     uint256 nonce = 0;

    //     // Calculate leftover and ensure the amount surpasses mint limit
    //     uint256 leftover = merchantController.usdToAmount(address(asset), merchantController.mintLimit(MERCHANT));
    //     uint256 leftoverValue = merchantController.amountToUsd(address(asset), leftover);

    //     // Mint the amount
    //     uint256 timestamp = block.timestamp;
    //     uint256 expiration = block.timestamp + 1 days;

    //     MerchantController.Operation memory op = MerchantController.Operation({
    //         opType: MerchantController.OperationType.Mint,
    //         asset: address(asset),
    //         account: MERCHANT,
    //         amount: amount,
    //         expiration: expiration,
    //         nonce: nonce
    //     });

    //     bytes32 digest = merchantController.hash(op);
    //     bytes memory witnessSig = _sign(WITNESS_KEY, digest);

    //     vm.startPrank(MERCHANT);
    //     vm.expectRevert(MerchantController.MintLimitReached.selector);
    //     merchantController.mint(address(asset), nonce, amount, expiration, witnessSig);
    //     vm.stopPrank();
    // }

    // /*
    // Minting with signature with an amount over the minter's mint limit
    // */
    // function test_mint_overLimit_witness() public {
    //     vm.startPrank(MULTISIG);
    //     merchantController.setMintLimit(MERCHANT, 60_000 ether); // Value of 30k USD
    //     merchantController.setMintLimit(WITNESS, 30_000 ether); // Value of 60k USD
    //     vm.stopPrank();

    //     uint256 amount = 250 ether;
    //     uint256 value = merchantController.amountToUsd(address(asset), amount); // 250 uSOL at 150$ = 37.5k USD
    //     uint256 nonce = 0;

    //     // Calculate leftover and ensure the amount surpasses mint limit
    //     uint256 leftover = merchantController.usdToAmount(address(asset), merchantController.mintLimit(WITNESS));
    //     uint256 leftoverValue = merchantController.amountToUsd(address(asset), leftover);

    //     // Mint the amount
    //     uint256 timestamp = block.timestamp;
    //     uint256 expiration = block.timestamp + 1 days;

    //     MerchantController.Operation memory op = MerchantController.Operation({
    //         opType: MerchantController.OperationType.Mint,
    //         asset: address(asset),
    //         account: MERCHANT,
    //         amount: amount,
    //         expiration: expiration,
    //         nonce: nonce
    //     });

    //     bytes32 digest = merchantController.hash(op);
    //     bytes memory witnessSig = _sign(WITNESS_KEY, digest);

    //     vm.startPrank(MERCHANT);
    //     vm.expectRevert(MerchantController.MintLimitReached.selector);
    //     merchantController.mint(address(asset), nonce, amount, expiration, witnessSig);
    //     vm.stopPrank();
    // }

    // /*
    // Test that the minted amount resets after 8 hours
    // */
    // function test_mint_resetLimit_minter_underLimit() public {
    //     uint256 amount1 = 500 ether;
    //     uint256 amount2 = 600 ether;
    //     uint256 value2 = merchantController.amountToUsd(address(asset), amount2);
    //     uint256 nonce = 0;
    //     _mint(amount1, nonce);

    //     skip(merchantController.EPOCH_DURATION());

    //     uint256 timestamp = block.timestamp;
    //     _mint(amount2, ++nonce);

    //     assertEq(asset.balanceOf(MERCHANT), 1100 ether, "Balance mimsmatch");
    //     _assertLastEpoch(WITNESS, timestamp, value2);
    //     _assertLastEpoch(MERCHANT, timestamp, value2);
    // }

    // /*
    // Test that the epoch for both minter and witness can be reset by the executor
    // */
    // function test_mint_resetEpoch_minter() public {
    //     uint256 amount1 = 100 ether;
    //     uint256 value1 = merchantController.amountToUsd(address(asset), amount1);
    //     uint256 amount2 = 150 ether;
    //     uint256 value2 = merchantController.amountToUsd(address(asset), amount2);
    //     uint256 timestamp = block.timestamp;
    //     uint256 nonce = 0;
    //     _mint(amount1, nonce);

    //     vm.prank(EXECUTOR);
    //     merchantController.resetEpoch(MERCHANT);
    //     uint256 timestamp1 = block.timestamp;
    //     _assertLastEpoch(WITNESS, timestamp, value1);
    //     _assertLastEpoch(MERCHANT, timestamp, 0);

    //     vm.prank(EXECUTOR);
    //     merchantController.resetEpoch(WITNESS);
    //     uint256 timestamp2 = block.timestamp;
    //     _assertLastEpoch(WITNESS, timestamp, 0);

    //     _mint(amount2, ++nonce);

    //     assertEq(asset.balanceOf(MERCHANT), amount1 + amount2, "Balance mimsmatch");
    //     _assertLastEpoch(MERCHANT, timestamp1, value2);
    //     _assertLastEpoch(WITNESS, timestamp2, value2);
    // }

    // /*
    // Test that blacklisted users cannot transfer or receive tokens
    // */
    // function test_blacklisting() public {
    //     deal(address(asset), USER, 100 ether);
    //     deal(address(asset), BLACKLISTED_USER, 100 ether);

    //     // Blacklist a user
    //     vm.prank(MULTISIG);
    //     asset.setUserBlacklist(BLACKLISTED_USER, true);

    //     // Normal users can transfer tokens with both transfer and transferFrom
    //     vm.prank(USER);
    //     asset.transfer(USER2, 100 ether);
    //     assertEq(asset.balanceOf(USER), 0, "Wrong user balance");
    //     assertEq(asset.balanceOf(USER2), 100 ether, "Wrong user 2 balance");

    //     vm.prank(USER2);
    //     asset.approve(USER, 100 ether);
    //     vm.prank(USER);
    //     asset.transferFrom(USER2, USER, 100 ether);
    //     assertEq(asset.balanceOf(USER), 100 ether, "Wrong user balance");
    //     assertEq(asset.balanceOf(USER2), 0, "Wrong user 2 balance");

    //     // Blacklisted users cannot transfer tokens with neither transfer nor transferFrom
    //     vm.startPrank(USER);
    //     asset.approve(BLACKLISTED_USER, 100 ether);
    //     asset.approve(USER, 100 ether);
    //     vm.stopPrank();

    //     vm.startPrank(BLACKLISTED_USER);
    //     vm.expectRevert(WrappedAssetV2.BlacklistedAddress.selector);
    //     asset.transfer(USER, 100 ether);
    //     vm.expectRevert(WrappedAssetV2.BlacklistedAddress.selector);
    //     asset.transferFrom(USER, BLACKLISTED_USER, 100 ether);
    //     vm.expectRevert(WrappedAssetV2.BlacklistedAddress.selector);
    //     asset.transferFrom(USER, USER2, 100 ether);
    //     vm.stopPrank();

    //     // Whitelisted users cannot transfer tokens to or from a blacklisted address
    //     vm.prank(BLACKLISTED_USER);
    //     asset.approve(USER, 100 ether);

    //     vm.startPrank(USER);
    //     vm.expectRevert(WrappedAssetV2.BlacklistedAddress.selector);
    //     asset.transfer(BLACKLISTED_USER, 100 ether);
    //     vm.expectRevert(WrappedAssetV2.BlacklistedAddress.selector);
    //     asset.transferFrom(BLACKLISTED_USER, USER, 100 ether);
    //     vm.expectRevert(WrappedAssetV2.BlacklistedAddress.selector);
    //     asset.transferFrom(USER, BLACKLISTED_USER, 100 ether);
    //     vm.stopPrank();
    // }

    // /*
    // Test that a paused minter cannot mint by calling mint himself
    // */
    // function test_pauseMinter_mint_direct() public {
    //     vm.prank(RESPONDER);
    //     merchantController.pauseAccount(MERCHANT);

    //     uint256 amount = 100 ether;
    //     uint256 expiration = block.timestamp + 1 days;
    //     uint256 nonce = 0;

    //     MerchantController.Operation memory op = MerchantController.Operation({
    //         opType: MerchantController.OperationType.Mint,
    //         asset: address(asset),
    //         account: MERCHANT,
    //         amount: amount,
    //         expiration: expiration,
    //         nonce: nonce
    //     });

    //     bytes32 digest = merchantController.hash(op);
    //     bytes memory witnessSig = _sign(WITNESS_KEY, digest);

    //     vm.expectRevert(MerchantController.AccountPaused.selector);
    //     vm.prank(MERCHANT);
    //     merchantController.mint(address(asset), nonce, amount, expiration, witnessSig);
    // }

    // /*
    // Test that a minter cannot mint directly if the witness is paused
    // */
    // function test_pauseWitness_mint_direct() public {
    //     vm.prank(RESPONDER);
    //     merchantController.pauseAccount(WITNESS);

    //     uint256 amount = 100 ether;
    //     uint256 expiration = block.timestamp + 1 days;
    //     uint256 nonce = 0;

    //     MerchantController.Operation memory op = MerchantController.Operation({
    //         opType: MerchantController.OperationType.Mint,
    //         asset: address(asset),
    //         account: MERCHANT,
    //         amount: amount,
    //         expiration: expiration,
    //         nonce: nonce
    //     });

    //     bytes32 digest = merchantController.hash(op);
    //     bytes memory witnessSig = _sign(WITNESS_KEY, digest);

    //     vm.expectRevert(MerchantController.AccountPaused.selector);
    //     vm.prank(MERCHANT);
    //     merchantController.mint(address(asset), nonce, amount, expiration, witnessSig);
    // }

    // /*
    // Test that a paused burner cannot burn by calling burn himself
    // */
    // function test_pauseBurner_burn_direct() public {
    //     uint256 amount = 100 ether;
    //     deal(address(asset), MERCHANT, amount);

    //     vm.prank(RESPONDER);
    //     merchantController.pauseAccount(MERCHANT);

    //     vm.expectRevert(MerchantController.AccountPaused.selector);
    //     vm.prank(MERCHANT);
    //     merchantController.burn(address(asset), 100 ether);
    // }

    /*
        - HELPER FUNCTIONS -
    */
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
        _deployAll();

        skip(1 days);
    }
}
