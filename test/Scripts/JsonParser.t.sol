// import {Test, console} from "forge-std/Test.sol";
// import {JsonParser} from "script/base/JsonParser.sol";
// import {Logger} from "script/base/Logger.sol";
// import "script/base/Types.sol";

// contract JsonParserTest is Test, JsonParser, Logger {
//     using TypesLibrary for UniversalChain;

//     function test_print_roles() public {
//         console.log("WITNESS_ROLE: ");
//         console.logBytes32(WITNESS_ROLE);
//     }

//     // =================== Read Universal Contracts ===================
//     // ========================= Production ==========================
//     function test_readUniversalContracts_production() public view {
//         UniversalContracts memory contracts = _readUniversalContracts(Environment.Production);
//         _printUniversalContracts(contracts);
//     }

//     // ======================== Staging ========================
//     function test_readUniversalContracts_staging() public view {
//         UniversalContracts memory contracts = _readUniversalContracts(Environment.Staging);
//         _printUniversalContracts(contracts);
//     }

//     // ========================= Development ==========================
//     function test_readUniversalContracts_development() public view {
//         UniversalContracts memory contracts = _readUniversalContracts(Environment.Development);
//         _printUniversalContracts(contracts);
//     }

//     // =================== Read External Contracts ===================
//     // ========================= Production ==========================
//     function test_readExternalContracts_production_arbitrum() public view {
//         ExternalContracts memory contracts = _readExternalContracts(Environment.Production, UniversalChain.Arbitrum);
//         _printExternalContracts(contracts);
//     }

//     function test_readExternalContracts_production_base() public view {
//         ExternalContracts memory contracts = _readExternalContracts(Environment.Production, UniversalChain.Base);
//         _printExternalContracts(contracts);
//     }

//     function test_readExternalContracts_production_avalanche() public view {
//         ExternalContracts memory contracts = _readExternalContracts(Environment.Production, UniversalChain.Avalanche);
//         _printExternalContracts(contracts);
//     }

//     function test_readExternalContracts_production_polygon() public view {
//         ExternalContracts memory contracts = _readExternalContracts(Environment.Production, UniversalChain.Polygon);
//         _printExternalContracts(contracts);
//     }

//     // ======================== Staging ========================
//     function test_readExternalContracts_staging_arbitrum() public view {
//         ExternalContracts memory contracts = _readExternalContracts(Environment.Staging, UniversalChain.Arbitrum);
//         _printExternalContracts(contracts);
//     }

//     function test_readExternalContracts_staging_base() public view {
//         ExternalContracts memory contracts = _readExternalContracts(Environment.Staging, UniversalChain.Base);
//         _printExternalContracts(contracts);
//     }

//     function test_readExternalContracts_staging_avalanche() public view {
//         ExternalContracts memory contracts = _readExternalContracts(Environment.Staging, UniversalChain.Avalanche);
//         _printExternalContracts(contracts);
//     }

//     function test_readExternalContracts_staging_polygon() public view {
//         ExternalContracts memory contracts = _readExternalContracts(Environment.Staging, UniversalChain.Polygon);
//         _printExternalContracts(contracts);
//     }

//     // =================== Read USDC Contracts =======================
//     // ======================== Production ==========================
//     function test_readUsdcs_production() public view {
//         UniversalChain[] memory chains = new UniversalChain[](4);
//         chains[0] = UniversalChain.Arbitrum;
//         chains[1] = UniversalChain.Base;
//         chains[2] = UniversalChain.Avalanche;
//         chains[3] = UniversalChain.Polygon;

//         address[] memory usdcs = _readUsdcs(Environment.Production, chains);
//         _printUsdcs(chains, usdcs);
//     }

//     // ======================== Staging ==========================
//     function test_readUsdcs_staging() public view {
//         UniversalChain[] memory chains = new UniversalChain[](4);
//         chains[0] = UniversalChain.Arbitrum;
//         chains[1] = UniversalChain.Base;
//         chains[2] = UniversalChain.Avalanche;
//         chains[3] = UniversalChain.Polygon;

//         address[] memory usdcs = _readUsdcs(Environment.Staging, chains);
//         _printUsdcs(chains, usdcs);
//     }

