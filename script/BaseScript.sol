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

contract BaseScript is Script, Test {
    using stdJson for string;

    struct Asset {
        string name;
        string symbol;
        address proxyAddr;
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
        deployerKey = vm.envUint("DEPLOYER_KEY");

        _loadRpc(chain);
        _loadContracts(environment);
        _loadAssets(environment);
        _loadChains(environment);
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

    function _loadContracts(string memory environment) internal {
        string memory json = vm.readFile(JSON_FILE_PATH);
        string memory key = string(abi.encodePacked(".", environment, ".contracts."));

        factory = WrapFactory(json.readAddress(string(abi.encodePacked(key, "factory"))));
        beacon = UpgradeableBeacon(json.readAddress(string(abi.encodePacked(key, "beacon"))));
        reactor = ExclusiveDutchOrderReactor(payable(json.readAddress(string(abi.encodePacked(key, "reactor")))));
        quoter = OrderQuoter(json.readAddress(string(abi.encodePacked(key, "quoter"))));
    }

    function _loadAssets(string memory environment) internal {
        string memory json = vm.readFile(JSON_FILE_PATH);

        for (uint256 i; true;) {
            string memory key = string(abi.encodePacked(".", environment, ".assets[", vm.toString(i), "]"));
            if (!vm.keyExistsJson(json, key)) break;

            Asset memory asset = Asset({
                name: json.readString(string(abi.encodePacked(key, ".name"))),
                symbol: json.readString(string(abi.encodePacked(key, ".symbol"))),
                proxyAddr: json.readAddress(string(abi.encodePacked(key, ".address")))
            });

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

            key = string(abi.encodePacked(key, ".limits"));
            if (vm.keyExistsJson(json, key)) {
                uint256 assetsLength = assets.length;
                for (uint256 j; j < assetsLength; ++j) {
                    uint256 limit = json.readUint(string(abi.encodePacked(key, ".", assets[j].symbol)));
                    if (limit != 0) {
                        limits[actor][keccak256(abi.encodePacked(assets[j].symbol))] = limit;
                    }
                }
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

        console2.log("Assets: ", assets.length);
        assetsAddr = new address[](assets.length);
        for (uint256 i; i < assets.length; ++i) {
            WrappedAsset.Operator[] memory operators = _getOperators(assets[i].symbol);
            address asset = _deployAsset(assets[i].name, assets[i].symbol, operators, chainsWhitelist);
            assetsAddr[i] = asset;
            assets[i].proxyAddr = asset;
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

    function _assertOwnership() internal view {
        assertTrue(factory.pendingOwner() == multisig || factory.owner() == multisig, "Factory ownership");
        assertEq(beacon.owner(), multisig, "Beacon ownership");
    }

    function _assertRoles() internal view {
        for (uint256 i; i < assets.length; ++i) {
            WrappedAsset asset = WrappedAsset(assets[i].proxyAddr);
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
            WrappedAsset asset = WrappedAsset(assets[i].proxyAddr);
            _assertLimits(address(asset));
        }
    }

    function _assertLimits(address _asset) internal view {
        WrappedAsset asset = WrappedAsset(_asset);
        for (uint256 i; i < actors.length; ++i) {
            address actor = actors[i];
            uint256 rolesLength = roles[actor].length;
            for (uint256 j; j < rolesLength; ++j) {
                bytes32 role = roles[actor][j];

                if (role == asset.MINTER_ROLE() || role == asset.WITNESS_ROLE()) {
                    bytes32 symbolHash = keccak256(abi.encodePacked(asset.symbol()));
                    assertEq(asset.mintLimit(actors[i]), limits[actors[i]][symbolHash], "Wrong mint limit");
                }
            }
        }
    }

    function _assertWhitelistedChains() internal view {
        for (uint256 i; i < assets.length; ++i) {
            WrappedAsset asset = WrappedAsset(assets[i].proxyAddr);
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
            WrappedAsset asset = WrappedAsset(assets[i].proxyAddr);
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
            WrappedAsset asset = WrappedAsset(assets[i].proxyAddr);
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
            WrappedAsset asset = WrappedAsset(assets[i].proxyAddr);
            for (uint256 j; j < knownChains.length; ++j) {
                if (knownChains[j] != currentChain) {
                    assertTrue(asset.chainsWhitelist(knownChains[j]), "Chain not whitelisted");
                }
            }
            assertFalse(asset.chainsWhitelist(9999), "Wrong chain whitelisted");
        }
    }
}
