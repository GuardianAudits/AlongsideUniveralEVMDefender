// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.0;

import {Script, console2, stdJson} from "forge-std/Script.sol";
import {Test} from "forge-std/Test.sol";

import {ERC1967Proxy} from "openzeppelin-contracts/proxy/ERC1967/ERC1967Proxy.sol";

import {UniversalOracle, FeedType} from "src/oracle/UniversalOracle.sol";
import {MerchantL2} from "src/Merchant/MerchantL2.sol";
import {MerchantController} from "src/WrappedAssets/MerchantController.sol";
import {WrapFactoryV2} from "src/WrappedAssets/WrapFactoryV2.sol";
import {WrappedAssetV2} from "src/WrappedAssets/WrappedAssetV2.sol";
import {UpgradeableBeacon} from "openzeppelin-contracts/proxy/beacon/UpgradeableBeacon.sol";

import {IPermit2} from "permit2/src/interfaces/IPermit2.sol";
import {ExclusiveDutchOrderReactor} from "UniswapX/src/reactors/ExclusiveDutchOrderReactor.sol";
import {OrderQuoter} from "UniswapX/src/lens/OrderQuoter.sol";

import {UpgradeableBeacon} from "openzeppelin-contracts/proxy/beacon/UpgradeableBeacon.sol";

