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
            console.log("- %s -", assets[i].name);
            console.log("  - Symbol: %s", assets[i].symbol);
            console.log("  - Address: %s", assets[i].assetAddr);
            console.log("  - Feed Type: %s", assets[i].feedType == FeedType.Chainlink ? "Chainlink" : "Manual");
            console.log("  - Feed Data: %s", vm.toString(assets[i].feed));
        }
    }
}
