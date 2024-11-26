// SPDX-License-Identifier: UNLICENSED
pragma solidity >=0.8.0;

import "script/BaseScriptV2.sol";

import {Script, console} from "forge-std/Script.sol";

import {ERC20Mock} from "test/Mocks/ERC20Mock.sol";
import {IERC20} from "openzeppelin-contracts/token/ERC20/IERC20.sol";

/*
Deployment Process:
1. Oracle:
2. Merchant Controller
3. Factory
4. Deploy Assets
5. Add them to Oracle
6. Add them to Merchant Controller
*/

contract DevDeploymentScriptV2 is BaseScriptV2 {
    string public constant ENVIRONMENT = "development";
    address public constant EXECUTOR = 0x1e95aCCf28e32090D7CD2501362E1E5b7Fb6F577;
    address public constant WITNESS = 0x701fbB21fBdc05F0651a8eBaE3C384172BA7ECe2;
    address public immutable USER = vm.addr(vm.envUint("USER_KEY"));

    function run() public {
        run(vm.envUint("CHAIN"));
    }

    function run(uint256 chain) public usingEnvironment(ENVIRONMENT, chain) {
        sequencerUptimeFeed = makeAddr("SEQUENCER_UPTIME_FEED");
        multisig = msg.sender;

        // MOCK PERMIT2
        if (PERMIT2.code.length == 0) {
            _mockPermit2();
        }

        // DEPLOY MOCK USDC AND MINT TO USER
        address _usdc = _deployMockUSDC();
        _mintUSDC(_usdc, USER, 100_000 ether);

        // DEPLOY AGGREGATOR
        _deployAggregator();

        // DEPLOY ORACLE
        _deployOracle(new address[](0), new UniversalOracle.Feed[](0));

        // DEPLOY MERCHANT CONTROLLER
        MerchantController.Operator[] memory operators = new MerchantController.Operator[](3);
        operators[0] =
            MerchantController.Operator({role: keccak256("WITNESS_ROLE"), operator: WITNESS, limit: 200_000 ether});
        operators[1] =
            MerchantController.Operator({role: keccak256("MINTER_ROLE"), operator: EXECUTOR, limit: 200_000 ether});
        operators[2] =
            MerchantController.Operator({role: keccak256("BURNER_ROLE"), operator: EXECUTOR, limit: 200_000 ether});
        _deployMerchantController(new address[](0), operators);

        // DEPLOY MERCHANT
        address deployedMerchant =
            _deployMerchantL2(411, EXECUTOR, _usdc, new uint256[](0), new address[](0), new address[](0));

        // SET WITNESS IN MERCHANT
        vm.startBroadcast();
        MerchantL2(deployedMerchant).grantRole(keccak256("WITNESS_ROLE"), WITNESS);
        vm.stopBroadcast();

        // MINT USDC TO MERCHANTS
        _mintUSDC(_usdc, deployedMerchant, 200_000 ether);
        _mintUSDC(_usdc, EXECUTOR, 200_000 ether);

        // SET ROLE AND MINT LIMIT IN MERCHANT CONTROLLER
        vm.startBroadcast();
        merchantController.grantRole(keccak256("MINTER_ROLE"), deployedMerchant);
        merchantController.grantRole(keccak256("BURNER_ROLE"), deployedMerchant);
        merchantController.setMintLimit(deployedMerchant, 100_000 ether);
        vm.stopBroadcast();

        // DEPLOY FACTORY
        _deployBeacon();
        _deployFactory();

        // DEPLOY ASSETS
        Asset[] memory deployedAssets = _deployAssets();
        _setOracleAssets(deployedAssets);
        _setControllerAssetsWhitelist(deployedAssets);

        // USER APPROVALS
        vm.startBroadcast(vm.envUint("USER_KEY"));
        uint256 length = deployedAssets.length;
        for (uint256 i; i < length; ++i) {
            IERC20(deployedAssets[i].proxyAddr).approve(address(PERMIT2), type(uint256).max);
        }
        ERC20Mock(_usdc).approve(address(PERMIT2), type(uint256).max);
        vm.stopBroadcast();

        // MERCHANT APPROVALS
        vm.startBroadcast(vm.envUint("MERCHANT_KEY"));
        length = deployedAssets.length;
        for (uint256 i; i < length; ++i) {
            IERC20(deployedAssets[i].proxyAddr).approve(address(reactor), type(uint256).max);
        }
        ERC20Mock(_usdc).approve(address(reactor), type(uint256).max);
        vm.stopBroadcast();
    }

    function _deployMockUSDC() internal returns (address) {
        vm.broadcast();
        ERC20Mock usdcMock = new ERC20Mock{salt: deploySalt}("USD Coin", "USDC", 6);

        console.log("Mock USDC: ", address(usdcMock));

        return address(usdcMock);
    }

    function _mintUSDC(address _usdc, address to, uint256 amount) internal {
        vm.broadcast();
        ERC20Mock(_usdc).mint(to, amount);
    }

    function _mockPermit2() internal {
        bytes memory bytecode = vm.getDeployedCode("lib/UniswapX/lib/permit2/out/Permit2.sol/Permit2.json");

        vm.rpc(
            "anvil_setCode", string(abi.encodePacked('["', vm.toString(PERMIT2), '", "', vm.toString(bytecode), '"]'))
        );
    }

    function _checkAsserts(uint256 currentChain) internal view {
        // address knownMerchant = address(0x1e95aCCf28e32090D7CD2501362E1E5b7Fb6F577);
        // address knownWitness = address(0x701fbB21fBdc05F0651a8eBaE3C384172BA7ECe2);
        // address knownAdmin = address(0xCff845E47CB55Bd611cC4517a80e9CB571aDc5b0);

        // uint256[] memory knownChains = new uint256[](4);
        // knownChains[0] = uint256(4216142);
        // knownChains[1] = uint256(845321);
        // knownChains[2] = uint256(431133);
        // knownChains[3] = uint256(800011);

        // address[] memory knownOperators = new address[](2);
        // knownOperators[0] = knownMerchant;
        // knownOperators[1] = knownWitness;

        // uint256[] memory knownLimits = new uint256[](2);
        // knownLimits[0] = 1000000000000000000000000;
        // knownLimits[1] = 1000000000000000000000000;

        // _assertAll(currentChain, knownMerchant, knownWitness, knownAdmin, knownOperators, knownChains, knownLimits);
    }
}
