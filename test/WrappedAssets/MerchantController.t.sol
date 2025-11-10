// // SPDX-License-Identifier: UNLICENSED
// pragma solidity ^0.8.20;

// import {UniversalTestsBase, console} from "test/UniversalTestsBase.sol";
// import {MerchantOracle} from "src/Oracle/MerchantOracle.sol";
// import {MerchantController} from "src/WrappedAssets/MerchantController.sol";
// import {WrapFactoryV2} from "src/WrappedAssets/WrapFactoryV2.sol";
// import {WrappedAssetV2} from "src/WrappedAssets/WrappedAssetV2.sol";
// import {UpgradeableBeacon} from "openzeppelin-contracts/proxy/beacon/UpgradeableBeacon.sol";
// import {NoncesUpgradeable} from "src/libs/NoncesUpgradeable.sol";

// contract MerchantControllerTests is UniversalTestsBase {
//     struct AccountState {
//         uint256 usdcBalance;
//         uint256 assetBalance;
//     }

//     struct TestParameters {
//         uint256 amountToMint;
//         uint256 amountToBurn;
//         uint256 nonce;
//         address account;
//         address asset;
//         uint256 expirationOffset;
//         bool expectRevert;
//         bytes4 revertSelector;
//     }

//     function setUp() public {
//         _deployAll();
//         skip(1 days);
//     }

//     // ======================= CORE OPERATIONS TESTS =======================

//     function testMint(uint256 amountToMint, uint256 nonce) public {
//         TestParameters memory params = _setupBaseTestParams();
//         params.amountToMint = bound(amountToMint, 1, STARTING_MINT_LIMIT);
//         params.nonce = nonce;

//         bool success = _mintTokens(params.account, params.asset, params.amountToMint, params.nonce);
//         assertTrue(success);
//         assertEq(assets[0].balanceOf(params.account), params.amountToMint);
//     }

//     function testBurn(uint256 amountToMint, uint256 amountToBurn, uint256 mintNonce) public {
//         TestParameters memory params = _setupBaseTestParams();
//         params.amountToMint = bound(amountToMint, 1, STARTING_MINT_LIMIT);
//         params.amountToBurn = bound(amountToBurn, 1, params.amountToMint);
//         params.nonce = bound(mintNonce, 1, type(uint256).max - 1);

//         _mintTokens(params.account, params.asset, params.amountToMint, params.nonce);
//         assertEq(assets[0].balanceOf(params.account), params.amountToMint);

//         _burnTokens(params.account, params.asset, params.amountToBurn, params.nonce + 1);
//         assertEq(assets[0].balanceOf(params.account), params.amountToMint - params.amountToBurn);
//     }

//     function testRequestWithTwoMints() public {
//         TestParameters memory params = _setupBaseTestParams();

//         MerchantController.Operation[] memory operations = _createOperations(
//             MerchantController.OperationType.Mint,
//             params.asset,
//             100,
//             MerchantController.OperationType.Mint,
//             params.asset,
//             200
//         );

//         MerchantController.Request memory request = _createRequest(operations, params.account, 1, 1);

//         _signAndExecuteRequest(request, params.account, false, bytes4(0));
//         assertEq(assets[0].balanceOf(params.account), 300);
//     }

//     function testRequestWithMintAndBurn() public {
//         TestParameters memory params = _setupBaseTestParams();

//         MerchantController.Operation[] memory operations = _createOperations(
//             MerchantController.OperationType.Mint,
//             params.asset,
//             100,
//             MerchantController.OperationType.Burn,
//             params.asset,
//             100
//         );

//         MerchantController.Request memory request = _createRequest(operations, params.account, 1, 1);

//         _signAndExecuteRequest(request, params.account, false, bytes4(0));
//         assertEq(assets[0].balanceOf(params.account), 0);
//     }

//     function testMintTooFarInFuture(uint256 amountToMint, uint256 extraTime, uint256 nonce) public {
//         TestParameters memory params = _setupBaseTestParams();
//         params.amountToMint = bound(amountToMint, 1, STARTING_MINT_LIMIT);
//         params.nonce = nonce;
//         params.expirationOffset = block.timestamp + 1 + bound(extraTime, 8 hours, 365 days);
//         params.expectRevert = true;
//         params.revertSelector = MerchantController.SignatureTooFarInFuture.selector;

