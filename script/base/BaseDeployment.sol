//SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Script, console} from "forge-std/Script.sol";
import "./Types.sol";

import {IPermit2} from "permit2/src/interfaces/IPermit2.sol";
import {ExclusiveDutchOrderReactor} from "UniswapX/src/reactors/ExclusiveDutchOrderReactor.sol";
import {OrderQuoter} from "UniswapX/src/lens/OrderQuoter.sol";

import {UniversalOracle} from "src/oracle/UniversalOracle.sol";
import {MockImplementation} from "script/Mock/MockImplementation.sol";
import {MerchantController} from "src/WrappedAssets/MerchantController.sol";
import {WrapFactoryV2} from "src/WrappedAssets/WrapFactoryV2.sol";
import {WrappedAssetV2} from "src/WrappedAssets/WrappedAssetV2.sol";
import {ERC1967Proxy} from "openzeppelin-contracts/proxy/ERC1967/ERC1967Proxy.sol";
import {UUPSUpgradeable} from "openzeppelin-contracts/proxy/utils/UUPSUpgradeable.sol";
import {UpgradeableBeacon} from "openzeppelin-contracts/proxy/beacon/UpgradeableBeacon.sol";

contract BaseDeployment is Script {
    address constant PERMIT2 = 0x000000000022D473030F116dDEE9F6B43aC78BA3;
    bytes32 internal immutable DEPLOY_SALT;

    constructor() {
        DEPLOY_SALT = keccak256(abi.encode(vm.envString("DEPLOY_SALT")));
    }

    function _deployAggregator(address multisig) internal returns (address reactorAddr, address quoterAddr) {
        vm.startBroadcast();

        reactorAddr = address(new ExclusiveDutchOrderReactor{salt: DEPLOY_SALT}(IPermit2(PERMIT2), multisig));
        quoterAddr = address(new OrderQuoter{salt: DEPLOY_SALT}());

        vm.stopBroadcast();
    }

    function _deployOracle(Asset[] memory _assets, ExternalContracts memory externalContracts, address multisig)
        internal
        returns (UniversalOracle oracle)
    {
        uint256 length = _assets.length;
        address[] memory assetsAddresses = new address[](length);
        UniversalOracle.Feed[] memory feeds = new UniversalOracle.Feed[](length);

        for (uint256 i; i < length; ++i) {
            assetsAddresses[i] = _assets[i].assetAddr;
            feeds[i] = UniversalOracle.Feed({
                feedType: _assets[i].feedType == FeedType.Chainlink
                    ? UniversalOracle.FeedType.Chainlink
                    : UniversalOracle.FeedType.Manual,
                oracleData: _assets[i].feed
            });
        }

        vm.startBroadcast();
        oracle = new UniversalOracle{salt: DEPLOY_SALT}(multisig);
        oracle.initialize(externalContracts.sequencerUpTimeFeed, assetsAddresses, feeds);
        vm.stopBroadcast();
    }

    function _deployMockImplementation() internal returns (MockImplementation) {
        vm.startBroadcast();
        MockImplementation mockImplementation = new MockImplementation{salt: DEPLOY_SALT}();
        vm.stopBroadcast();

        return mockImplementation;
    }

    function _deployMerchantController(
        Asset[] memory assets,
        Actor[] memory operators,
        address oracle,
        address usdc,
        address multisig
    ) internal returns (MerchantController) {
        address[] memory deployedAssets = new address[](assets.length);
        for (uint256 i; i < assets.length; ++i) {
            deployedAssets[i] = assets[i].assetAddr;
        }

        uint256 length;
        for (uint256 i; i < operators.length; ++i) {
            for (uint256 j; j < operators[i].roles.length; ++j) {
                length++;
            }
        }

        MerchantController.Operator[] memory operatorsArray = new MerchantController.Operator[](length);
        uint256 index;
        for (uint256 i; i < operators.length; ++i) {
            for (uint256 j; j < operators[i].roles.length; ++j) {
                operatorsArray[index] = MerchantController.Operator({
                    role: operators[i].roles[j],
                    operator: operators[i].account,
                    limit: operators[i].limit
                });
                index++;
            }
        }

        vm.startBroadcast();
        MerchantController merchantController = new MerchantController{salt: DEPLOY_SALT}(multisig);
        merchantController.initialize(oracle, operatorsArray, deployedAssets, 1);
        vm.stopBroadcast();

        return merchantController;
    }

    function _deployFactory(address beacon, address multisig) internal returns (WrapFactoryV2) {
        vm.startBroadcast();
        WrapFactoryV2 factory = new WrapFactoryV2{salt: DEPLOY_SALT}(UpgradeableBeacon(beacon), multisig);
        vm.stopBroadcast();

        return factory;
    }

    function _deployImplementation(address merchantController) internal returns (WrappedAssetV2) {
        vm.startBroadcast();
        WrappedAssetV2 implementation = new WrappedAssetV2{salt: DEPLOY_SALT}(merchantController);
        vm.stopBroadcast();

        return implementation;
    }

    function _deployBeacon(address implementation, address multisig) internal returns (UpgradeableBeacon) {
        vm.startBroadcast();
        UpgradeableBeacon beacon = new UpgradeableBeacon{salt: DEPLOY_SALT}(implementation, multisig);
        vm.stopBroadcast();

        return beacon;
    }

    function _joinOperatorsAndMerchants(Actor[] memory operators, Merchant[] memory merchants)
        internal
        view
        returns (Actor[] memory actors)
    {
        uint256 length = operators.length + merchants.length;
        actors = new Actor[](length);

        for (uint256 i; i < length; ++i) {
            if (i < operators.length) {
                actors[i] = operators[i];
            } else {
                bytes32[] memory roles = new bytes32[](1);
                roles[0] = MERCHANT_ROLE;

                uint256 index = i - operators.length;
                actors[i] = Actor({
                    name: merchants[index].name,
                    account: merchants[index].merchantAddr,
                    roles: roles,
                    limit: merchants[index].limit
                });
            }
        }

        return actors;
    }
}
