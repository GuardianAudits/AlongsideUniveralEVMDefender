// SPDX-License-Identifier: UNLICENSED
pragma solidity >=0.8.0;

import {Script, console} from "forge-std/Script.sol";

import {Actor, Asset, Environment, UniversalChain, UniversalContracts,ExternalContracts, TypesLibrary} from "script/base/Types.sol";
import {BaseDeployment, UniversalOracle, MerchantController, WrappedAssetV2, UpgradeableBeacon, WrapFactoryV2} from "script/base/BaseDeployment.sol";
import {JsonParser} from "script/base/JsonParser.sol";

import {ERC20Mock} from "test/Mocks/ERC20Mock.sol";
import {IERC20} from "openzeppelin-contracts/token/ERC20/IERC20.sol";

contract DevDeploymentScrip is BaseDeployment, JsonParser {
    using TypesLibrary for UniversalChain;
    
    Environment constant ENVIRONMENT = Environment.Development;
    UniversalChain chain = UniversalChain.Base;

    function run(uint256 _chainId) public {
        chain = TypesLibrary.chainIdToChain(_chainId);
    }

    function _deployChain() internal {
        vm.createSelectFork(vm.rpcUrl(chain.toString()));
        // Mock Permit2
        if (PERMIT2.code.length == 0) {
            _mockPermit2();
        }

        // Deploy Mock USDC and Mint to USER
        address _usdc = _deployMockUSDC();

        UniversalContracts memory universalContracts;

        // Read Actors
        (Actor[] memory operators, address multisig) = _readActors(ENVIRONMENT, chain);
        for(uint256 i; i < operators.length; ++i) {
            Actor memory actor = operators[i];
            _mintUSDC(_usdc, actor.account, 200_000 ether);
        }

        // Read Assets
        Asset[] memory assets = _readAssets(ENVIRONMENT, chain);

        // Read External Contracts
        ExternalContracts memory externalContracts = _readExternalContracts(ENVIRONMENT, chain);

        // Deploy Aggregator
        (universalContracts.reactor, universalContracts.quoter) = _deployAggregator(multisig);

        // Deploy Oracle
        UniversalOracle oracle = _deployOracle(assets, externalContracts, multisig);
        universalContracts.oracle = address(oracle);

        // Deploy Merchant Controller
        MerchantController merchantController = _deployMerchantController(assets, operators, address(oracle), multisig);
        universalContracts.merchantController = address(merchantController);

        // Deploy Implementation and Beacon
        WrappedAssetV2 implementation = _deployImplementation(address(merchantController));
        UpgradeableBeacon beacon = _deployBeacon(address(implementation), multisig);
        universalContracts.beacon = address(beacon);

        // Deploy Factory
        WrapFactoryV2 factory = _deployFactory(universalContracts.beacon, multisig);
        universalContracts.factory = address(factory);

        // Deploy Assets
        for(uint256 i; i < assets.length; ++i) {
            Asset memory asset = assets[i];
            vm.broadcast();
            factory.deployBeaconProxy(asset.name, asset.symbol, multisig);
        }

    }

    function _mintUSDC(address _usdc, address to, uint256 amount) internal {
        vm.broadcast();
        ERC20Mock(_usdc).mint(to, amount);
    }

    function _deployMockUSDC() internal returns (address) {
        vm.broadcast();
        ERC20Mock usdcMock = new ERC20Mock{salt: DEPLOY_SALT}("USD Coin", "USDC", 6);

        console.log("Mock USDC: ", address(usdcMock));

        return address(usdcMock);
    }

    function _mockPermit2() internal {
        bytes memory bytecode = vm.getDeployedCode("lib/UniswapX/lib/permit2/out/Permit2.sol/Permit2.json");

        vm.rpc(
            "anvil_setCode", string(abi.encodePacked('["', vm.toString(PERMIT2), '", "', vm.toString(bytecode), '"]'))
        );
    }

}