//         _executeTestWithParams(params);
//     }

//     function testMintSignatureExpired(uint256 amountToMint, uint256 timePast, uint256 nonce) public {
//         TestParameters memory params = _setupBaseTestParams();
//         params.amountToMint = bound(amountToMint, 1, STARTING_MINT_LIMIT);
//         params.nonce = nonce;
//         uint256 timePastBounded = bound(timePast, 1, block.timestamp);

//         MerchantController.Operation[] memory operations =
//             _createOperation(MerchantController.OperationType.Mint, params.asset, params.amountToMint);

//         MerchantController.Request memory request = MerchantController.Request({
//             operations: operations,
//             account: params.account,
//             expiration: block.timestamp - timePastBounded,
//             nonce: params.nonce
//         });

//         _signAndExecuteRequest(request, params.account, true, MerchantController.SignatureExpired.selector);
//     }

//     function testMintNoOperations(uint256 nonce) public {
//         TestParameters memory params = _setupBaseTestParams();
//         params.nonce = bound(nonce, 1, STARTING_MINT_LIMIT);

//         MerchantController.Operation[] memory operations = new MerchantController.Operation[](0);

//         MerchantController.Request memory request = _createRequest(operations, params.account, 1, params.nonce);

//         _signAndExecuteRequest(request, params.account, true, MerchantController.NoOperations.selector);
//     }

//     // ======================= ADMIN OPERATIONS TESTS =======================

//     function testAdminMint() public {
//         TestParameters memory params = _setupBaseTestParams();
//         address recipient = address(0x7777);
//         uint256 mintAmount = 1000e18;

//         assertEq(assets[0].balanceOf(recipient), 0);

//         vm.prank(MULTISIG);
//         merchantController.adminMint(params.asset, recipient, mintAmount);

//         assertEq(assets[0].balanceOf(recipient), mintAmount);
//     }

//     function testAdminMintUnauthorized() public {
//         TestParameters memory params = _setupBaseTestParams();
//         address recipient = address(0x7777);
//         uint256 mintAmount = 1000e18;

//         vm.prank(MERCHANT1);
//         vm.expectRevert();
//         merchantController.adminMint(params.asset, recipient, mintAmount);

//         assertEq(assets[0].balanceOf(recipient), 0);
//     }

//     function testAdminBurn() public {
//         TestParameters memory params = _setupBaseTestParams();
//         address burner = address(0x8888);
//         uint256 mintAmount = 1000e18;

//         vm.prank(MULTISIG);
//         merchantController.adminMint(params.asset, burner, mintAmount);

//         assertEq(assets[0].balanceOf(burner), mintAmount);

//         vm.prank(MULTISIG);
//         merchantController.adminBurn(params.asset, burner, mintAmount / 2);

//         assertEq(assets[0].balanceOf(burner), mintAmount / 2);
//     }

//     function testAdminBurnUnauthorized() public {
//         TestParameters memory params = _setupBaseTestParams();
//         address burner = address(0x8888);
//         uint256 mintAmount = 1000e18;

//         vm.prank(MULTISIG);
//         merchantController.adminMint(params.asset, burner, mintAmount);

//         vm.prank(MERCHANT1);
//         vm.expectRevert();
//         merchantController.adminBurn(params.asset, burner, mintAmount);
//     }

//     function testAdminMintNonWhitelistedAsset() public {
//         address nonWhitelistedAsset = address(0x9999);
//         address recipient = address(0x7777);
//         uint256 mintAmount = 1000e18;

//         vm.mockCall(
//             nonWhitelistedAsset,
//             abi.encodeWithSelector(WrappedAssetV2.mint.selector, recipient, mintAmount),
//             abi.encode()
//         );

//         vm.prank(MULTISIG);
//         vm.expectRevert(MerchantController.AssetNotSupported.selector);
//         merchantController.adminMint(nonWhitelistedAsset, recipient, mintAmount);
//     }

