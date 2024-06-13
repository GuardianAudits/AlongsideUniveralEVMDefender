// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.0;

import {Script, console2, stdJson} from "forge-std/Script.sol";

import {WrapFactory} from "src/WrappedAssets/WrapFactory.sol";
import {WrappedAsset} from "src/WrappedAssets/WrappedAsset.sol";

import {IPermit2} from "permit2/src/interfaces/IPermit2.sol";
import {ExclusiveDutchOrderReactor} from "UniswapX/src/reactors/ExclusiveDutchOrderReactor.sol";
import {OrderQuoter} from "UniswapX/src/lens/OrderQuoter.sol";

abstract contract BaseScript is Script {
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

    uint256 public baseFork;
    uint256 public arbitrumFork;
    uint256 public avalancheFork;
    uint256 public polygonFork;

    Asset[] public assets;
    uint256[] public supportedChains;

    uint256 internal multisigKey;
    uint256 internal privateKey;
    bytes32 internal deploySalt;

    address public multisig;
    address public witness;
    address public minter;
    address public burner;

    constructor() {
        deploySalt = keccak256(abi.encodePacked(vm.envString("DEPLOY_SALT")));

        bytes32 env = keccak256(abi.encodePacked(vm.envString("ENVIRONMENT")));
        if (env == keccak256(abi.encodePacked("PROD"))) {} else if (env == keccak256(abi.encodePacked("STAGING"))) {
            _loadStagingEnv(vm.envUint("CHAIN"));
        } else {
            _loadDevEnv(vm.envUint("CHAIN"));
        }
    }

    function _loadDevEnv(uint256 chain) internal {
        privateKey = vm.envUint("DEV_DEPLOYER_KEY");
        multisigKey = vm.envUint("DEV_MULTISIG_KEY");
        deploySalt = keccak256(abi.encodePacked(vm.envString("DEPLOY_SALT")));

        string memory json = vm.readFile(JSON_FILE_PATH);
        multisig = json.readAddress(".addresses.multisig.development");
        witness = json.readAddress(".addresses.witness.development");
        minter = json.readAddress(".addresses.minter.development");
        burner = json.readAddress(".addresses.burner.development");

        _loadChains("development", chain);
    }

    function _loadStagingEnv(uint256 chain) internal {
        privateKey = vm.envUint("STAGING_DEPLOYER_KEY");
        multisigKey = vm.envUint("STAGING_MULTISIG_KEY");
        deploySalt = keccak256(abi.encodePacked(vm.envString("DEPLOY_SALT")));

        string memory json = vm.readFile(JSON_FILE_PATH);
        multisig = json.readAddress(".addresses.multisig.staging");
        witness = json.readAddress(".addresses.witness.staging");
        minter = json.readAddress(".addresses.minter.staging");
        burner = json.readAddress(".addresses.burner.staging");

        _loadChains("staging", chain);
    }

    function _loadChains(string memory env, uint256 chain) internal {
        string memory json = vm.readFile(JSON_FILE_PATH);

        for (uint256 i; true;) {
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

            if (id == chain) {
                string memory rpc = vm.envString(json.readString(string(abi.encodePacked(key, ".rpc_env"))));
                vm.createSelectFork(rpc);
            }

            unchecked {
                ++i;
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

    function _deployFactory() internal returns (address, address) {
        vm.startBroadcast(multisigKey);

        WrappedAsset implementation = new WrappedAsset{salt: deploySalt}();
        WrapFactory factory = new WrapFactory{salt: deploySalt}(address(implementation), multisig);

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

        vm.broadcast();
        asset = wrapFactory.deployBeaconProxy(name, symbol, operators, chains);

        console2.log(name, "address: ", asset);

        return asset;
    }

    function _deployWrappedAssets()
        internal
        returns (address factoryAddr, address beacon, address[] memory assetsAddr)
    {
        (factoryAddr, beacon) = _deployFactory();

        _getAssets();

        WrappedAsset.Operator[] memory operators = new WrappedAsset.Operator[](3);
        uint256[] memory chainsWhitelist = new uint256[](supportedChains.length);

        operators[0] = WrappedAsset.Operator(keccak256("MINTER_ROLE"), minter, 100_000 ether);
        operators[1] = WrappedAsset.Operator(keccak256("BURNER_ROLE"), burner, 0);
        operators[2] = WrappedAsset.Operator(keccak256("WITNESS_ROLE"), witness, 200_000 ether);

        for (uint256 i; i < supportedChains.length;) {
            chainsWhitelist[i] = supportedChains[i];

            unchecked {
                ++i;
            }
        }

        assetsAddr = new address[](assets.length);
        for (uint256 i; i < assets.length; ++i) {
            address asset = _deployAsset(factoryAddr, assets[i].name, assets[i].symbol, operators, chainsWhitelist);
            assetsAddr[i] = asset;
        }
    }

    function _mockPermit2() internal {
        bytes memory bytecode = vm.getDeployedCode("lib/UniswapX/lib/permit2/out/Permit2.sol/Permit2.json");

        vm.rpc(
            "anvil_setCode",
            string(abi.encodePacked("[\"", vm.toString(PERMIT2), "\", \"", vm.toString(bytecode), "\"]"))
        );
    }

    function _deployAggregator() internal returns (address reactorAddr, address quoterAddr) {
        vm.startBroadcast(privateKey);

        ExclusiveDutchOrderReactor reactor =
            new ExclusiveDutchOrderReactor{salt: deploySalt}(IPermit2(PERMIT2), multisig);
        OrderQuoter quoter = new OrderQuoter{salt: deploySalt}();

        vm.stopBroadcast();

        reactorAddr = address(reactor);
        quoterAddr = address(quoter);

        console2.log("Reactor: ", reactorAddr);
        console2.log("Quoter: ", quoterAddr);
    }
}
