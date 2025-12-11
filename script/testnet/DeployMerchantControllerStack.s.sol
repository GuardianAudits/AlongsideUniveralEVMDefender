// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import "forge-std/Script.sol";
import {UpgradeableBeacon} from "openzeppelin-contracts/proxy/beacon/UpgradeableBeacon.sol";
import {MerchantController} from "src/assets/MerchantController.sol";
import {WrappedAssetV2} from "src/assets/WrappedAssetV2.sol";
import {WrapFactoryV2} from "src/assets/WrapFactoryV2.sol";

/// @notice Deploys MerchantController, WrappedAssetV2 impl + beacon, WrapFactoryV2 and optionally a first uAsset.
/// @dev Env vars required unless defaults provided:
/// MULTISIG, MERCHANT, WITNESS, HOOK,
/// MERCHANT_LIMIT, WITNESS_LIMIT, WITNESS_THRESHOLD,
/// DEPLOY_ASSET(bool), ASSET_NAME, ASSET_SYMBOL, ASSET_PRICE (1e18), CONFIGURE_PRICE(bool),
contract DeployMerchantControllerStack is Script {
    struct Config {
        address multisig;
        address merchant;
        address witness;
        address hook;
        uint256 merchantLimit;
        uint256 witnessLimit;
        uint256 witnessThreshold;
        bool deployAsset;
        bool configurePrice;
        string assetName;
        string assetSymbol;
        uint256 assetPrice;
    }

    bytes32 internal constant MERCHANT_ROLE = keccak256("MERCHANT_ROLE");
    bytes32 internal constant WITNESS_ROLE = keccak256("WITNESS_ROLE");

    function run() external {
        Config memory cfg = _readConfig();

        vm.startBroadcast();

        MerchantController controller = _deployController(cfg);
        console2.log("MerchantController:", address(controller));

        WrappedAssetV2 impl = new WrappedAssetV2(address(controller));
        console2.log("WrappedAssetV2 impl:", address(impl));

        UpgradeableBeacon beacon = new UpgradeableBeacon(address(impl), cfg.multisig);
        console2.log("Beacon:", address(beacon));

        WrapFactoryV2 factory = new WrapFactoryV2(beacon, cfg.multisig);
        console2.log("WrapFactoryV2:", address(factory));

        if (cfg.deployAsset) {
            address asset = factory.deployBeaconProxy(cfg.assetName, cfg.assetSymbol, cfg.multisig);
            console2.log("Deployed uAsset:", asset);

            if (cfg.configurePrice) {
                controller.setMintLimitPrice(asset, cfg.assetPrice);
                console2.log("Set price for asset:", cfg.assetPrice);
            }
        }

        vm.stopBroadcast();
    }

    function _deployController(Config memory cfg) internal returns (MerchantController controller) {
        MerchantController.Operator[] memory ops = new MerchantController.Operator[](2);
        ops[0] = MerchantController.Operator({
            role: MERCHANT_ROLE,
            operator: cfg.merchant,
            mintLimit: int104(int256(cfg.merchantLimit))
        });
        ops[1] = MerchantController.Operator({
            role: WITNESS_ROLE,
            operator: cfg.witness,
            mintLimit: int104(int256(cfg.witnessLimit))
        });

        address[] memory assets = new address[](0);
        uint256[] memory prices = new uint256[](0);

        controller = new MerchantController(
            cfg.multisig,
            ops,
            assets,
            prices,
            cfg.witnessThreshold,
            cfg.hook
        );
        controller.grantRole(controller.MINT_LIMIT_ORACLE_UPDATER_ROLE(), cfg.multisig);
    }

    function _readConfig() internal view returns (Config memory cfg) {
        cfg.multisig = vm.envAddress("MULTISIG");
        cfg.merchant = vm.envAddress("MERCHANT");
        cfg.witness = vm.envAddress("WITNESS");
        cfg.hook = vm.envAddress("HOOK");
        cfg.merchantLimit = vm.envUint("MERCHANT_LIMIT");
        cfg.witnessLimit = vm.envUint("WITNESS_LIMIT");
        cfg.witnessThreshold = vm.envUint("WITNESS_THRESHOLD");
        cfg.deployAsset = vm.envOr("DEPLOY_ASSET", false);
        cfg.configurePrice = vm.envOr("CONFIGURE_PRICE", false);
        cfg.assetName = vm.envOr("ASSET_NAME", string("Wrapped Asset"));
        cfg.assetSymbol = vm.envOr("ASSET_SYMBOL", string("uASSET"));
        cfg.assetPrice = vm.envOr("ASSET_PRICE", uint256(1 ether));
    }
}
