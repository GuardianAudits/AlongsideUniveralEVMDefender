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

//     MerchantBase 

//     Environment constant ENVIRONMENT = Environment.Production;

//     uint32 constant ROUTE_ETHEREUM = 429;
//     uint32 constant ROUTE_BASE = 411;

//     address constant MULTISIG = 0xF3B29c86F584FCdBbb008CFD0F9D57D24e57E863;
//     address constant EXECUTOR = 0xd57F10d96a1b153768f6f6282c5578d09416D7ac;

//     function run() public {
//         vm.pauseGasMetering();

//         UniversalChain[] memory chains = new UniversalChain[](2);
//         chains[0] = UniversalChain.Ethereum;
//         chains[1] = UniversalChain.Base;

//         _deployMerchants(chains);
//     }

//     function _deployMerchants(UniversalChain[] memory chains) internal {
//         UniversalContracts memory universalContracts = _readUniversalContracts(ENVIRONMENT);

//         // for (uint256 i; i < chains.length; ++i) {
//             UniversalChain currentChain = chains[1];
//             UniversalChain[] memory supportedChains = currentChain.remainingChains(chains);
//             uint256[] memory supportedChainsIds = currentChain.remainingChainsIds(ENVIRONMENT, chains);
//             address[] memory usdcs = _readUsdcs(ENVIRONMENT, supportedChains);
//             address[] memory destinations = _predictDestinations(supportedChains.length);

//             _deployMerchant(currentChain, universalContracts, supportedChainsIds, destinations, usdcs);
//         // }
//     }

//     function _deployMerchant(UniversalChain currentChain, UniversalContracts memory universalContracts, uint256[] memory supportedChains, address[] memory destinations, address[] memory usdcs) internal {
//         console.log("\n-- Deploying merchant on %s --", currentChain.toString());
//         vm.createSelectFork(vm.rpcUrl(currentChain.toString()));
        
//         address mockImplementation = address(_deployMockImplementation());

//         ExternalContracts memory externalContracts = _readExternalContracts(ENVIRONMENT, currentChain);

//         if (currentChain == UniversalChain.Ethereum) {
//             MerchantL1 merchant = _deployMerchantL1(ROUTE_ETHEREUM, mockImplementation, MULTISIG, EXECUTOR, externalContracts, supportedChains, destinations, usdcs);
//             console.log("Merchant: %s", address(merchant));
//             console.log("Route: %s", ROUTE_ETHEREUM);
//             console.log("Admin: %s", MULTISIG);
//             console.log("Executor: %s", EXECUTOR);
//             console.log("Socket: %s", externalContracts.socket);
//             console.log("USDC: %s", externalContracts.usdc);
//             console.log("%s supported chains:", supportedChains.length);
//             for (uint256 i; i < supportedChains.length; ++i) {
//                 console.log("%s - Chain ID: %s", i + 1, supportedChains[i]);
//                 console.log("%s - Destination: %s", i + 1, destinations[i]);
//                 console.log("%s - USDC: %s", i + 1, usdcs[i]);
//             }
//             vm.startBroadcast();
//             merchant.grantRole(merchant.DEFAULT_ADMIN_ROLE(), 0x74eD5ED72Df3BFF374e4C87B8ff4bdEbCA954Abe);
//             merchant.grantRole(merchant.DEFAULT_ADMIN_ROLE(), 0xdb0BC8Ff3c07ae50128c343882b2163F7732B9ab);
//             merchant.renounceRole(merchant.DEFAULT_ADMIN_ROLE(), msg.sender);
//             vm.stopBroadcast();
//         } else if (currentChain == UniversalChain.Base) {
//             MerchantL2 merchant = _deployMerchantL2(ROUTE_BASE, mockImplementation, universalContracts.merchantController, universalContracts.reactor, MULTISIG, EXECUTOR, externalContracts, supportedChains, destinations, usdcs);
//             console.log("Merchant: %s", address(merchant));
//             console.log("Route: %s", ROUTE_BASE);
//             console.log("Admin: %s", MULTISIG);
//             console.log("Executor: %s", EXECUTOR);
//             console.log("Socket: %s", externalContracts.socket);
//             console.log("USDC: %s", externalContracts.usdc);
//             console.log("%s supported chains:", supportedChains.length);
//             for (uint256 i; i < supportedChains.length; ++i) {
//                 console.log("%s - Chain ID: %s", i + 1, supportedChains[i]);
//                 console.log("%s - Destination: %s", i + 1, destinations[i]);
//                 console.log("%s - USDC: %s", i + 1, usdcs[i]);
//             }
//             vm.startBroadcast();
//             merchant.grantRole(merchant.DEFAULT_ADMIN_ROLE(), 0x74eD5ED72Df3BFF374e4C87B8ff4bdEbCA954Abe);
//             merchant.grantRole(merchant.DEFAULT_ADMIN_ROLE(), 0xdb0BC8Ff3c07ae50128c343882b2163F7732B9ab);
//             merchant.renounceRole(merchant.DEFAULT_ADMIN_ROLE(), msg.sender);
//             vm.stopBroadcast();
//         } else {
//             revert("Unsupported chain");
//         }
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
