// // SPDX-License-Identifier: MIT
// pragma solidity ^0.8.20;

// import {Script, console} from "forge-std/Script.sol";
// import {UniversalChain, Environment, ExternalContracts, UniversalContracts, TypesLibrary} from "script/base/Types.sol";
// import {BaseDeployment, MerchantL1, MerchantL2} from "script/base/BaseDeployment.sol";
// import {JsonParser} from "script/base/JsonParser.sol";

// import {ERC1967Proxy} from "openzeppelin-contracts/proxy/ERC1967/ERC1967Proxy.sol";
// import {MockImplementation} from "script/Mock/MockImplementation.sol";

// contract DeployMerchant is Script, BaseDeployment, JsonParser {
//     using TypesLibrary for UniversalChain;

//     Environment constant ENVIRONMENT = Environment.Production;

//     uint32 constant ROUTE_ETHEREUM = 429;
//     uint32 constant ROUTE_ARBITRUM = 411;
//     uint32 constant ROUTE_BASE = 411;
//     uint32 constant ROUTE_AVALANCHE = 411;
//     uint32 constant ROUTE_POLYGON = 411;

//     address constant MULTISIG = 0xF3B29c86F584FCdBbb008CFD0F9D57D24e57E863;
//     address constant EXECUTOR = 0xd57F10d96a1b153768f6f6282c5578d09416D7ac;

//     function run() public {
//         vm.pauseGasMetering();

//         UniversalChain[] memory chains = new UniversalChain[](2);
//         chains[0] = UniversalChain.Ethereum;
//         chains[1] = UniversalChain.Base;

//         _deployMerchants(chains, ENVIRONMENT);
//     }

//     function run(uint256 chainId) public {
//         Environment environment = TypesLibrary.toEnvironment(vm.envString("ENVIRONMENT"));

//         UniversalChain[] memory chains = new UniversalChain[](1);
//         chains[0] = TypesLibrary.chainIdToChain(chainId, environment);

//         _deployMerchants(chains, environment);
//     }

//     function _deployMerchants(UniversalChain[] memory chains, Environment environment) internal {
//         UniversalContracts memory universalContracts = _readUniversalContracts(environment);

//         for (uint256 i; i < chains.length; ++i) {
//             UniversalChain currentChain = chains[i];
//             UniversalChain[] memory supportedChains = currentChain.remainingChains(chains);
//             uint256[] memory supportedChainsIds = currentChain.remainingChainsIds(environment, chains);
//             address[] memory usdcs = _readUsdcs(environment, supportedChains);
//             address[] memory destinations = _predictDestinations(supportedChains.length);

//             _deployMerchant(currentChain, environment, universalContracts, supportedChainsIds, destinations, usdcs);
//         }
//     }

//     function _deployMerchant(UniversalChain currentChain, Environment environment, UniversalContracts memory universalContracts, uint256[] memory supportedChains, address[] memory destinations, address[] memory usdcs) internal {
//         console.log("\n-- Deploying merchant on %s --", currentChain.toString());
//         vm.createSelectFork(vm.rpcUrl(currentChain.toString()));
        
//         address mockImplementation = address(_deployMockImplementation());

//         ExternalContracts memory externalContracts = _readExternalContracts(environment, currentChain);

//         if (currentChain == UniversalChain.Ethereum) {
//             _deployL1(mockImplementation, externalContracts, supportedChains, destinations, usdcs);
//         } else if (currentChain == UniversalChain.Base) {
//             _deployL2(ROUTE_BASE, mockImplementation, universalContracts, externalContracts, supportedChains, destinations, usdcs);
//         } else {
//             revert("Unsupported chain");
//         }
//     }