//     // =================== Read Assets =======================
//     // =================== Production ========================
//     function test_readAssets_production_arbitrum() public {
//         Asset[] memory assets = _readAssets(Environment.Production, UniversalChain.Arbitrum);
//         _printAssets(assets);
//     }

//     function test_readAssets_production_base() public {
//         Asset[] memory assets = _readAssets(Environment.Production, UniversalChain.Base);
//         _printAssets(assets);
//     }

//     function test_readAssets_production_avalanche() public {
//         Asset[] memory assets = _readAssets(Environment.Production, UniversalChain.Avalanche);
//         _printAssets(assets);
//     }

//     function test_readAssets_production_polygon() public {
//         Asset[] memory assets = _readAssets(Environment.Production, UniversalChain.Polygon);
//         _printAssets(assets);
//     }

//     // =================== Staging ========================
//     function test_readAssets_staging_arbitrum() public {
//         Asset[] memory assets = _readAssets(Environment.Staging, UniversalChain.Arbitrum);
//         _printAssets(assets);
//     }

//     function test_readAssets_staging_base() public {
//         Asset[] memory assets = _readAssets(Environment.Staging, UniversalChain.Base);
//         _printAssets(assets);
//     }

//     function test_readAssets_staging_avalanche() public {
//         Asset[] memory assets = _readAssets(Environment.Staging, UniversalChain.Avalanche);
//         _printAssets(assets);
//     }

//     function test_readAssets_staging_polygon() public {
//         Asset[] memory assets = _readAssets(Environment.Staging, UniversalChain.Polygon);
//         _printAssets(assets);
//     }

//     // =================== Development ========================
//     function test_readAssets_development_arbitrum() public {
//         Asset[] memory assets = _readAssets(Environment.Development, UniversalChain.Arbitrum);
//         _printAssets(assets);
//     }

//     function test_readAssets_development_base() public {
//         Asset[] memory assets = _readAssets(Environment.Development, UniversalChain.Base);
//         _printAssets(assets);
//     }

//     function test_readAssets_development_avalanche() public {
//         Asset[] memory assets = _readAssets(Environment.Development, UniversalChain.Avalanche);
//         _printAssets(assets);
//     }

//     function test_readAssets_development_polygon() public {
//         Asset[] memory assets = _readAssets(Environment.Development, UniversalChain.Polygon);
//         _printAssets(assets);
//     }

//     // ========== Read Merchant Controller Actors ============
//     // =================== Production ========================
//     function test_readMerchantControllerActors_production_arbitrum() public {
//         (Actor[] memory actors, address multisig) =
//             _readMerchantControllerActors(Environment.Production, UniversalChain.Arbitrum);
//         console.log("Multisig: ", multisig);
//         _printActors(actors, "");
//     }

//     function test_readMerchantControllerActors_production_base() public {
//         (Actor[] memory actors, address multisig) =
//             _readMerchantControllerActors(Environment.Production, UniversalChain.Base);
//         console.log("Multisig: ", multisig);
//         _printActors(actors, "");
//     }

//     function test_readMerchantControllerActors_production_avalanche() public {
//         (Actor[] memory actors, address multisig) =
//             _readMerchantControllerActors(Environment.Production, UniversalChain.Avalanche);
//         console.log("Multisig: ", multisig);
//         _printActors(actors, "");
//     }

//     function test_readMerchantControllerActors_production_polygon() public {
//         (Actor[] memory actors, address multisig) =
//             _readMerchantControllerActors(Environment.Production, UniversalChain.Polygon);
//         console.log("Multisig: ", multisig);
//         _printActors(actors, "");
//     }

//     // =================== Staging ========================
//     function test_readMerchantControllerActors_staging_arbitrum() public {
//         (Actor[] memory actors, address multisig) =
//             _readMerchantControllerActors(Environment.Staging, UniversalChain.Arbitrum);
//         console.log("Multisig: ", multisig);
//         _printActors(actors, "");
//     }

//     function test_readMerchantControllerActors_staging_base() public {
//         (Actor[] memory actors, address multisig) =
//             _readMerchantControllerActors(Environment.Staging, UniversalChain.Base);
//         console.log("Multisig: ", multisig);
//         _printActors(actors, "");
//     }

