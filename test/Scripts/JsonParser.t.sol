import {Test, console} from "forge-std/Test.sol";
import {JsonParser} from "script/base/JsonParser.sol";
import "script/base/Types.sol";

contract JsonParserTest is Test, JsonParser {
    using TypesLibrary for UniversalChain;

    // =================== Read Universal Contracts ===================
    // ========================= Production ==========================
    function test_readUniversalContracts_production() public view {
        UniversalContracts memory contracts = _readUniversalContracts(Environment.Production);
        _printUniversalContracts(contracts);
    }

    // ======================== Staging ========================
    function test_readUniversalContracts_staging() public view {
        UniversalContracts memory contracts = _readUniversalContracts(Environment.Staging);
        _printUniversalContracts(contracts);
    }

    // ========================= Development ==========================
    function test_readUniversalContracts_development() public view {
        UniversalContracts memory contracts = _readUniversalContracts(Environment.Development);
        _printUniversalContracts(contracts);
    }

    // =================== Read External Contracts ===================
    // ========================= Production ==========================
    function test_readExternalContracts_production_ethereum() public view {
        ExternalContracts memory contracts = _readExternalContracts(Environment.Production, UniversalChain.Ethereum);
        _printExternalContracts(contracts);
    }

    function test_readExternalContracts_production_arbitrum() public view {
        ExternalContracts memory contracts = _readExternalContracts(Environment.Production, UniversalChain.Arbitrum);
        _printExternalContracts(contracts);
    }

    function test_readExternalContracts_production_base() public view {
        ExternalContracts memory contracts = _readExternalContracts(Environment.Production, UniversalChain.Base);
        _printExternalContracts(contracts);
    }

    function test_readExternalContracts_production_avalanche() public view {
        ExternalContracts memory contracts = _readExternalContracts(Environment.Production, UniversalChain.Avalanche);
        _printExternalContracts(contracts);
    }

    function test_readExternalContracts_production_polygon() public view {
        ExternalContracts memory contracts = _readExternalContracts(Environment.Production, UniversalChain.Polygon);
        _printExternalContracts(contracts);
    }

    // ======================== Staging ========================
    function test_readExternalContracts_staging_ethereum() public view {
        ExternalContracts memory contracts = _readExternalContracts(Environment.Staging, UniversalChain.Ethereum);
        _printExternalContracts(contracts);
    }

    function test_readExternalContracts_staging_arbitrum() public view {
        ExternalContracts memory contracts = _readExternalContracts(Environment.Staging, UniversalChain.Arbitrum);
        _printExternalContracts(contracts);
    }

    function test_readExternalContracts_staging_base() public view {
        ExternalContracts memory contracts = _readExternalContracts(Environment.Staging, UniversalChain.Base);
        _printExternalContracts(contracts);
    }

    function test_readExternalContracts_staging_avalanche() public view {
        ExternalContracts memory contracts = _readExternalContracts(Environment.Staging, UniversalChain.Avalanche);
        _printExternalContracts(contracts);
    }

    function test_readExternalContracts_staging_polygon() public view {
        ExternalContracts memory contracts = _readExternalContracts(Environment.Staging, UniversalChain.Polygon);
        _printExternalContracts(contracts);
    }

    // =================== Read USDC Contracts =======================
    // ======================== Production ==========================
    function test_readUsdcs_production() public view {
        UniversalChain[] memory chains = new UniversalChain[](5);
        chains[0] = UniversalChain.Ethereum;
        chains[1] = UniversalChain.Arbitrum;
        chains[2] = UniversalChain.Base;
        chains[3] = UniversalChain.Avalanche;
        chains[4] = UniversalChain.Polygon;


        address[] memory usdcs = _readUsdcs(Environment.Production, chains);
        _printUsdcs(chains, usdcs);
    }

    // ======================== Staging ==========================
    function test_readUsdcs_staging() public view {
        UniversalChain[] memory chains = new UniversalChain[](5);
        chains[0] = UniversalChain.Ethereum;
        chains[1] = UniversalChain.Arbitrum;
        chains[2] = UniversalChain.Base;
        chains[3] = UniversalChain.Avalanche;
        chains[4] = UniversalChain.Polygon;


        address[] memory usdcs = _readUsdcs(Environment.Staging, chains);
        _printUsdcs(chains, usdcs);
    }

    // =================== Read Assets =======================
    // =================== Production ========================
    function test_readAssets_production_arbitrum() public {
        Asset[] memory assets = _readAssets(Environment.Production, UniversalChain.Arbitrum);
        _printAssets(assets);
    }

    function test_readAssets_production_base() public {
        Asset[] memory assets = _readAssets(Environment.Production, UniversalChain.Base);
        _printAssets(assets);
    }

    function test_readAssets_production_avalanche() public {
        Asset[] memory assets = _readAssets(Environment.Production, UniversalChain.Avalanche);
        _printAssets(assets);
    }

    function test_readAssets_production_polygon() public {
        Asset[] memory assets = _readAssets(Environment.Production, UniversalChain.Polygon);
        _printAssets(assets);
    }

    // =================== Staging ========================
    function test_readAssets_staging_arbitrum() public {
        Asset[] memory assets = _readAssets(Environment.Staging, UniversalChain.Arbitrum);
        _printAssets(assets);
    }

    function test_readAssets_staging_base() public {
        Asset[] memory assets = _readAssets(Environment.Staging, UniversalChain.Base);
        _printAssets(assets);
    }

    function test_readAssets_staging_avalanche() public {
        Asset[] memory assets = _readAssets(Environment.Staging, UniversalChain.Avalanche);
        _printAssets(assets);
    }

    function test_readAssets_staging_polygon() public {
        Asset[] memory assets = _readAssets(Environment.Staging, UniversalChain.Polygon);
        _printAssets(assets);
    }

    // =================== Development ========================
    function test_readAssets_development_arbitrum() public {
        Asset[] memory assets = _readAssets(Environment.Development, UniversalChain.Arbitrum);
        _printAssets(assets);
    }

    function test_readAssets_development_base() public {
        Asset[] memory assets = _readAssets(Environment.Development, UniversalChain.Base);
        _printAssets(assets);
    }

    function test_readAssets_development_avalanche() public {
        Asset[] memory assets = _readAssets(Environment.Development, UniversalChain.Avalanche);
        _printAssets(assets);
    }

    function test_readAssets_development_polygon() public {
        Asset[] memory assets = _readAssets(Environment.Development, UniversalChain.Polygon);
        _printAssets(assets);
    }

    // ========== Read Merchant Controller Actors ============
    // =================== Production ========================
    function test_readMerchantControllerActors_production_arbitrum() public {
        Actor[] memory actors = _readMerchantControllerActors(Environment.Production, UniversalChain.Arbitrum);
        _printActors(actors, "");
    }

    function test_readMerchantControllerActors_production_base() public {
        Actor[] memory actors = _readMerchantControllerActors(Environment.Production, UniversalChain.Base);
        _printActors(actors, "");
    }

    function test_readMerchantControllerActors_production_avalanche() public {
        Actor[] memory actors = _readMerchantControllerActors(Environment.Production, UniversalChain.Avalanche);
        _printActors(actors, "");
    }

    function test_readMerchantControllerActors_production_polygon() public {
        Actor[] memory actors = _readMerchantControllerActors(Environment.Production, UniversalChain.Polygon);
        _printActors(actors, "");
    }

    // =================== Staging ========================
    function test_readMerchantControllerActors_staging_arbitrum() public {
        Actor[] memory actors = _readMerchantControllerActors(Environment.Staging, UniversalChain.Arbitrum);
        _printActors(actors, "");
    }

    function test_readMerchantControllerActors_staging_base() public {
        Actor[] memory actors = _readMerchantControllerActors(Environment.Staging, UniversalChain.Base);
        _printActors(actors, "");
    }

    function test_readMerchantControllerActors_staging_avalanche() public {
        Actor[] memory actors = _readMerchantControllerActors(Environment.Staging, UniversalChain.Avalanche);
        _printActors(actors, "");
    }

    function test_readMerchantControllerActors_staging_polygon() public {
        Actor[] memory actors = _readMerchantControllerActors(Environment.Staging, UniversalChain.Polygon);
        _printActors(actors, "");
    }

    // =================== Development ========================
    function test_readMerchantControllerActors_development_arbitrum() public {
        Actor[] memory actors = _readMerchantControllerActors(Environment.Development, UniversalChain.Arbitrum);
        _printActors(actors, "");
    }

    function test_readMerchantControllerActors_development_base() public {
        Actor[] memory actors = _readMerchantControllerActors(Environment.Development, UniversalChain.Base);
        _printActors(actors, "");
    }

    function test_readMerchantControllerActors_development_avalanche() public {
        Actor[] memory actors = _readMerchantControllerActors(Environment.Development, UniversalChain.Avalanche);
        _printActors(actors, "");
    }

    function test_readMerchantControllerActors_development_polygon() public {
        Actor[] memory actors = _readMerchantControllerActors(Environment.Development, UniversalChain.Polygon);
        _printActors(actors, "");
    }

    // =================== Read Merchants =======================
    // =================== Production ========================
    function test_readMerchants_production_arbitrum() public {
        Merchant[] memory merchants = _readMerchants(Environment.Production, UniversalChain.Arbitrum);
        _printMerchants(merchants);
    }

    function test_readMerchants_production_base() public {
        Merchant[] memory merchants = _readMerchants(Environment.Production, UniversalChain.Base);
        _printMerchants(merchants);
    }

    function test_readMerchants_production_avalanche() public {
        Merchant[] memory merchants = _readMerchants(Environment.Production, UniversalChain.Avalanche);
        _printMerchants(merchants);
    }

    function test_readMerchants_production_polygon() public {
        Merchant[] memory merchants = _readMerchants(Environment.Production, UniversalChain.Polygon);
        _printMerchants(merchants);
    }

    // =================== Staging ========================
    function test_readMerchants_staging_arbitrum() public {
        Merchant[] memory merchants = _readMerchants(Environment.Staging, UniversalChain.Arbitrum);
        _printMerchants(merchants);
    }

    function test_readMerchants_staging_base() public {
        Merchant[] memory merchants = _readMerchants(Environment.Staging, UniversalChain.Base);
        _printMerchants(merchants);
    }

    function test_readMerchants_staging_avalanche() public {
        Merchant[] memory merchants = _readMerchants(Environment.Staging, UniversalChain.Avalanche);
        _printMerchants(merchants);
    }

    function test_readMerchants_staging_polygon() public {
        Merchant[] memory merchants = _readMerchants(Environment.Staging, UniversalChain.Polygon);
        _printMerchants(merchants);
    }

    // // =================== Development ========================
    function test_readMerchants_development_arbitrum() public {
        Merchant[] memory merchants = _readMerchants(Environment.Development, UniversalChain.Arbitrum);
        _printMerchants(merchants);
    }

    function test_readMerchants_development_base() public {
        Merchant[] memory merchants = _readMerchants(Environment.Development, UniversalChain.Base);
        _printMerchants(merchants);
    }

    function test_readMerchants_development_avalanche() public {
        Merchant[] memory merchants = _readMerchants(Environment.Development, UniversalChain.Avalanche);
        _printMerchants(merchants);
    }

    function test_readMerchants_development_polygon() public {
        Merchant[] memory merchants = _readMerchants(Environment.Development, UniversalChain.Polygon);
        _printMerchants(merchants);
    }

    // ======================== UTILS ==========================
    function _printUniversalContracts(UniversalContracts memory contracts) public view {
        console.log("Factory: ", contracts.factory);
        console.log("Beacon: ", contracts.beacon);
        console.log("Reactor: ", contracts.reactor);
        console.log("Quoter: ", contracts.quoter);
        console.log("Oracle: ", contracts.oracle);
        console.log("Merchant Controller: ", contracts.merchantController);
    }

    function _printExternalContracts(ExternalContracts memory contracts) public view {
        console.log("USDC: ", contracts.usdc);
        console.log("Socket: ", contracts.socket);
        console.log("Sequencer Up Time Feed: ", contracts.sequencerUpTimeFeed);
    }

    function _printUsdcs(UniversalChain[] memory chains, address[] memory usdcs) public view {
        assertEq(chains.length, usdcs.length, "Chains and USDcs length mismatch");

        for (uint256 i = 0; i < usdcs.length; i++) {
            console.log("%s USDC: %s", chains[i].toString(), usdcs[i]);
        }
    }

    function _printAssets(Asset[] memory assets) public view {
        for (uint256 i = 0; i < assets.length; i++) {
            console.log("- %s", assets[i].name);
            console.log("  - Symbol: %s", assets[i].symbol);
            console.log("  - Address: %s", assets[i].assetAddr);
            console.log("  - Feed Type: %s", assets[i].feedType == FeedType.Chainlink ? "Chainlink" : "Manual");
            console.log("  - Feed Data: %s", vm.toString(assets[i].feed));
        }
    }

    function _printActors(Actor[] memory actors, string memory padding) public view {
        for (uint256 i = 0; i < actors.length; i++) {
            console.log("%s- %s", padding, actors[i].name);
            console.log("%s  - Account: %s", padding, actors[i].account);
            console.log("%s  - Roles:", padding);
            for (uint256 j = 0; j < actors[i].roles.length; j++) {
                console.log("%s    - %s (%s)", padding, vm.toString(actors[i].roles[j]), TypesLibrary.roleToString(actors[i].roles[j]));
            }
            console.log("%s  - Limit: %s", padding, actors[i].limit);
        }
    }

    function _printMerchants(Merchant[] memory merchants) public view {
        for (uint256 i = 0; i < merchants.length; i++) {
            console.log("- %s", merchants[i].name);
            console.log("  - Merchant Type: %s", merchants[i].merchantType == MerchantType.L1 ? "L1" : "L2");
            console.log("  - Merchant Address: %s", merchants[i].merchantAddr);
            console.log("  - CB Address: %s", merchants[i].cbAddr);
            console.log("  - Limit: %s", merchants[i].limit);
            console.log("  - Actors:");
            _printActors(merchants[i].actors, "    ");
        }
    }
}
