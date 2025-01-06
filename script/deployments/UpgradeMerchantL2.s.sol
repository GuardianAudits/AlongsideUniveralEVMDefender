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
//     UniversalChain constant CURRENT_CHAIN = UniversalChain.Base;

//     MerchantL2 MERCHANT = MerchantL2(0x77C846c62DC7A04cc108A5D6285Ad4D1259cDF11);

//     uint32 constant ROUTE = 411;
//     address constant USDC = 0x833589fCD6eDb6E08f4c7C32D4f71b54bdA02913;
//     address constant SOCKET = 0x3a23F943181408EAC424116Af7b7790c94Cb97a5;
//     address constant MULTISIG = 0xF3B29c86F584FCdBbb008CFD0F9D57D24e57E863;

//     function run() public {
//         vm.pauseGasMetering();

//         vm.createSelectFork(vm.rpcUrl(CURRENT_CHAIN.toString()));


//         MerchantL2 implementation = _deployMerchantL2Implementation(USDC, SOCKET, ROUTE);

//         console.log("Implementation: %s", address(implementation));   
//     }
// }