//     function testAdminBurnExceedingBalance() public {
//         TestParameters memory params = _setupBaseTestParams();
//         address burner = address(0x8888);
//         uint256 mintAmount = 1000e18;

//         vm.prank(MULTISIG);
//         merchantController.adminMint(params.asset, burner, mintAmount);

//         vm.prank(MULTISIG);
//         vm.expectRevert();
//         merchantController.adminBurn(params.asset, burner, mintAmount * 2);

//         assertEq(assets[0].balanceOf(burner), mintAmount);
//     }
    
//     // ======================= HOOK OPERATIONS TESTS =======================

//     function testMintFromHook() public {
//         TestParameters memory params = _setupBaseTestParams();
//         address hookAddress = address(0xAAAA);
//         address recipient = address(0x7777);
//         uint256 mintAmount = 1000e18;

//         // Grant HOOK_ROLE to hook address
//         vm.startPrank(MULTISIG);
//         merchantController.grantRole(merchantController.HOOK_ROLE(), hookAddress);
//         vm.stopPrank();

//         assertEq(assets[0].balanceOf(recipient), 0);

//         vm.prank(hookAddress);
//         merchantController.mintFromHook(params.asset, recipient, mintAmount);

//         assertEq(assets[0].balanceOf(recipient), mintAmount);
//     }

//     function testMintFromHookUnauthorized() public {
//         TestParameters memory params = _setupBaseTestParams();
//         address unauthorizedAddress = address(0xBBBB);
//         address recipient = address(0x7777);
//         uint256 mintAmount = 1000e18;

//         assertEq(assets[0].balanceOf(recipient), 0);

//         vm.prank(unauthorizedAddress);
//         vm.expectRevert();
//         merchantController.mintFromHook(params.asset, recipient, mintAmount);

//         assertEq(assets[0].balanceOf(recipient), 0);
//     }

//     function testMintFromHookNonWhitelistedAsset() public {
//         address hookAddress = address(0xAAAA);
//         address nonWhitelistedAsset = address(0x9999);
//         address recipient = address(0x7777);
//         uint256 mintAmount = 1000e18;

//         // Grant HOOK_ROLE to hook address
//         vm.startPrank(MULTISIG);
//         merchantController.grantRole(merchantController.HOOK_ROLE(), hookAddress);
//         vm.stopPrank();

//         vm.mockCall(
//             nonWhitelistedAsset,
//             abi.encodeWithSelector(WrappedAssetV2.mint.selector, recipient, mintAmount),
//             abi.encode()
//         );

//         vm.prank(hookAddress);
//         vm.expectRevert(MerchantController.AssetNotSupported.selector);
//         merchantController.mintFromHook(nonWhitelistedAsset, recipient, mintAmount);
//     }

//     function testBurnFromHook() public {
//         TestParameters memory params = _setupBaseTestParams();
//         address hookAddress = address(0xAAAA);
//         address burner = address(0x8888);
//         uint256 mintAmount = 1000e18;
//         uint256 burnAmount = 500e18;

//         // Grant HOOK_ROLE to hook address
//         vm.startPrank(MULTISIG);
//         merchantController.grantRole(merchantController.HOOK_ROLE(), hookAddress);
//         merchantController.adminMint(params.asset, burner, mintAmount);
//         vm.stopPrank();

//         assertEq(assets[0].balanceOf(burner), mintAmount);

//         // Now burn from hook
//         vm.prank(hookAddress);
//         merchantController.burnFromHook(params.asset, burner, burnAmount);

//         assertEq(assets[0].balanceOf(burner), mintAmount - burnAmount);
//     }

//     function testBurnFromHookUnauthorized() public {
//         TestParameters memory params = _setupBaseTestParams();
//         address unauthorizedAddress = address(0xBBBB);
//         address burner = address(0x8888);
//         uint256 mintAmount = 1000e18;

//         // First mint some tokens using adminMint
//         vm.prank(MULTISIG);
//         merchantController.adminMint(params.asset, burner, mintAmount);

