// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import "forge-std/Script.sol";
import {WrapFactoryV2} from "src/assets/WrapFactoryV2.sol";
import {MerchantController} from "src/assets/MerchantController.sol";

/// @notice Deploys an additional WrappedAssetV2 via an existing WrapFactoryV2 and sets its mint limit price.
/// @dev Env vars:
/// FACTORY, MERCHANT_CONTROLLER, MULTISIG,
/// ASSET_NAME, ASSET_SYMBOL, ASSET_PRICE.
contract DeployWrappedAsset is Script {

    string internal constant ASSET_NAME = "uAsset Mock 2";
    string internal constant ASSET_SYMBOL = "uAM2";
    uint256 internal constant ASSET_PRICE = 0.005 ether;

    function run() external {
        address factoryAddr = vm.envAddress("FACTORY");
        address controllerAddr = vm.envAddress("MERCHANT_CONTROLLER");
        address multisig = vm.envAddress("MULTISIG");

        vm.startBroadcast();

        WrapFactoryV2 factory = WrapFactoryV2(factoryAddr);
        address asset = factory.deployBeaconProxy(ASSET_NAME, ASSET_SYMBOL, multisig);
        console2.log("Deployed uAsset:", asset);

        MerchantController controller = MerchantController(controllerAddr);
        // requires MINT_LIMIT_ORACLE_UPDATER_ROLE on controller
        controller.setMintLimitPrice(asset, ASSET_PRICE);
        console2.log("Set mint limit price:", ASSET_PRICE);

        vm.stopBroadcast();
    }
}
