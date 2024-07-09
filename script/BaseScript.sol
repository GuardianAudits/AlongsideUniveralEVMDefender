// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.0;

import {Script, console2, stdJson} from "forge-std/Script.sol";
import {Test} from "forge-std/Test.sol";

import {WrapFactory} from "src/WrappedAssets/WrapFactory.sol";
import {WrappedAsset} from "src/WrappedAssets/WrappedAsset.sol";

import {IPermit2} from "permit2/src/interfaces/IPermit2.sol";
import {ExclusiveDutchOrderReactor} from "UniswapX/src/reactors/ExclusiveDutchOrderReactor.sol";
import {OrderQuoter} from "UniswapX/src/lens/OrderQuoter.sol";

abstract contract BaseScript is Script, Test {
    using stdJson for string;

    struct Asset {
        string name;
        string symbol;
        address development;
        address staging;
        address production;
    }

    string private constant JSON_FILE_PATH = "./script/Universal.json";

    address internal constant PERMIT2 = 0x000000000022D473030F116dDEE9F6B43aC78BA3;

    Asset[] public assets;
    uint256[] public supportedChains;

    uint256 public arbitrumFork;
    uint256 public baseFork;
    uint256 public avalancheFork;
    uint256 public polygonFork;

    bytes32 internal deploySalt;

    uint256 public deployerKey;

    address public multisig;
    address public witness;
    address public minter;
    address public burner;
    address public user;

    mapping(address => uint256) limits;

    function _loadEnv(string memory environment, uint256 chain) internal {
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

        multisig = vm.envAddress("MULTISIG_ADDR");
        witness = vm.envAddress("WITNESS_ADDR");
        minter = vm.envAddress("MINTER_ADDR");
        burner = vm.envAddress("BURNER_ADDR");

        _loadChains(environment, chain);
        _getAssets();
        _getActors(environment);
    }

    function _loadChains(string memory env, uint256 chain) internal {
        string memory json = vm.readFile(JSON_FILE_PATH);

        for (uint256 i; true; ++i) {
            string memory key = string(abi.encodePacked(".chains[", vm.toString(i), "]"));
            bytes memory chainDetails = json.parseRaw(key);
            if (chainDetails.length == 0) break;

            uint256 id = json.readUint(string(abi.encodePacked(key, ".id")));

            if (
                keccak256(abi.encodePacked(json.readString(string(abi.encodePacked(key, ".environment")))))
                    == keccak256(abi.encodePacked(env))
            ) {
                supportedChains.push(id);
            }

            if (chain == 42161 || chain == 421614 || chain == 4216142) {
                string memory rpc = vm.envString("RPC_ARBITRUM");
                arbitrumFork = vm.createSelectFork(rpc);
            } else if (chain == 8453 || chain == 84532 || chain == 845321) {
                string memory rpc = vm.envString("RPC_BASE");
                baseFork = vm.createSelectFork(rpc);
            } else if (chain == 43114 || chain == 43113 || chain == 431133) {
                string memory rpc = vm.envString("RPC_AVALANCHE");
                avalancheFork = vm.createSelectFork(rpc);
            } else if (chain == 80001 || chain == 80002 || chain == 800011) {
                string memory rpc = vm.envString("RPC_POLYGON");
                polygonFork = vm.createSelectFork(rpc);
            }
        }
    }

    function _getAssets() internal {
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

    function _getActors(string memory environment) internal {
        string memory json = vm.readFile(JSON_FILE_PATH);

        string memory key = string(abi.encodePacked(".actors"));

        assertEq(
            json.readAddress(string(abi.encodePacked(key, ".minter.", environment))), minter, "Wrong minter address."
        );
        limits[minter] = json.readUint(string(abi.encodePacked(key, ".minter.limit")));
        assertEq(
            json.readAddress(string(abi.encodePacked(key, ".burner.", environment))), burner, "Wrong burner address."
        );
        assertEq(
            json.readAddress(string(abi.encodePacked(key, ".witness.", environment))), witness, "Wrong witness address."
        );
        limits[witness] = json.readUint(string(abi.encodePacked(key, ".witness.limit")));
        assertEq(
            json.readAddress(string(abi.encodePacked(key, ".multisig.", environment))),
            multisig,
            "Wrong multisig address."
        );
    }

    function _deployFactory() internal returns (address, address) {
        vm.startBroadcast(deployerKey);

        WrappedAsset implementation = new WrappedAsset{salt: deploySalt}();
        WrapFactory factory = new WrapFactory{salt: deploySalt}(address(implementation), vm.addr(deployerKey));

        vm.stopBroadcast();

        address beacon = address(factory.beacon());

        console2.log("Wrap Factory: ", address(factory));
        console2.log("Upgradeable Beacon: ", beacon);

        return (address(factory), beacon);
    }

    function _deployAsset(
        address factory,
        string memory name,
        string memory symbol,
        WrappedAsset.Operator[] memory operators,
        uint256[] memory chains
    ) internal returns (address asset) {
        require(factory != address(0), "Zero Address");

        WrapFactory wrapFactory = WrapFactory(factory);

        vm.broadcast(deployerKey);
        asset = wrapFactory.deployBeaconProxy(name, symbol, operators, chains);

        console2.log(name, "address: ", asset);

        return asset;
    }

    function _deployWrappedAssets()
        internal
        returns (
            address factoryAddr,
            address beacon,
            address[] memory assetsAddr
        )
    {
        (factoryAddr, beacon) = _deployFactory();

        WrappedAsset.Operator[] memory operators = new WrappedAsset.Operator[](
            3
        );
        uint256[] memory chainsWhitelist = new uint256[](
            supportedChains.length
        );

        operators[0] = WrappedAsset.Operator(
            keccak256("MINTER_ROLE"),
            minter,
            100_000 ether
        );
        operators[1] = WrappedAsset.Operator(
            keccak256("BURNER_ROLE"),
            burner,
            0
        );
        operators[2] = WrappedAsset.Operator(
            keccak256("WITNESS_ROLE"),
            witness,
            200_000 ether
        );

        for (uint256 i; i < supportedChains.length; ) {
            chainsWhitelist[i] = supportedChains[i];

            unchecked {
                ++i;
            }
        }

        bytes32 envHash = keccak256(
            abi.encodePacked(vm.envString("ENVIRONMENT"))
        );

        console2.log("Assets: ", assets.length);
        assetsAddr = new address[](assets.length);
        for (uint256 i; i < assets.length; ++i) {
            address asset = _deployAsset(
                factoryAddr,
                assets[i].name,
                assets[i].symbol,
                operators,
                chainsWhitelist
            );
            assetsAddr[i] = asset;

            if (envHash == keccak256(abi.encodePacked("development"))) {
                assets[i].development = asset;
            } else if (envHash == keccak256(abi.encodePacked("staging"))) {
                assets[i].staging = asset;
            } else if (envHash == keccak256(abi.encodePacked("production"))) {
                assets[i].production = asset;
            }
        }

        vm.broadcast(deployerKey);
        WrapFactory(factoryAddr).transferOwnership(multisig);
    }

    function _mockPermit2() internal {
        bytes memory bytecode = vm.getDeployedCode(
            "lib/UniswapX/lib/permit2/out/Permit2.sol/Permit2.json"
        );

        vm.rpc(
            "anvil_setCode",
            string(
                abi.encodePacked(
                    '["',
                    vm.toString(PERMIT2),
                    '", "',
                    vm.toString(bytecode),
                    '"]'
                )
            )
        );
    }

    function _deployAggregator()
        internal
        returns (address reactorAddr, address quoterAddr)
    {
        vm.startBroadcast(deployerKey);

        ExclusiveDutchOrderReactor reactor = new ExclusiveDutchOrderReactor{
            salt: deploySalt
        }(IPermit2(PERMIT2), multisig);
        OrderQuoter quoter = new OrderQuoter{salt: deploySalt}();

        vm.stopBroadcast();

        reactorAddr = address(reactor);
        quoterAddr = address(quoter);

        console2.log("Reactor: ", reactorAddr);
        console2.log("Quoter: ", quoterAddr);
    }
}
