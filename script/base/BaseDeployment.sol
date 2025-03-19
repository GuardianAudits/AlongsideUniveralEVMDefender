//SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Script, console} from "forge-std/Script.sol";
import "./Types.sol";

import {IPermit2} from "permit2/src/interfaces/IPermit2.sol";
import {ExclusiveDutchOrderReactor} from "UniswapX/src/reactors/ExclusiveDutchOrderReactor.sol";
import {OrderQuoter} from "UniswapX/src/lens/OrderQuoter.sol";

import {UniversalOracle} from "src/oracle/UniversalOracle.sol";
import {MockImplementation} from "script/Mock/MockImplementation.sol";
import {MerchantL1} from "src/merchant/MerchantL1.sol";
import {MerchantL2} from "src/merchant/MerchantL2.sol";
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

    function _deployOracle(Asset[] memory _assets, ExternalContracts memory externalContracts, address multisig) internal returns (UniversalOracle oracle) {
        uint256 length = _assets.length;
        address[] memory assetsAddresses = new address[](length);
        UniversalOracle.Feed[] memory feeds = new UniversalOracle.Feed[](length);

        for (uint256 i; i < length; ++i) {
            assetsAddresses[i] = _assets[i].assetAddr;
            feeds[i] = UniversalOracle.Feed({
                feedType: _assets[i].feedType == FeedType.Chainlink ? UniversalOracle.FeedType.Chainlink : UniversalOracle.FeedType.Manual,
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

    function _deployMerchantsL1(ExternalContracts memory externalContracts, uint32 route, Merchant[] memory merchants, uint256[] memory chainIds, address[] memory usdcs) internal returns (MerchantL1[] memory deployedMerchants) {
        require(chainIds.length == usdcs.length, "Destination Chains and USDCs must be the same length");
        
        MockImplementation mockImplementation = _deployMockImplementation();
        MerchantL1 merchantL1Implementation;

        deployedMerchants = new MerchantL1[](merchants.length);

        for (uint256 i; i < merchants.length; ++i) {
            require(merchants[i].merchantType == MerchantType.L1, "Merchant is not L1");
            // If there is no implementation deployed, deploy one
            if (address(merchantL1Implementation) == address(0)) {
                merchantL1Implementation = _deployMerchantL1Implementation(externalContracts, route);
            }

            address[] memory destinations = new address[](chainIds.length);
            for (uint256 j; j < chainIds.length; ++j) {
                destinations[j] = merchants[i].merchantAddr;
            }

            deployedMerchants[i] = _deployMerchantL1(address(mockImplementation), address(merchantL1Implementation), externalContracts, merchants[i].actors, chainIds, destinations, usdcs);
        }
    }

    function _deployMerchantsL2(ExternalContracts memory externalContracts, UniversalContracts memory universalContracts, uint32 route, Merchant[] memory merchants, uint256[] memory chainIds, address[] memory usdcs) internal returns (MerchantL2[] memory deployedMerchants) {
        require(chainIds.length == usdcs.length, "Destination Chains and USDCs must be the same length");
        
        MockImplementation mockImplementation = _deployMockImplementation();
        MerchantL2 merchantL2Implementation;

        deployedMerchants = new MerchantL2[](merchants.length);

        for (uint256 i; i < merchants.length; ++i) {
            require(merchants[i].merchantType == MerchantType.L2, "Merchant is not L2");

            // If there is no implementation deployed, deploy one
            if (address(merchantL2Implementation) == address(0)) {
                merchantL2Implementation = _deployMerchantL2Implementation(externalContracts, route);
            }

            address[] memory destinations = new address[](chainIds.length);
            for (uint256 j; j < chainIds.length; ++j) {
                destinations[j] = merchants[i].merchantAddr;
            }

            deployedMerchants[i] = _deployMerchantL2(address(mockImplementation), address(merchantL2Implementation), universalContracts, externalContracts, merchants[i].actors, chainIds, destinations, usdcs);
        }
    }

    function _deployMerchantL1Implementation(ExternalContracts memory externalContracts, uint32 route) internal returns (MerchantL1) {
        vm.startBroadcast();
        MerchantL1 merchantImpl = new MerchantL1{salt: DEPLOY_SALT}(externalContracts.usdc, externalContracts.socket, route);
        vm.stopBroadcast();

        return merchantImpl;
    }

    function _deployMerchantL1Implementation(address usdc, address socket, uint32 route) internal returns (MerchantL1) {
        vm.startBroadcast();
        MerchantL1 merchantImpl = new MerchantL1{salt: DEPLOY_SALT}(usdc, socket, route);
        vm.stopBroadcast();

        return merchantImpl;
    }

    function _deployMerchantL1(
        address mockImplementation,
        address realImplementation,
        ExternalContracts memory externalContracts,
        Actor[] memory actors,
        uint256[] memory chainIds,
        address[] memory destinations,
        address[] memory usdc
    ) internal returns (MerchantL1) {
        vm.startBroadcast();
        // Deploy the proxy with a mock implementation to get the same address across chains
        ERC1967Proxy merchantProxy = new ERC1967Proxy{salt: DEPLOY_SALT}(mockImplementation, bytes(""));

        // Convert actors to accounts and roles
        (address[] memory accounts, bytes32[] memory roles) = TypesLibrary.actorsToAccountsAndRoles(actors);

        // Upgrade the proxy to the real implementation
        UUPSUpgradeable(address(merchantProxy)).upgradeToAndCall(address(realImplementation), abi.encodeWithSelector(MerchantL1.initialize.selector, accounts, roles, chainIds, destinations, usdc));
        vm.stopBroadcast();

        return MerchantL1(address(merchantProxy));
    }

    function _deployMerchantL2Implementation(ExternalContracts memory externalContracts, uint32 route) internal returns (MerchantL2) {
        vm.startBroadcast();
        MerchantL2 merchantImpl = new MerchantL2{salt: DEPLOY_SALT}(externalContracts.usdc, externalContracts.socket, route);

        vm.stopBroadcast();

        return merchantImpl;
    }

    function _deployMerchantL2(
        address mockImplementation,
        address realImplementation,
        UniversalContracts memory universalContracts,
        ExternalContracts memory externalContracts,
        Actor[] memory actors,
        uint256[] memory chainIds,
        address[] memory destinations,
        address[] memory usdcs
    ) internal returns (MerchantL2) {
        vm.startBroadcast();
        // Deploy the proxy with a mock implementation to get the same address across chains
        ERC1967Proxy merchantProxy = new ERC1967Proxy{salt: DEPLOY_SALT}(mockImplementation, bytes(""));

        // Convert actors to accounts and roles
        (address[] memory accounts, bytes32[] memory roles) = TypesLibrary.actorsToAccountsAndRoles(actors);

        // Upgrade the proxy to the real implementation
        UUPSUpgradeable(address(merchantProxy)).upgradeToAndCall(address(realImplementation), abi.encodeWithSelector(MerchantL2.initialize.selector, universalContracts.merchantController, universalContracts.reactor, accounts, roles, chainIds, destinations, usdcs));
        vm.stopBroadcast();

        return MerchantL2(address(merchantProxy));
    }

    function _deployMerchantController(Asset[] memory assets, Actor[] memory operators, address oracle, address usdc, address multisig) internal returns (MerchantController) {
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
            for(uint256 j; j < operators[i].roles.length; ++j) {
                operatorsArray[index] = MerchantController.Operator({
                    role: operators[i].roles[j],
                    operator: operators[i].account,
                    limit: operators[i].limit
                });
                index++;
            }
        }

        vm.startBroadcast();
        MerchantController merchantController =
            new MerchantController{salt: DEPLOY_SALT}(multisig);
        merchantController.initialize(oracle, usdc, operatorsArray, deployedAssets);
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

    function _joinOperatorsAndMerchants(Actor[] memory operators, Merchant[] memory merchants) internal view returns (Actor[] memory actors) {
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