//         vm.prank(unauthorizedAddress);
//         vm.expectRevert();
//         merchantController.burnFromHook(params.asset, burner, mintAmount);

//         assertEq(assets[0].balanceOf(burner), mintAmount);
//     }

//     function testBurnFromHookNonWhitelistedAsset() public {
//         address hookAddress = address(0xAAAA);
//         address nonWhitelistedAsset = address(0x9999);
//         address burner = address(0x8888);
//         uint256 burnAmount = 500e18;

//         // Grant HOOK_ROLE to hook address
//         vm.startPrank(MULTISIG);
//         merchantController.grantRole(merchantController.HOOK_ROLE(), hookAddress);
//         vm.stopPrank();

//         vm.mockCall(
//             nonWhitelistedAsset,
//             abi.encodeWithSelector(WrappedAssetV2.burn.selector, burner, burnAmount),
//             abi.encode()
//         );

//         vm.prank(hookAddress);
//         vm.expectRevert(MerchantController.AssetNotSupported.selector);
//         merchantController.burnFromHook(nonWhitelistedAsset, burner, burnAmount);
//     }

//     function testBurnFromHookInsufficientBalance() public {
//         TestParameters memory params = _setupBaseTestParams();
//         address hookAddress = address(0xAAAA);
//         address burner = address(0x8888);
//         uint256 mintAmount = 1000e18;
//         uint256 burnAmount = mintAmount * 2;

//         // Grant HOOK_ROLE to hook address
//         vm.startPrank(MULTISIG);
//         merchantController.grantRole(merchantController.HOOK_ROLE(), hookAddress);
//         merchantController.adminMint(params.asset, burner, mintAmount);
//         vm.stopPrank();

//         assertEq(assets[0].balanceOf(burner), mintAmount);

//         // Try to burn more than balance
//         vm.prank(hookAddress);
//         vm.expectRevert();
//         merchantController.burnFromHook(params.asset, burner, burnAmount);

//         assertEq(assets[0].balanceOf(burner), mintAmount);
//     }

//     // ======================= MERCHANT ACCOUNT MANAGEMENT TESTS =======================

//     function testResetEpoch() public {
//         TestParameters memory params = _setupBaseTestParams();

//         bool success = _mintTokens(params.account, params.asset, 500, 1);
//         assertTrue(success);

//         uint256 mintedBeforeReset = merchantController.getMintedAmountLastEpoch(params.account);
//         assertTrue(mintedBeforeReset > 0);

//         vm.prank(EXECUTOR);
//         merchantController.resetEpoch(params.account);

//         uint256 mintedAfterReset = merchantController.getMintedAmountLastEpoch(params.account);
//         assertEq(mintedAfterReset, 0);
//     }

//     function testResetEpochInvalidAccount() public {
//         address invalidAccount = address(0x9999);

//         vm.prank(EXECUTOR);
//         vm.expectRevert(MerchantController.InvalidRole.selector);
//         merchantController.resetEpoch(invalidAccount);
//     }

//     function testGetMintedAmountLastEpoch(uint256 amountToMint) public {
//         TestParameters memory params = _setupBaseTestParams();
//         params.amountToMint = bound(amountToMint, 1, STARTING_MINT_LIMIT);

//         uint256 initialMinted = merchantController.getMintedAmountLastEpoch(params.account);
//         assertEq(initialMinted, 0);

//         bool success = _mintTokens(params.account, params.asset, params.amountToMint, 1);
//         assertTrue(success);

//         uint256 actualMintedAmount = merchantController.getMintedAmountLastEpoch(params.account);

//         uint256 expectedMintedUsdValue = merchantController.amountToUsd(params.asset, params.amountToMint);
//         assertEq(actualMintedAmount, expectedMintedUsdValue);
//     }

//     function testGetMintedAmountAfterEpochChange() public {
//         TestParameters memory params = _setupBaseTestParams();

//         bool success = _mintTokens(params.account, params.asset, 500, 1);
//         assertTrue(success);