contract BaseScriptV2 is Script, Test {
    using stdJson for string;

    struct Asset {
        string name;
        string symbol;
        address proxyAddr;
        FeedType feedType;
        bytes31 feed;
    }

    string private constant JSON_FILE_PATH = "./script/UniversalV2.json";
    address internal constant PERMIT2 = 0x000000000022D473030F116dDEE9F6B43aC78BA3;

    address[] public actors;
    mapping(address => bytes32[]) public roles;
    mapping(address => uint256) public limits;
    mapping(uint256 => address) public usdc;

    Asset[] public assets;
    uint256[] public supportedChains;

    bytes32 internal deploySalt;
    address public multisig;

    address public socketGateway;
    address public sequencerUptimeFeed;

    UniversalOracle public oracle;
    MerchantController public merchantController;
    WrapFactoryV2 public factory;
    UpgradeableBeacon public beacon;
    ExclusiveDutchOrderReactor public reactor;
    OrderQuoter public quoter;

    modifier usingEnvironment(string memory environment, uint256 chain) {
        assertEq(
            keccak256(abi.encodePacked(environment)),
            keccak256(abi.encodePacked(vm.envString("ENVIRONMENT"))),
            "Wrong deployment for environment file."
        );
        loadEnv(environment, chain);
        _;
        _cleanEnv();
    }

    function getNumActors() external view returns (uint256) {
        return actors.length;
    }

    function getNumRoles(address actor) external view returns (uint256) {
        return roles[actor].length;
    }

    function loadEnv(string memory environment, uint256 chain) public {
        if (bytes(environment).length == 0) {
            environment = vm.envString("ENVIRONMENT");
        }

        if (chain == 0) {
            chain = vm.envUint("CHAIN");
        }

        deploySalt = keccak256(abi.encodePacked(vm.envString("DEPLOY_SALT")));

        _loadRpc(chain);
        _loadChains(environment);
        _loadContracts(environment, chain);
        _loadAssets(environment);
        _loadActors(environment, chain);
    }

    function _loadRpc(uint256 chain) internal {
        if (chain == 42161 || chain == 421614 || chain == 4216142) {
            vm.createSelectFork(vm.rpcUrl("arbitrum"));
        } else if (chain == 8453 || chain == 84532 || chain == 845321) {
            vm.createSelectFork(vm.rpcUrl("base"));
        } else if (chain == 43114 || chain == 43113 || chain == 431133) {
            vm.createSelectFork(vm.rpcUrl("avalanche"));
        } else if (chain == 137 || chain == 80002 || chain == 800011) {
            vm.createSelectFork(vm.rpcUrl("polygon"));
        } else {
            revert("Chain not supported");
        }
    }

    function _loadContracts(string memory environment, uint256 chain) internal {
        string memory json = vm.readFile(JSON_FILE_PATH);
        string memory key = string(abi.encodePacked(".", environment));
        string memory contractsKey = string(abi.encodePacked(key, ".contracts."));

        factory = WrapFactoryV2(json.readAddress(string(abi.encodePacked(contractsKey, "factory"))));
        beacon = UpgradeableBeacon(json.readAddress(string(abi.encodePacked(contractsKey, "beacon"))));
        reactor = ExclusiveDutchOrderReactor(payable(json.readAddress(string(abi.encodePacked(contractsKey, "reactor")))));
        quoter = OrderQuoter(json.readAddress(string(abi.encodePacked(contractsKey, "quoter"))));
        socketGateway = json.readAddress(string(abi.encodePacked(contractsKey, "socket")));

        sequencerUptimeFeed = json.readAddress(string(abi.encodePacked(key, ".", vm.toString(chain), ".contracts.sequencer_uptime_feed")));

        uint256 length = supportedChains.length;
        for (uint256 i; i < length; ++i) {
            usdc[supportedChains[i]] = json.readAddress(string(abi.encodePacked(key, ".", vm.toString(supportedChains[i]), ".contracts.usdc")));
        }
    }

    function _loadAssets(string memory environment) internal {
        string memory json = vm.readFile(JSON_FILE_PATH);

        for (uint256 i; true;) {
            string memory key = string(abi.encodePacked(".", environment, ".assets[", vm.toString(i), "]"));
            if (!vm.keyExistsJson(json, key)) break;

            Asset memory asset;
            asset.name = json.readString(string(abi.encodePacked(key, ".name")));
            asset.symbol = json.readString(string(abi.encodePacked(key, ".symbol")));
            asset.proxyAddr = json.readAddress(string(abi.encodePacked(key, ".address")));

            {
                string memory oracleKey = string(abi.encodePacked(key, ".oracle"));
                if (keccak256(abi.encodePacked(json.readString(oracleKey))) == keccak256(abi.encodePacked("manual"))) {
                    asset.feedType = FeedType.Manual;
                    asset.feed = bytes31(uint248(uint256(json.readUint(string(abi.encodePacked(key, ".feed"))))));
                } else if (
                    keccak256(abi.encodePacked(json.readString(oracleKey))) == keccak256(abi.encodePacked("chainlink"))
                ) {
                    asset.feedType = FeedType.Chainlink;
                    asset.feed = bytes31(bytes20(json.readAddress(string(abi.encodePacked(key, ".feed")))));
                }
            }

            assets.push(asset);

            unchecked {
                ++i;
            }
        }
    }

    function _loadActors(string memory environment, uint256 chain) internal {
        string memory json = vm.readFile(JSON_FILE_PATH);

        for (uint256 i; true; ++i) {
            string memory key =
                string(abi.encodePacked(".", environment, ".", vm.toString(chain), ".actors[", vm.toString(i), "]"));
            if (!vm.keyExistsJson(json, key)) break;

            address actor = json.readAddress(string(abi.encodePacked(key, ".address")));
            bytes32 role = json.readBytes32(string(abi.encodePacked(key, ".role")));

            if (role == 0x0000000000000000000000000000000000000000000000000000000000000000) {
                multisig = actor;
                continue;
            }

            if (roles[actor].length == 0) {
                actors.push(actor);
            }

            roles[actor].push(role);

            key = string(abi.encodePacked(key, ".limit"));
            if (vm.keyExistsJson(json, key)) {
                uint256 actorLimit = json.readUint(key);
                limits[actor] = actorLimit;
            }
        }

        console2.log("Multisig: ", multisig);
    }

    function _loadChains(string memory environment) internal {
        string memory json = vm.readFile(JSON_FILE_PATH);

        for (uint256 i; true; ++i) {
            string memory key = string(abi.encodePacked(".", environment, ".chains[", vm.toString(i), "]"));
            if (!vm.keyExistsJson(json, key)) break;

            uint256 id = json.readUint(key);
            supportedChains.push(id);
        }
    }

    function _deployOracle(address[] memory _assets, UniversalOracle.Feed[] memory feeds) internal {
        vm.startBroadcast();
        for (uint256 i; i < _assets.length; ++i) {
            console2.log("Asset: ", _assets[i]);
            console2.log("Feed: ", uint8(feeds[i].feedType));
            console2.logBytes32(bytes32(feeds[i].oracleData));
        }
        oracle = new UniversalOracle{salt: deploySalt}(sequencerUptimeFeed, multisig, _assets, feeds);
        vm.stopBroadcast();
    }

    function _deployMerchantL2(
        uint32 route,
        address executor,
        address _usdc,
        uint256[] memory chainIds,
        address[] memory destinations,
        address[] memory usdcs
    ) internal returns (address) {
        vm.startBroadcast();
        MerchantL2 merchantImpl = new MerchantL2{salt: deploySalt}(_usdc, socketGateway, route);

        ERC1967Proxy merchantProxy = new ERC1967Proxy{salt: deploySalt}(
            address(merchantImpl),
            abi.encodeWithSelector(
                merchantImpl.initialize.selector,
                address(merchantController),
                address(reactor),
                multisig,
                executor,
                chainIds,
                destinations,
                usdcs
            )
        );
        vm.stopBroadcast();

        console2.log("Merchant: ", address(merchantProxy));

        return address(merchantProxy);
    }

    function _deployMerchantController(address[] memory deployedAssets, MerchantController.Operator[] memory operators)
        internal
    {
        vm.startBroadcast();
        merchantController =
            new MerchantController{salt: deploySalt}(multisig, address(oracle), operators, deployedAssets);
        vm.stopBroadcast();

        console2.log("Merchant Controller: ", address(merchantController));
    }

    function _deployImplementation() internal returns (address) {
        require(address(merchantController) != address(0), "Merchant controller not deployed");

        vm.broadcast();
        return address(new WrappedAssetV2{salt: deploySalt}(address(merchantController)));
    }

    function _deployBeacon() internal {
        address assetImpl = _deployImplementation();

        vm.broadcast();
        beacon = new UpgradeableBeacon{salt: deploySalt}(assetImpl, multisig);
    }

    function _deployFactory() internal {
        require(address(beacon) != address(0), "Beacon not deployed");

        vm.startBroadcast();
        factory = new WrapFactoryV2{salt: deploySalt}(beacon, multisig);
        vm.stopBroadcast();

        beacon = UpgradeableBeacon(address(factory.beacon()));

        console2.log("Wrap Factory: ", address(factory));
        console2.log("Upgradeable Beacon: ", address(beacon));
    }

    function _deployAsset(Asset storage asset) internal returns (Asset memory _asset) {
        require(address(oracle) != address(0), "Oracle not deployed");
        require(address(merchantController) != address(0), "Merchant Controller not deployed");
        require(address(factory) != address(0), "Zero Address");

        WrapFactoryV2 wrapFactory = WrapFactoryV2(factory);
        address owner = wrapFactory.owner();
        require(owner == msg.sender, "Deployer is not the owner");

        vm.broadcast();
        asset.proxyAddr = wrapFactory.deployBeaconProxy(asset.name, asset.symbol, multisig);

        console2.log(asset.name, "address: ", asset.proxyAddr);

        return asset;
    }

    function _deployAssets() internal returns (Asset[] memory _assets) {
        uint256 length = assets.length;
        _assets = new Asset[](length);

        for (uint256 i; i < length; ++i) {
            _assets[i] = _deployAsset(assets[i]);
        }
    }

    function _setOracleAsset(Asset memory asset) internal {
        require(address(oracle) != address(0), "Oracle not deployed");

        vm.broadcast();
        oracle.setFeed(asset.proxyAddr, asset.feedType, asset.feed);
    }

    function _setOracleAssets(Asset[] memory _assets) internal {
        uint256 length = _assets.length;

        address[] memory assetsAddr = new address[](length);
        UniversalOracle.Feed[] memory feeds = new UniversalOracle.Feed[](length);
        for (uint256 i; i < length; ++i) {
            assetsAddr[i] = _assets[i].proxyAddr;
            feeds[i] = UniversalOracle.Feed(_assets[i].feedType, _assets[i].feed);
        }

        vm.broadcast();
        oracle.setFeeds(assetsAddr, feeds);
    }

    function _setControllerAssetWhitelist(address asset) internal {
        require(!merchantController.assetsWhitelist(asset), "Asset already whitelisted");

        vm.broadcast();
        merchantController.setAssetWhitelist(asset, true);
    }

    function _setControllerAssetsWhitelist(Asset[] memory _assets) internal {
        uint256 length = _assets.length;
        address[] memory assetsAddr = new address[](length);
        for (uint256 i; i < length; ++i) {
            assetsAddr[i] = _assets[i].proxyAddr;
        }

        vm.broadcast();
        merchantController.setAssetsWhitelist(assetsAddr, true);
    }

    function _deployAggregator() internal returns (address reactorAddr, address quoterAddr) {
        vm.startBroadcast();

        reactor = new ExclusiveDutchOrderReactor{salt: deploySalt}(IPermit2(PERMIT2), multisig);
        quoter = new OrderQuoter{salt: deploySalt}();

        vm.stopBroadcast();

        reactorAddr = address(reactor);
        quoterAddr = address(quoter);

        console2.log("Reactor: ", reactorAddr);
        console2.log("Quoter: ", quoterAddr);
    }

    function _getFeeds() internal view returns (address[] memory _assets, UniversalOracle.Feed[] memory feeds) {
        uint256 length = assets.length;
        _assets = new address[](length);
        feeds = new UniversalOracle.Feed[](length);
        for (uint256 i; i < length; ++i) {
            _assets[i] = assets[i].proxyAddr;
            feeds[i] = UniversalOracle.Feed(assets[i].feedType, assets[i].feed);
        }
    }

    function _getOperators() internal view returns (MerchantController.Operator[] memory operators) {
        uint256 length = actors.length;
        for (uint256 i; i < actors.length; ++i) {
            length += roles[actors[i]].length - 1;
        }

        uint256 index;
        operators = new MerchantController.Operator[](length);
        for (uint256 i; i < actors.length; ++i) {
            for (uint256 j; j < roles[actors[i]].length; ++j) {
                console2.log("Actor: ", actors[i]);
                console2.logBytes32(roles[actors[i]][j]);
                console2.log("Limit: ", limits[actors[i]]);
                operators[index] = MerchantController.Operator(roles[actors[i]][j], actors[i], limits[actors[i]]);
                index++;
            }
        }
    }

    function _getChains() internal view returns (uint256[] memory chainsWhitelist) {
        uint256 length = supportedChains.length;
        chainsWhitelist = new uint256[](length);
        for (uint256 i; i < length; ++i) {
            chainsWhitelist[i] = supportedChains[i];
        }
    }

    function _cleanEnv() internal {
        for (uint256 i; i < actors.length; ++i) {
            delete roles[actors[i]];
        }

        delete assets;
        delete actors;
        delete supportedChains;
    }

    /*
        - ASSERTIONS -
    */
    function _assertAll(
        address knownMerchant,
        address knownWitness,
        address knownAdmin,
        address[] memory knownOperators,
        uint256[] memory knownLimits
    ) internal view {
        _assertOwnership();
        _assertOracle();
        _assertRoles();
        _assertLimits();
        _manuallyAssertRoles(knownMerchant, knownWitness, knownAdmin);
        _manuallyAssertLimits(knownOperators, knownLimits);
    }

    function _assertOwnership() internal view {
        assertTrue(oracle.pendingOwner() == multisig || oracle.owner() == multisig, "Oracle ownership");
        assertTrue(factory.pendingOwner() == multisig || factory.owner() == multisig, "Factory ownership");
        assertTrue(merchantController.hasRole(bytes32(0), multisig), "Merchant Controller ownership");
        assertEq(beacon.owner(), multisig, "Beacon ownership");
    }

    function _assertOracle() internal view {
        for (uint256 i; i < assets.length; ++i) {
            (uint8 feedType, bytes31 oracleData) = oracle.getFeed(assets[i].proxyAddr);
            assertEq(feedType, uint8(assets[i].feedType), "Oracle feed type");
            assertTrue(oracleData == assets[i].feed, "Oracle feed data");
            assertNotEq(oracle.getLatestPrice(assets[i].proxyAddr), 0, "Oracle feed price is zero");
        }
    }

    function _assertRoles() internal view {
        for (uint256 i; i < actors.length; ++i) {
            address actor = actors[i];
            for (uint256 j; j < roles[actor].length; ++j) {
                bytes32 role = roles[actor][j];
                assertTrue(merchantController.hasRole(role, actor), "Missing role");
            }
        }
    }

    function _assertLimits() internal view {
        for (uint256 i; i < actors.length; ++i) {
            address actor = actors[i];
            assertEq(merchantController.mintLimit(actor), limits[actor], "Wrong mint limit");
        }
    }

    /*
        - MANUAL ASSERTIONS: VALUES MUST BE PROVIDED BY PARENT SCRIPT -
    */

    function _manuallyAssertRoles(address knownMerchant, address knownWitness, address knownAdmin) internal view {
        assertEq(beacon.owner(), knownAdmin, "Beacon ownership");
        assertTrue(factory.owner() == knownAdmin || factory.pendingOwner() == knownAdmin, "Factory ownership");

        for (uint256 i; i < assets.length; ++i) {
            assertTrue(
                merchantController.hasRole(merchantController.MINTER_ROLE(), knownMerchant), "Missing minter role"
            );
            assertTrue(
                merchantController.hasRole(merchantController.BURNER_ROLE(), knownMerchant), "Missing burner role"
            );
            assertTrue(
                merchantController.hasRole(merchantController.WITNESS_ROLE(), knownWitness), "Missing witness role"
            );
            assertTrue(
                merchantController.hasRole(bytes32(0), knownAdmin), "Missing multisig role"
            );
        }
    }

    function _manuallyAssertLimits(address[] memory knownOperators, uint256[] memory knownLimits) internal view {
        uint256 length = knownOperators.length;
        require(length == knownLimits.length, "Length mismatch");

        for (uint256 i; i < length; ++i) {
            address operator = knownOperators[i];
            uint256 limit = knownLimits[i];
            assertEq(merchantController.mintLimit(operator), limit, "Wrong mint limit");
        }
    }
}