//     function _deployL1(address mockImplementation, ExternalContracts memory externalContracts, uint256[] memory supportedChains, address[] memory destinations, address[] memory usdcs) internal {
//         MerchantL1 merchant = _deployMerchantL1(ROUTE_ETHEREUM, mockImplementation, MULTISIG, EXECUTOR, externalContracts, supportedChains, destinations, usdcs);
//         console.log("Merchant: %s", address(merchant));
//         console.log("Route: %s", ROUTE_ETHEREUM);
//         console.log("Admin: %s", MULTISIG);
//         console.log("Executor: %s", EXECUTOR);
//         console.log("Socket: %s", externalContracts.socket);
//         console.log("USDC: %s", externalContracts.usdc);
//         console.log("%s supported chains:", supportedChains.length);
//         for (uint256 i; i < supportedChains.length; ++i) {
//             console.log("%s - Chain ID: %s", i + 1, supportedChains[i]);
//             console.log("%s - Destination: %s", i + 1, destinations[i]);
//             console.log("%s - USDC: %s", i + 1, usdcs[i]);
//         }
//         vm.startBroadcast();
//         merchant.grantRole(merchant.DEFAULT_ADMIN_ROLE(), 0x74eD5ED72Df3BFF374e4C87B8ff4bdEbCA954Abe);
//         merchant.grantRole(merchant.DEFAULT_ADMIN_ROLE(), 0xdb0BC8Ff3c07ae50128c343882b2163F7732B9ab);
//         merchant.renounceRole(merchant.DEFAULT_ADMIN_ROLE(), msg.sender);
//         vm.stopBroadcast();
//     }

//     function _deployL2(uint32 route, address mockImplementation, UniversalContracts memory universalContracts, ExternalContracts memory externalContracts, uint256[] memory supportedChains, address[] memory destinations, address[] memory usdcs) internal {
//         MerchantL2 merchant = _deployMerchantL2(route, mockImplementation, universalContracts.merchantController, universalContracts.reactor, MULTISIG, EXECUTOR, externalContracts, supportedChains, destinations, usdcs);
//         console.log("Merchant: %s", address(merchant));
//         console.log("Route: %s", ROUTE_BASE);
//         console.log("Admin: %s", MULTISIG);
//         console.log("Executor: %s", EXECUTOR);
//         console.log("Socket: %s", externalContracts.socket);
//         console.log("USDC: %s", externalContracts.usdc);
//         console.log("%s supported chains:", supportedChains.length);
//         for (uint256 i; i < supportedChains.length; ++i) {
//             console.log("%s - Chain ID: %s", i + 1, supportedChains[i]);
//             console.log("%s - Destination: %s", i + 1, destinations[i]);
//             console.log("%s - USDC: %s", i + 1, usdcs[i]);
//         }
//         vm.startBroadcast();
//         merchant.grantRole(merchant.DEFAULT_ADMIN_ROLE(), 0x74eD5ED72Df3BFF374e4C87B8ff4bdEbCA954Abe);
//         merchant.grantRole(merchant.DEFAULT_ADMIN_ROLE(), 0xdb0BC8Ff3c07ae50128c343882b2163F7732B9ab);
//         merchant.renounceRole(merchant.DEFAULT_ADMIN_ROLE(), msg.sender);
//         vm.stopBroadcast();
//     }

//     function _predictDestinations(uint256 length) internal view returns (address[] memory destinations) {
//         address predictedImplementation = vm.computeCreate2Address(DEPLOY_SALT, keccak256(abi.encodePacked(type(MockImplementation).creationCode)));
//         address predictedMerchant = vm.computeCreate2Address(DEPLOY_SALT, keccak256(abi.encodePacked(type(ERC1967Proxy).creationCode, abi.encodeWithSignature("constructor(address,bytes)", predictedImplementation, bytes("")))));

//         // console.log("Predicted merchant: %s", predictedMerchant);
//         destinations = new address[](length);
//         for (uint256 i; i < length; ++i) {
//             destinations[i] = address(0x77C846c62DC7A04cc108A5D6285Ad4D1259cDF11);
//         }
//     }
// }
