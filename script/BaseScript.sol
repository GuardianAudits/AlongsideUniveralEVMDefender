// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.0;

import {Script, console2, stdJson} from "forge-std/Script.sol";
import {Test} from "forge-std/Test.sol";

import {WrapFactory} from "src/WrappedAssets/WrapFactory.sol";
import {WrappedAsset} from "src/WrappedAssets/WrappedAsset.sol";
import {UpgradeableBeacon} from "openzeppelin-contracts/proxy/beacon/UpgradeableBeacon.sol";

import {IPermit2} from "permit2/src/interfaces/IPermit2.sol";
import {ExclusiveDutchOrderReactor} from "UniswapX/src/reactors/ExclusiveDutchOrderReactor.sol";
import {OrderQuoter} from "UniswapX/src/lens/OrderQuoter.sol";

import {UpgradeableBeacon} from "openzeppelin-contracts/proxy/beacon/UpgradeableBeacon.sol";

abstract contract BaseScript is Script, Test {
    using stdJson for string;

    struct Asset {
        string name;
        string symbol;
        address development;
        address staging;
        address production;
    }

    struct SymbolLimit {
        string symbol;
        uint256 limit;
    }

    string private constant JSON_FILE_PATH = "./script/Universal.json";

    address internal constant PERMIT2 = 0x000000000022D473030F116dDEE9F6B43aC78BA3;

    address[] public actors;
    mapping(address => bytes32[]) public roles;
    mapping(address => mapping(bytes32 => uint256)) public limits;

    Asset[] public assets;
    uint256[] public supportedChains;

    bytes32 internal deploySalt;
    uint256 public deployerKey;

    address public multisig;

    WrapFactory public factory;
    UpgradeableBeacon public beacon;
    ExclusiveDutchOrderReactor public reactor;
    OrderQuoter public quoter;

    function _loadEnv(string memory environment, uint256 chain) internal {
        _cleanEnv();

        assertEq(
            keccak256(abi.encodePacked(environment)),
            keccak256(abi.encodePacked(vm.envString("ENVIRONMENT"))),
            "Wrong deployment for environment file."
        );

        if (chain == 0) {
            chain = vm.envUint("CHAIN");
        }

        deploySalt = keccak256(abi.encodePacked(vm.envString("DEPLOY_SALT")));
        deployerKey = vm.envUint("DEPLOYER_KEY");

        _loadAssets();
        _loadActors(environment);
        _loadChains(environment, chain);
        _loadContracts(environment);
    }

    function _loadAssets() internal {
        string memory json = vm.readFile(JSON_FILE_PATH);

        for (uint256 i; true;) {
            string memory key = string(abi.encodePacked(".assets[", vm.toString(i), "]"));
            bytes memory assetDetails = json.parseRaw(key);
            if (assetDetails.length == 0) break;

            Asset memory asset = Asset({
                name: json.readString(string(abi.encodePacked(key, ".name"))),
                symbol: json.readString(string(abi.encodePacked(key, ".symbol"))),
                development: json.readAddress(string(abi.encodePacked(key, ".development_address"))),
                staging: json.readAddress(string(abi.encodePacked(key, ".staging_address"))),
                production: json.readAddress(string(abi.encodePacked(key, ".production_address")))
            });

            assets.push(asset);

            unchecked {
                ++i;
            }
        }
    }

    function _loadActors(string memory environment) internal {
        string memory json = vm.readFile(JSON_FILE_PATH);

        for (uint256 i; true; ++i) {
            string memory key = string(abi.encodePacked(".actors[", vm.toString(i), "]"));
            bytes memory actorRaw = json.parseRaw(key);
            if (actorRaw.length == 0) break;

            address actor = json.readAddress(string(abi.encodePacked(key, ".", environment, ".address")));
            bytes32 role = json.readBytes32(string(abi.encodePacked(key, ".role")));

            if (role == 0x0000000000000000000000000000000000000000000000000000000000000000) {
                console2.log("Multisig: ", actor);
                multisig = actor;
                continue;
            }

            if (roles[actor].length == 0) {
                actors.push(actor);
            }

            roles[actor].push(role);

            bytes memory limitsDetails = json.parseRaw(string(abi.encodePacked(key, ".", environment, ".limits")));
            if (limitsDetails.length != 0) {
                for (uint256 j; j < assets.length; ++j) {
                    uint256 limit =
                        json.readUint(string(abi.encodePacked(key, ".", environment, ".limits.", assets[j].symbol)));
                    if (limit != 0) {
                        limits[actor][keccak256(abi.encodePacked(assets[j].symbol))] = limit;
                    }
                }
            }
        }
    }

    function _loadContracts(string memory environment) internal {
        string memory json = vm.readFile(JSON_FILE_PATH);
        string memory key = string(abi.encodePacked(".contracts."));

        factory = WrapFactory(json.readAddress(string(abi.encodePacked(key, ".factory.", environment, ".address"))));
        beacon = UpgradeableBeacon(json.readAddress(string(abi.encodePacked(key, ".beacon.", environment, ".address"))));
        reactor = ExclusiveDutchOrderReactor(
            payable(json.readAddress(string(abi.encodePacked(key, ".reactor.", environment, ".address"))))
        );
        quoter = OrderQuoter(json.readAddress(string(abi.encodePacked(key, ".quoter.", environment, ".address"))));
    }

    function _loadChains(string memory env) internal {
        _loadChains(env, 0);
    }

    function _loadChains(string memory env, uint256 chain) internal {
        string memory json = vm.readFile(JSON_FILE_PATH);

        for (uint256 i; true; ++i) {
            string memory key = string(abi.encodePacked(".chains[", vm.toString(i), "]"));
            bytes memory chainDetails = json.parseRaw(key);
            if (chainDetails.length == 0) break;

            uint256 id = json.readUint(string(abi.encodePacked(key, ".", env, "_id")));

            supportedChains.push(id);

            if (chain == 42161 || chain == 421614 || chain == 4216142) {
                string memory rpc = vm.envString("RPC_ARBITRUM");
                vm.createSelectFork(rpc);
            } else if (chain == 8453 || chain == 84532 || chain == 845321) {
                string memory rpc = vm.envString("RPC_BASE");
                vm.createSelectFork(rpc);
            } else if (chain == 43114 || chain == 43113 || chain == 431133) {
                string memory rpc = vm.envString("RPC_AVALANCHE");
                vm.createSelectFork(rpc);
            } else if (chain == 137 || chain == 80002 || chain == 800011) {
                string memory rpc = vm.envString("RPC_POLYGON");
                vm.createSelectFork(rpc);
            }
        }
    }

    function _deployFactory() internal {
        vm.startBroadcast(deployerKey);

        WrappedAsset implementation = new WrappedAsset{salt: deploySalt}();
        factory = new WrapFactory{salt: deploySalt}(address(implementation), vm.addr(deployerKey));

        vm.stopBroadcast();

        beacon = UpgradeableBeacon(address(factory.beacon()));

        console2.log("Wrap Factory: ", address(factory));
        console2.log("Upgradeable Beacon: ", address(beacon));
    }

    function _deployAsset(
        string memory name,
        string memory symbol,
        WrappedAsset.Operator[] memory operators,
        uint256[] memory chainsWhitelist
    ) internal returns (address asset) {
        require(address(factory) != address(0), "Zero Address");

        WrapFactory wrapFactory = WrapFactory(factory);

        address owner = wrapFactory.owner();

        assertEq(owner, vm.addr(deployerKey), "Deployer is not the owner");

        vm.broadcast(deployerKey);
        asset = wrapFactory.deployBeaconProxy(name, symbol, multisig, operators, chainsWhitelist);

        console2.log(name, "address: ", asset);

        return asset;
    }

    function _deployWrappedAssets() internal returns (address[] memory assetsAddr) {
        _deployFactory();

        uint256[] memory chainsWhitelist = _getChains();

        bytes32 envHash = keccak256(abi.encodePacked(vm.envString("ENVIRONMENT")));

        console2.log("Assets: ", assets.length);
        assetsAddr = new address[](assets.length);
        for (uint256 i; i < assets.length; ++i) {
            WrappedAsset.Operator[] memory operators = _getOperators(assets[i].symbol);
            address asset = _deployAsset(assets[i].name, assets[i].symbol, operators, chainsWhitelist);
            assetsAddr[i] = asset;

            if (envHash == keccak256(abi.encodePacked("development"))) {
                assets[i].development = asset;
            } else if (envHash == keccak256(abi.encodePacked("staging"))) {
                assets[i].staging = asset;
            } else if (envHash == keccak256(abi.encodePacked("production"))) {
                assets[i].production = asset;
            }
        }

        vm.startBroadcast(deployerKey);
        beacon.transferOwnership(multisig);
        factory.transferOwnership(multisig);
        vm.stopBroadcast();
    }

    function _deployAggregator() internal returns (address reactorAddr, address quoterAddr) {
        vm.startBroadcast(deployerKey);

        reactor = new ExclusiveDutchOrderReactor{salt: deploySalt}(IPermit2(PERMIT2), multisig);
        quoter = new OrderQuoter{salt: deploySalt}();

        vm.stopBroadcast();

        reactorAddr = address(reactor);
        quoterAddr = address(quoter);

        console2.log("Reactor: ", reactorAddr);
        console2.log("Quoter: ", quoterAddr);
    }

    function _getOperators(string memory symbol) internal view returns (WrappedAsset.Operator[] memory operators) {
        uint256 length = actors.length;
        for (uint256 i; i < actors.length; ++i) {
            length += roles[actors[i]].length - 1;
        }

        uint256 index;
        operators = new WrappedAsset.Operator[](length);
        for (uint256 i; i < actors.length; ++i) {
            for (uint256 j; j < roles[actors[i]].length; ++j) {
                operators[index] = WrappedAsset.Operator(
                    roles[actors[i]][j], actors[i], limits[actors[i]][keccak256(abi.encodePacked(symbol))]
                );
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
        uint256 currentChain,
        address knownMerchant,
        address knownWitness,
        address knownAdmin,
        uint256[] memory knownChains,
        SymbolLimit[] memory symbolLimits
    ) internal view {
        _assertOwnership();
        _assertRoles();
        _assertLimits();
        _assertWhitelistedChains();
        _manuallyAssertRoles(knownMerchant, knownWitness, knownAdmin);
        _manuallyAssertChains(knownChains, currentChain);
        _manuallyAssertLimits(knownMerchant, knownWitness, symbolLimits);
    }

    function _getAssetByEnvHash(uint256 index) internal view returns (WrappedAsset) {
        bytes32 envHash = keccak256(abi.encodePacked(vm.envString("ENVIRONMENT")));
        if (envHash == keccak256(abi.encodePacked("development"))) {
            return WrappedAsset(assets[index].development);
        } else if (envHash == keccak256(abi.encodePacked("staging"))) {
            return WrappedAsset(assets[index].staging);
        } else if (envHash == keccak256(abi.encodePacked("production"))) {
            return WrappedAsset(assets[index].production);
        }
        revert("Unknown environment");
    }

    function _assertOwnership() internal view {
        assertTrue(factory.pendingOwner() == multisig || factory.owner() == multisig, "Factory ownership");
        assertEq(beacon.owner(), multisig, "Beacon ownership");
    }

    function _assertRoles() internal view {
        for (uint256 i; i < assets.length; ++i) {
            WrappedAsset asset = _getAssetByEnvHash(i);
            _assertRoles(address(asset));
        }
    }

    function _assertRoles(address _asset) internal view {
        WrappedAsset asset = WrappedAsset(_asset);
        for (uint256 i; i < actors.length; ++i) {
            address actor = actors[i];
            for (uint256 j; j < roles[actor].length; ++j) {
                bytes32 role = roles[actor][j];
                assertTrue(asset.hasRole(role, actor), "Missing role");
            }
        }
    }

    function _assertLimits() internal view {
        for (uint256 i; i < assets.length; ++i) {
            WrappedAsset asset = _getAssetByEnvHash(i);
            _assertLimits(address(asset));
        }
    }

    function _assertLimits(address _asset) internal view {
        WrappedAsset asset = WrappedAsset(_asset);
        for (uint256 i; i < actors.length; ++i) {
            address actor = actors[i];
            for (uint256 j; j < roles[actor].length; ++j) {
                bytes32 role = roles[actor][j];

                if (roles[actors[i]][j] == asset.MINTER_ROLE() || roles[actors[i]][j] == asset.WITNESS_ROLE()) {
                    bytes32 symbolHash = keccak256(abi.encodePacked(asset.symbol()));
                    assertEq(asset.mintLimit(actors[i]), limits[actors[i]][symbolHash], "Wrong mint limit");
                }
            }
        }
    }

    function _assertWhitelistedChains() internal view {
        for (uint256 i; i < assets.length; ++i) {
            WrappedAsset asset = _getAssetByEnvHash(i);
            _assertWhitelistedChains(address(asset));
        }
    }

    function _assertWhitelistedChains(address _asset) internal view {
        WrappedAsset asset = WrappedAsset(_asset);
        for (uint256 i; i < supportedChains.length; ++i) {
            assertTrue(asset.chainsWhitelist(supportedChains[i]), "Chain not whitelisted");
        }
    }

    /*
        - MANUAL ASSERTIONS: VALUES MUST BE PROVIDED BY PARENT SCRIPT -
    */

    function _manuallyAssertRoles(address knownMerchant, address knownWitness, address knownAdmin) internal view {
        assertEq(beacon.owner(), knownAdmin, "Beacon ownership");
        assertEq(factory.pendingOwner(), knownAdmin, "Factory ownership");

        for (uint256 i; i < assets.length; ++i) {
            WrappedAsset asset = _getAssetByEnvHash(i);
            assertTrue(asset.hasRole(asset.MINTER_ROLE(), knownMerchant), "Missing minter role");
            assertTrue(asset.hasRole(asset.BURNER_ROLE(), knownMerchant), "Missing burner role");
            assertTrue(asset.hasRole(asset.WITNESS_ROLE(), knownWitness), "Missing witness role");
            assertTrue(asset.hasRole(asset.DEFAULT_ADMIN_ROLE(), knownAdmin), "Missing multisig role");
        }
    }

    function _manuallyAssertLimits(address knownMerchant, address knownWitness, SymbolLimit[] memory symbolLimits)
        internal
        view
    {
        for (uint256 i; i < assets.length; ++i) {
            WrappedAsset asset = _getAssetByEnvHash(i);
            bytes32 symbolHash = keccak256(abi.encodePacked(assets[i].symbol));

            for (uint256 j; j < symbolLimits.length; ++j) {
                if (symbolHash == keccak256(abi.encodePacked(symbolLimits[j].symbol))) {
                    assertEq(asset.mintLimit(knownMerchant), symbolLimits[j].limit, "Wrong mint limit for minter");
                    assertEq(asset.mintLimit(knownWitness), symbolLimits[j].limit, "Wrong mint limit for witness");
                }
            }
        }
    }

    function _manuallyAssertChains(uint256[] memory knownChains, uint256 currentChain) internal view {
        for (uint256 i; i < assets.length; ++i) {
            WrappedAsset asset = _getAssetByEnvHash(i);
            for (uint256 j; j < knownChains.length; ++j) {
                if (knownChains[j] != currentChain) {
                    assertTrue(asset.chainsWhitelist(knownChains[j]), "Chain not whitelisted");
                }
            }
            assertFalse(asset.chainsWhitelist(9999), "Wrong chain whitelisted");
        }
    }
}
