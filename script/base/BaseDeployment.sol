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
        vm.broadcast();
        return new MockImplementation{salt: DEPLOY_SALT}();
    }

    function _deployMerchantL1Implementation(ExternalContracts memory externalContracts, uint32 route) internal returns (MerchantL1) {
        vm.startBroadcast();
        MerchantL1 merchantImpl = new MerchantL1{salt: DEPLOY_SALT}(externalContracts.usdc, externalContracts.socket, route);
        vm.stopBroadcast();

        return merchantImpl;
    }

    function _deployMerchantL1(
        uint32 route,
        address mockImplementation,
        ExternalContracts memory externalContracts,
        Actor[] memory actors,
        uint256[] memory chainIds,
        address[] memory destinations,
        address[] memory usdc
    ) internal returns (MerchantL1) {
        vm.startBroadcast();
        // Deploy the proxy with a mock implementation to get the same address across chains
        ERC1967Proxy merchantProxy = new ERC1967Proxy{salt: DEPLOY_SALT}(mockImplementation, bytes(""));

        // Deploy the real implementation
        MerchantL1 merchantImpl = _deployMerchantL1Implementation(externalContracts, route);

        // Convert actors to accounts and roles
        (address[] memory accounts, bytes32[] memory roles) = _actorsToAccountsAndRoles(actors);

        // Upgrade the proxy to the real implementation
        UUPSUpgradeable(address(merchantProxy)).upgradeToAndCall(address(merchantImpl), abi.encodeWithSelector(merchantImpl.initialize.selector, accounts, roles, chainIds, destinations, usdc));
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
        uint32 route,
        address mockImplementation,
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

        // Deploy the real implementation
        MerchantL2 merchantImpl = _deployMerchantL2Implementation(externalContracts, route);

        // Convert actors to accounts and roles
        (address[] memory accounts, bytes32[] memory roles) = _actorsToAccountsAndRoles(actors);

        // Upgrade the proxy to the real implementation
        UUPSUpgradeable(address(merchantProxy)).upgradeToAndCall(address(merchantImpl), abi.encodeWithSelector(merchantImpl.initialize.selector, universalContracts.merchantController, universalContracts.reactor, accounts, roles, chainIds, destinations, usdcs));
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

    function _actorsToAccountsAndRoles(Actor[] memory actors) internal pure returns (address[] memory accounts, bytes32[] memory roles) {
        uint256 length;
        for (uint256 i; i < actors.length; ++i) {
            for (uint256 j; j < actors[i].roles.length; ++j) {
                length++;
            }
        }

        address[] memory accounts = new address[](length);
        bytes32[] memory roles = new bytes32[](length);
        uint256 index;
        for (uint256 i; i < actors.length; ++i) {
            for(uint256 j; j < actors[i].roles.length; ++j) {
                accounts[index] = actors[i].account;
                roles[index] = actors[i].roles[j];
                index++;
            }
        }

        return (accounts, roles);
    }
}