//         uint256 mintedBefore = merchantController.getMintedAmountLastEpoch(params.account);
//         assertTrue(mintedBefore > 0);

//         skip(8 hours + 1);

//         uint256 mintedAfter = merchantController.getMintedAmountLastEpoch(params.account);
//         assertEq(mintedAfter, 0);
//     }

//     function testGetRemainingMintLimit(uint256 amountToMint) public {
//         TestParameters memory params = _setupBaseTestParams();
//         params.amountToMint = bound(amountToMint, 1, STARTING_MINT_LIMIT / 2);

//         uint256 initialLimit = merchantController.getRemainingMintLimit(params.account);
//         assertEq(initialLimit, STARTING_MINT_LIMIT);

//         bool success = _mintTokens(params.account, params.asset, params.amountToMint, 1);
//         assertTrue(success);

//         uint256 remainingLimit = merchantController.getRemainingMintLimit(params.account);

//         uint256 mintedUsdValue = merchantController.amountToUsd(params.asset, params.amountToMint);
//         uint256 expectedRemainingLimit = initialLimit - mintedUsdValue;
//         assertEq(remainingLimit, expectedRemainingLimit);
//     }

//     function testGetRemainingMintLimitAfterEpochReset() public {
//         TestParameters memory params = _setupBaseTestParams();

//         bool success = _mintTokens(params.account, params.asset, 500, 1);
//         assertTrue(success);

//         uint256 remainingBefore = merchantController.getRemainingMintLimit(params.account);
//         assertTrue(remainingBefore < STARTING_MINT_LIMIT);

//         vm.prank(EXECUTOR);
//         merchantController.resetEpoch(params.account);

//         uint256 remainingAfter = merchantController.getRemainingMintLimit(params.account);
//         assertEq(remainingAfter, STARTING_MINT_LIMIT);
//     }

//     function testPausedMerchant(uint256 amountToMint, uint256 nonce) public {
//         TestParameters memory params = _setupBaseTestParams();
//         params.amountToMint = bound(amountToMint, 1, STARTING_MINT_LIMIT);
//         params.nonce = bound(nonce, 1, STARTING_MINT_LIMIT);

//         vm.prank(RESPONDER);
//         merchantController.pauseAccount(params.account);

//         MerchantController.Operation[] memory operations =
//             _createOperations(MerchantController.OperationType.Mint, params.asset, 100);

//         MerchantController.Request memory request = _createRequest(operations, params.account, 1, 1);

//         _signAndExecuteRequest(request, params.account, true, MerchantController.AccountPaused.selector);

//         vm.prank(RESPONDER);
//         merchantController.unpauseAccount(params.account);

//         bool success = _mintTokens(params.account, params.asset, params.amountToMint, params.nonce);
//         assertTrue(success);
//     }

//     // ======================= AUTHENTICATION TESTS =======================

//     function testMintDuplicateWitnesses(uint256 amountToMint, uint256 nonce) public {
//         TestParameters memory params = _setupBaseTestParams();
//         params.amountToMint = bound(amountToMint, 1, STARTING_MINT_LIMIT);
//         params.nonce = bound(nonce, 1, STARTING_MINT_LIMIT);

//         vm.prank(MULTISIG);
//         merchantController.setWitnessThreshold(2);

//         MerchantController.Operation[] memory operations =
//             _createOperation(MerchantController.OperationType.Mint, params.asset, params.amountToMint);

//         MerchantController.Request memory request = _createRequest(operations, params.account, 1, params.nonce);

//         bytes32 digest = merchantController.hashRequest(request);
//         bytes[] memory sigs = new bytes[](2);
//         bytes memory witnessSig = _sign(WITNESS_KEY, digest);
//         sigs[0] = witnessSig;
//         bytes memory witnessSig2 = _sign(WITNESS_KEY, digest);
//         sigs[1] = witnessSig2;

//         vm.startPrank(params.account);
//         vm.expectRevert(NoncesUpgradeable.NonceUsed.selector);
//         merchantController.request(request, sigs);
//         vm.stopPrank();
//     }

//     function testMintInvalidWitnessCount() public {
//         TestParameters memory params = _setupBaseTestParams();

