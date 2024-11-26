// SPDX-License-Identifier: UNLICENSED
pragma solidity >=0.8.0;

import "script/BaseScriptV2.sol";

import {Script, console} from "forge-std/Script.sol";

import {ERC20Mock} from "test/Mocks/ERC20Mock.sol";
import {IERC20} from "openzeppelin-contracts/token/ERC20/IERC20.sol";

/*
Deployment Process:
1. Deploy Oracle
2. Deploy Merchant Controller
3. Add existing assets and operators to Merchant Controller
4. Deploy Merchant Contracts
5. Add Merchant Contracts to Merchant Controller
6. Upgrade existing assets
7. Deploy new Factory
*/

contract StagingDeploymentScriptV2 is BaseScriptV2 {
    string public constant ENVIRONMENT = "staging";
    address public constant EXECUTOR = 0xF3B29c86F584FCdBbb008CFD0F9D57D24e57E863;
    address public constant WITNESS = 0x3E1d6223614beB882144509E451c64605bc7c8D4;

    function run() public {
        run(vm.envUint("CHAIN"));
    }

    function run(uint256 chain) public usingEnvironment(ENVIRONMENT, chain) {
        address _usdc = 0x46dACDDaC03a89D1ECAB616ECB7939BA39441Ed4;

        // DEPLOY AGGREGATOR
        _deployAggregator();

        // GET ASSETS AND FEEDS
        (address[] memory _assets, UniversalOracle.Feed[] memory feeds) = _getFeeds();

        // DEPLOY ORACLE
        _deployOracle(_assets, feeds);

        // DEPLOY MERCHANT CONTROLLER
        MerchantController.Operator[] memory operators = _getOperators();
        _deployMerchantController(_assets, operators);

        // DEPLOY MERCHANT
        address deployedMerchant =
            _deployMerchantL2(411, EXECUTOR, _usdc, new uint256[](0), new address[](0), new address[](0));

        // SET WITNESS IN MERCHANT
        vm.startBroadcast();
        MerchantL2(deployedMerchant).grantRole(keccak256("WITNESS_ROLE"), WITNESS);
        vm.stopBroadcast();

        // SET ROLE AND MINT LIMIT IN MERCHANT CONTROLLER
        vm.startBroadcast();
        merchantController.grantRole(keccak256("MINTER_ROLE"), deployedMerchant);
        merchantController.grantRole(keccak256("BURNER_ROLE"), deployedMerchant);
        merchantController.setMintLimit(deployedMerchant, 100_000 ether);
        vm.stopBroadcast();

        // UPGRADE ASSETS
        address assetImpl = _deployImplementation();
        
        vm.broadcast();
        beacon.upgradeTo(assetImpl);

        // DEPLOY FACTORY
        _deployFactory();

        // CHECK ASSERTIONS
        _checkAsserts();
    }

    function _checkAsserts() internal view {
        address knownMerchant = address(0xF3B29c86F584FCdBbb008CFD0F9D57D24e57E863);
        address knownWitness = address(0x3E1d6223614beB882144509E451c64605bc7c8D4);
        address knownAdmin = address(0x66595ccF4D1Af8D522827D63E1B127b03877BAD7);
        
        address[] memory knownOperators = new address[](2);
        knownOperators[0] = knownMerchant;
        knownOperators[1] = knownWitness;

        uint256[] memory knownLimits = new uint256[](2);
        knownLimits[0] = 1000000000000000000000000;
        knownLimits[1] = 1000000000000000000000000;

        _assertAll(knownMerchant, knownWitness, knownAdmin, knownOperators, knownLimits);
    }
}
