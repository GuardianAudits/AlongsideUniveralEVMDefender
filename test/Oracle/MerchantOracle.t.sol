// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.20;

import {Test} from "forge-std/Test.sol";

import {MerchantController} from "src/assets/MerchantController.sol";
import {MintLimiter} from "src/assets/MintLimiter.sol";

contract MerchantControllerPriceFeedTests is Test {
    MerchantController internal controller;
    address internal multisig;
    address internal uSol;

    function setUp() public {
        multisig = makeAddr("MULTISIG");
        uSol = makeAddr("uSol");

        MerchantController.Operator[] memory operators = new MerchantController.Operator[](0);

        address[] memory assets = new address[](1);
        assets[0] = uSol;

        uint256[] memory prices = new uint256[](1);
        prices[0] = 150 ether;

        controller = new MerchantController(multisig, operators, assets, prices, 1, address(0));

        vm.startPrank(multisig);
        controller.grantRole(controller.MINT_LIMIT_ORACLE_UPDATER_ROLE(), multisig);
        vm.stopPrank();
    }

    function testInitialPriceUsedForMintValue() public {
        uint256 usdValue = controller.calculateMintValue(uSol, 2 ether);
        assertEq(usdValue, 300 ether);
    }

    function testUpdatingPriceChangesMintValue() public {
        vm.prank(multisig);
        controller.setMintLimitPrice(uSol, 200 ether);

        uint256 usdValue = controller.calculateMintValue(uSol, 1 ether);
        assertEq(usdValue, 200 ether);
    }

    function testCalculateMintValueRevertsWhenPriceMissing() public {
        address unknownAsset = makeAddr("unknown");

        vm.expectRevert(MintLimiter.AssetNotWhitelisted.selector);
        controller.calculateMintValue(unknownAsset, 1 ether);
    }
}