//         vm.prank(MULTISIG);
//         merchantController.setWitnessThreshold(2);

//         MerchantController.Operation[] memory operations =
//             _createOperations(MerchantController.OperationType.Mint, params.asset, 100);

//         MerchantController.Request memory request = _createRequest(operations, params.account, 1, 1);

//         _signAndExecuteRequest(request, params.account, true, MerchantController.InvalidWitnessCount.selector);
//     }

//     // ======================= CONFIGURATION TESTS =======================

//     function testSetOracle() public {
//         address newOracle = address(0x1234);

//         vm.prank(MULTISIG);
//         merchantController.setOracle(newOracle);

//         assertEq(address(merchantController.oracle()), newOracle);
//     }

//     function testSetOracleZeroAddress() public {
//         vm.prank(MULTISIG);
//         vm.expectRevert(MerchantController.ZeroAddress.selector);
//         merchantController.setOracle(address(0));
//     }

//     function testSetAssetWhitelist() public {
//         TestParameters memory params = _setupBaseTestParams();
//         address newAsset = address(0x5678);

//         assertFalse(merchantController.assetsWhitelist(newAsset));

//         vm.prank(MULTISIG);
//         merchantController.setAssetWhitelist(newAsset, true);

//         assertTrue(merchantController.assetsWhitelist(newAsset));

//         vm.prank(MULTISIG);
//         merchantController.setAssetWhitelist(newAsset, false);

//         assertFalse(merchantController.assetsWhitelist(newAsset));
//     }

//     function testSetAssetsWhitelist() public {
//         address[] memory newAssets = new address[](3);
//         newAssets[0] = address(0x1111);
//         newAssets[1] = address(0x2222);
//         newAssets[2] = address(0x3333);

//         for (uint256 i = 0; i < newAssets.length; i++) {
//             assertFalse(merchantController.assetsWhitelist(newAssets[i]));
//         }

//         vm.prank(MULTISIG);
//         merchantController.setAssetsWhitelist(newAssets, true);

//         for (uint256 i = 0; i < newAssets.length; i++) {
//             assertTrue(merchantController.assetsWhitelist(newAssets[i]));
//         }

//         vm.prank(MULTISIG);
//         merchantController.setAssetsWhitelist(newAssets, false);

//         for (uint256 i = 0; i < newAssets.length; i++) {
//             assertFalse(merchantController.assetsWhitelist(newAssets[i]));
//         }
//     }

//     // ======================= CONVERSION FUNCTION TESTS =======================

//     function testAmountToUsd() public {
//         TestParameters memory params = _setupBaseTestParams();
//         uint256 tokenAmount = 1e18;

//         uint256 usdValue = merchantController.amountToUsd(params.asset, tokenAmount);

//         uint256 price = oracle.getLatestPrice(params.asset);
//         uint256 oracleDecimals = 1e18;
//         uint256 expectedUsdValue = (price * tokenAmount) / oracleDecimals;

//         assertEq(usdValue, expectedUsdValue);
//     }

//     function testUsdToAmount() public {
//         TestParameters memory params = _setupBaseTestParams();
//         uint256 usdValue = 1000e18;

//         uint256 tokenAmount = merchantController.usdToAmount(params.asset, usdValue);

//         uint256 price = oracle.getLatestPrice(params.asset);
//         uint256 oracleDecimals = 1e18;
//         uint256 expectedTokenAmount = (usdValue * oracleDecimals) / price;

//         assertEq(tokenAmount, expectedTokenAmount);
//     }

//     function testConversionRoundtrip(uint256 startAmount) public {
//         TestParameters memory params = _setupBaseTestParams();
//         startAmount = bound(startAmount, 1e10, 1000e18);

//         uint256 usdValue = merchantController.amountToUsd(params.asset, startAmount);

//         uint256 tokenAmount = merchantController.usdToAmount(params.asset, usdValue);

//         uint256 tolerance = startAmount / 1e10;
//         assertApproxEqAbs(tokenAmount, startAmount, tolerance);
//     }

