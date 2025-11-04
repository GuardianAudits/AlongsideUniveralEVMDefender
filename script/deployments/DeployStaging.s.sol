// SPDX-License-Identifier: UNLICENSED
pragma solidity >=0.8.0;

import {Script, console} from "forge-std/Script.sol";

import {ERC20Mock} from "test/Mocks/ERC20Mock.sol";
import {UniversalOracle} from "src/Oracle/UniversalOracle.sol";
import {WrapFactoryV2} from "src/WrappedAssets/WrapFactoryV2.sol";
import {WrappedAssetV2} from "src/WrappedAssets/WrappedAssetV2.sol";
import {MerchantController} from "src/WrappedAssets/MerchantController.sol";

import {UpgradeableBeacon} from "openzeppelin-contracts/proxy/beacon/UpgradeableBeacon.sol";

contract DeployStaging is Script {

    struct Asset {
        string name;
        string symbol;
        address assetAddr;
    }

    // Staging
    address constant OWNER = 0xdBedCD2Bc13B9a95774D3efA2305E81f2CfbAFF0;
    address constant WITNESS = 0x4870D83Ef114d02BefF13022335d3e0eBF69Edee;
    address constant MERCHANT = 0xdfB5223e3DD45EaE76d95241983632C36c0b1C83;
    address constant MERCHANT_SAFE = 0xd057528370dC4c81A54cf9894379B7FF5FeA9E87;

    bytes32 public constant MERCHANT_ROLE = keccak256("MERCHANT_ROLE");
    bytes32 public constant WITNESS_ROLE = keccak256("WITNESS_ROLE");

    function run() public {
        vm.createSelectFork(vm.rpcUrl("sepolia_base"));

        Asset[] memory assets = new Asset[](5);
        assets[0] = Asset("Bitcoin (Universal)", "uBTC", address(0));
        assets[1] = Asset("Solana (Universal)", "uSOL", address(0));
        assets[2] = Asset("Ripple (Universal)", "uXRP", address(0));
        assets[3] = Asset("Sui (Universal)", "uSUI", address(0));
        assets[4] = Asset("Dogecoin (Universal)", "uDOGE", address(0));

        vm.startBroadcast();
        {
            // 1. Deploy USDC Mock
            ERC20Mock usdcMock = new ERC20Mock("USD Coin", "USDC", 6);
            console.log("USDC Mock Address: %s", address(usdcMock));

            // 2. Deploy Oracle
            UniversalOracle oracle = new UniversalOracle(OWNER);
            console.log("Oracle Address: %s", address(oracle));
            
            // 3. Deploy Merchant Controller
            MerchantController merchantController = new MerchantController(OWNER);
            console.log("Merchant Controller Address: %s", address(merchantController));

            // 4. Deploy implementation and beacon
            WrappedAssetV2 implementation = new WrappedAssetV2(address(merchantController));
            UpgradeableBeacon beacon = new UpgradeableBeacon(address(implementation), OWNER);
            console.log("Implementation Address: %s", address(implementation));
            console.log("Beacon Address: %s", address(beacon));

            // 5. Deploy Wrap Factory
            WrapFactoryV2 factory = new WrapFactoryV2(beacon, OWNER);
            console.log("Wrap Factory Address: %s", address(factory));

            // 6. Deploy Assets
            for (uint256 i; i < assets.length; ++i) {
                assets[i].assetAddr = WrapFactoryV2(factory).deployBeaconProxy(assets[i].name, assets[i].symbol, OWNER);
                console.log("Asset %s Address: %s", assets[i].name, assets[i].assetAddr);
            }

            // 7. Initialize Merchant Controller and whitelist assets + operators
            address[] memory deployedAssets = new address[](assets.length);
            for (uint256 i; i < assets.length; ++i) {
                deployedAssets[i] = assets[i].assetAddr;
            }

            MerchantController.Operator[] memory operators = new MerchantController.Operator[](2);
            operators[0] = MerchantController.Operator(WITNESS_ROLE, WITNESS, type(uint256).max);
            operators[1] = MerchantController.Operator(MERCHANT_ROLE, MERCHANT, type(uint256).max);
            
            merchantController.initialize(address(oracle), operators, deployedAssets, 1);
            console.log("Merchant Controller Address: %s", address(merchantController));

            // 8. Initialize Oracle with fixed prices
            UniversalOracle.Feed[] memory feeds = new UniversalOracle.Feed[](assets.length);
            feeds[0] = UniversalOracle.Feed(UniversalOracle.FeedType.Manual, bytes31(uint248(112975 ether)));
            feeds[1] = UniversalOracle.Feed(UniversalOracle.FeedType.Manual, bytes31(uint248(219 ether)));
            feeds[2] = UniversalOracle.Feed(UniversalOracle.FeedType.Manual, bytes31(uint248(2.8 ether)));
            feeds[3] = UniversalOracle.Feed(UniversalOracle.FeedType.Manual, bytes31(uint248(3.3 ether)));
            feeds[4] = UniversalOracle.Feed(UniversalOracle.FeedType.Manual, bytes31(uint248(0.2 ether)));

            oracle.initialize(address(1), deployedAssets, feeds);
        }
        vm.stopBroadcast();
    }

}