//     function test_readMerchantControllerActors_staging_avalanche() public {
//         (Actor[] memory actors, address multisig) =
//             _readMerchantControllerActors(Environment.Staging, UniversalChain.Avalanche);
//         console.log("Multisig: ", multisig);
//         _printActors(actors, "");
//     }

//     function test_readMerchantControllerActors_staging_polygon() public {
//         (Actor[] memory actors, address multisig) =
//             _readMerchantControllerActors(Environment.Staging, UniversalChain.Polygon);
//         console.log("Multisig: ", multisig);
//         _printActors(actors, "");
//     }

//     // =================== Development ========================
//     function test_readMerchantControllerActors_development_arbitrum() public {
//         (Actor[] memory actors, address multisig) =
//             _readMerchantControllerActors(Environment.Development, UniversalChain.Arbitrum);
//         console.log("Multisig: ", multisig);
//         _printActors(actors, "");
//     }

//     function test_readMerchantControllerActors_development_base() public {
//         (Actor[] memory actors, address multisig) =
//             _readMerchantControllerActors(Environment.Development, UniversalChain.Base);
//         console.log("Multisig: ", multisig);
//         _printActors(actors, "");
//     }

//     function test_readMerchantControllerActors_development_avalanche() public {
//         (Actor[] memory actors, address multisig) =
//             _readMerchantControllerActors(Environment.Development, UniversalChain.Avalanche);
//         console.log("Multisig: ", multisig);
//         _printActors(actors, "");
//     }

//     function test_readMerchantControllerActors_development_polygon() public {
//         (Actor[] memory actors, address multisig) =
//             _readMerchantControllerActors(Environment.Development, UniversalChain.Polygon);
//         console.log("Multisig: ", multisig);
//         _printActors(actors, "");
//     }

//     // =================== Read Merchants =======================
//     // =================== Production ========================
//     function test_readMerchants_production_arbitrum() public {
//         Merchant[] memory merchants = _readMerchants(Environment.Production, UniversalChain.Arbitrum);
//         _printMerchants(merchants);
//     }

//     function test_readMerchants_production_base() public {
//         Merchant[] memory merchants = _readMerchants(Environment.Production, UniversalChain.Base);
//         _printMerchants(merchants);
//     }

//     function test_readMerchants_production_avalanche() public {
//         Merchant[] memory merchants = _readMerchants(Environment.Production, UniversalChain.Avalanche);
//         _printMerchants(merchants);
//     }

//     function test_readMerchants_production_polygon() public {
//         Merchant[] memory merchants = _readMerchants(Environment.Production, UniversalChain.Polygon);
//         _printMerchants(merchants);
//     }

//     // =================== Staging ========================
//     function test_readMerchants_staging_arbitrum() public {
//         Merchant[] memory merchants = _readMerchants(Environment.Staging, UniversalChain.Arbitrum);
//         _printMerchants(merchants);
//     }

//     function test_readMerchants_staging_base() public {
//         Merchant[] memory merchants = _readMerchants(Environment.Staging, UniversalChain.Base);
//         _printMerchants(merchants);
//     }

//     function test_readMerchants_staging_avalanche() public {
//         Merchant[] memory merchants = _readMerchants(Environment.Staging, UniversalChain.Avalanche);
//         _printMerchants(merchants);
//     }

//     function test_readMerchants_staging_polygon() public {
//         Merchant[] memory merchants = _readMerchants(Environment.Staging, UniversalChain.Polygon);
//         _printMerchants(merchants);
//     }

//     // // =================== Development ========================
//     function test_readMerchants_development_arbitrum() public {
//         Merchant[] memory merchants = _readMerchants(Environment.Development, UniversalChain.Arbitrum);
//         _printMerchants(merchants);
//     }

//     function test_readMerchants_development_base() public {
//         Merchant[] memory merchants = _readMerchants(Environment.Development, UniversalChain.Base);
//         _printMerchants(merchants);
//     }

//     function test_readMerchants_development_avalanche() public {
//         Merchant[] memory merchants = _readMerchants(Environment.Development, UniversalChain.Avalanche);
//         _printMerchants(merchants);
//     }

//     function test_readMerchants_development_polygon() public {
//         Merchant[] memory merchants = _readMerchants(Environment.Development, UniversalChain.Polygon);
//         _printMerchants(merchants);
//     }
// }