//     // ======================= HELPER FUNCTIONS =======================

//     function _setupBaseTestParams() internal view returns (TestParameters memory) {
//         return TestParameters({
//             amountToMint: 0,
//             amountToBurn: 0,
//             nonce: 0,
//             account: MERCHANT1,
//             asset: address(assets[0]),
//             expirationOffset: 1 hours,
//             expectRevert: false,
//             revertSelector: bytes4(0)
//         });
//     }

//     function _executeTestWithParams(TestParameters memory params) internal {
//         MerchantController.Operation[] memory operations =
//             _createOperation(MerchantController.OperationType.Mint, params.asset, params.amountToMint);

//         MerchantController.Request memory request =
//             _createRequest(operations, params.account, params.expirationOffset, params.nonce);

//         _signAndExecuteRequest(request, params.account, params.expectRevert, params.revertSelector);
//     }

//     function _createOperation(MerchantController.OperationType opType, address asset, uint256 amount)
//         internal
//         pure
//         returns (MerchantController.Operation[] memory)
//     {
//         return _createOperations(opType, asset, amount);
//     }

//     function _createOperations(MerchantController.OperationType opType1, address asset1, uint256 amount1)
//         internal
//         pure
//         returns (MerchantController.Operation[] memory)
//     {
//         MerchantController.Operation[] memory operations = new MerchantController.Operation[](1);
//         operations[0] = MerchantController.Operation({opType: opType1, asset: asset1, amount: amount1});
//         return operations;
//     }

//     function _createOperations(
//         MerchantController.OperationType opType1,
//         address asset1,
//         uint256 amount1,
//         MerchantController.OperationType opType2,
//         address asset2,
//         uint256 amount2
//     ) internal pure returns (MerchantController.Operation[] memory) {
//         MerchantController.Operation[] memory operations = new MerchantController.Operation[](2);
//         operations[0] = MerchantController.Operation({opType: opType1, asset: asset1, amount: amount1});
//         operations[1] = MerchantController.Operation({opType: opType2, asset: asset2, amount: amount2});
//         return operations;
//     }

//     function _createRequest(
//         MerchantController.Operation[] memory operations,
//         address account,
//         uint256 expirationOffset,
//         uint256 nonce
//     ) internal view returns (MerchantController.Request memory) {
//         uint256 expiration = expirationOffset > block.timestamp ? expirationOffset : block.timestamp + expirationOffset;

//         return
//             MerchantController.Request({operations: operations, account: account, expiration: expiration, nonce: nonce});
//     }

//     function _signAndExecuteRequest(
//         MerchantController.Request memory request,
//         address caller,
//         bool expectRevert,
//         bytes4 revertSelector
//     ) internal returns (bytes memory) {
//         bytes32 digest = merchantController.hashRequest(request);
//         bytes[] memory sigs = new bytes[](1);
//         bytes memory witnessSig = _sign(WITNESS_KEY, digest);
//         sigs[0] = witnessSig;

//         vm.startPrank(caller);
//         if (expectRevert) {
//             vm.expectRevert(revertSelector);
//             merchantController.request(request, sigs);
//         } else {
//             merchantController.request(request, sigs);
//         }
//         vm.stopPrank();

//         return witnessSig;
//     }

//     function _mintTokens(address account, address asset, uint256 amount, uint256 nonce) internal returns (bool) {
//         MerchantController.Operation[] memory operations =
//             _createOperation(MerchantController.OperationType.Mint, asset, amount);

//         MerchantController.Request memory request = _createRequest(operations, account, 1 hours, nonce);

//         _signAndExecuteRequest(request, account, false, bytes4(0));

//         return true;
//     }

//     function _burnTokens(address account, address asset, uint256 amount, uint256 nonce) internal returns (bool) {
//         MerchantController.Operation[] memory operations =
//             _createOperation(MerchantController.OperationType.Burn, asset, amount);

//         MerchantController.Request memory request = _createRequest(operations, account, 1 hours, nonce);

//         _signAndExecuteRequest(request, account, false, bytes4(0));

//         return true;
//     }
// }
