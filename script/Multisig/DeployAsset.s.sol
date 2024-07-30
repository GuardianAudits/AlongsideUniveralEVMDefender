// SPDX-License-Identifier: UNLICENSED
pragma solidity >=0.8.0;

import "script/BaseScript.sol";
import {GnosisTest, GnosisTransaction} from "test/Helpers/GnosisTest.sol";

import {Script, console2} from "forge-std/Script.sol";
import {ERC20Mock} from "test/Mocks/ERC20Mock.sol";
import {UpgradeableBeacon} from "openzeppelin-contracts/proxy/beacon/UpgradeableBeacon.sol";

import {BeaconProxy} from "openzeppelin-contracts/proxy/beacon/BeaconProxy.sol";
import {Create2} from "openzeppelin-contracts/utils/Create2.sol";

contract DeployAssetScript is BaseScript {
    bytes constant BEACON_BYTECODE =
        hex"60a06040526040516105bf3803806105bf83398101604081905261002291610387565b61002c828261003e565b506001600160a01b031660805261047e565b610047826100fe565b6040516001600160a01b038316907f1cf3b03a6cf19fa2baba4df148e9dcabedea7f8a5c07840e207e5c089be95d3e90600090a28051156100f2576100ed826001600160a01b0316635c60da1b6040518163ffffffff1660e01b8152600401602060405180830381865afa1580156100c3573d6000803e3d6000fd5b505050506040513d601f19601f820116820180604052508101906100e79190610447565b82610211565b505050565b6100fa610288565b5050565b806001600160a01b03163b60000361013957604051631933b43b60e21b81526001600160a01b03821660048201526024015b60405180910390fd5b807fa3f0ad74e5423aebfd80d3ef4346578335a9a72aeaee59ff6cb3582b35133d5080546001600160a01b0319166001600160a01b0392831617905560408051635c60da1b60e01b81529051600092841691635c60da1b9160048083019260209291908290030181865afa1580156101b5573d6000803e3d6000fd5b505050506040513d601f19601f820116820180604052508101906101d99190610447565b9050806001600160a01b03163b6000036100fa57604051634c9c8ce360e01b81526001600160a01b0382166004820152602401610130565b6060600080846001600160a01b03168460405161022e9190610462565b600060405180830381855af49150503d8060008114610269576040519150601f19603f3d011682016040523d82523d6000602084013e61026e565b606091505b50909250905061027f8583836102a9565b95945050505050565b34156102a75760405163b398979f60e01b815260040160405180910390fd5b565b6060826102be576102b982610308565b610301565b81511580156102d557506001600160a01b0384163b155b156102fe57604051639996b31560e01b81526001600160a01b0385166004820152602401610130565b50805b9392505050565b8051156103185780518082602001fd5b604051630a12f52160e11b815260040160405180910390fd5b80516001600160a01b038116811461034857600080fd5b919050565b634e487b7160e01b600052604160045260246000fd5b60005b8381101561037e578181015183820152602001610366565b50506000910152565b6000806040838503121561039a57600080fd5b6103a383610331565b60208401519092506001600160401b03808211156103c057600080fd5b818501915085601f8301126103d457600080fd5b8151818111156103e6576103e661034d565b604051601f8201601f19908116603f0116810190838211818310171561040e5761040e61034d565b8160405282815288602084870101111561042757600080fd5b610438836020830160208801610363565b80955050505050509250929050565b60006020828403121561045957600080fd5b61030182610331565b60008251610474818460208701610363565b9190910192915050565b6080516101276104986000396000601e01526101276000f3fe6080604052600a600c565b005b60186014601a565b60a0565b565b60007f00000000000000000000000000000000000000000000000000000000000000006001600160a01b0316635c60da1b6040518163ffffffff1660e01b8152600401602060405180830381865afa1580156079573d6000803e3d6000fd5b505050506040513d601f19601f82011682018060405250810190609b919060c3565b905090565b3660008037600080366000845af43d6000803e80801560be573d6000f35b3d6000fd5b60006020828403121560d457600080fd5b81516001600160a01b038116811460ea57600080fd5b939250505056fea2646970667358221220e95cdccd72830b7c9726f134c59083fb05b180f7c6fd229397252883fa68e8af64736f6c63430008190033";

    function run() public {
        string[] memory names = new string[](10);
        string[] memory symbols = new string[](10);
        names[0] = "Ethereum (Universal)";
        symbols[0] = "uETH";
        names[1] = "Avalanche (Universal)";
        symbols[1] = "uAVAX";
        names[2] = "Shiba Inu (Universal)";
        symbols[2] = "uSHIB";
        names[3] = "Chainlink (Universal)";
        symbols[3] = "uLINK";
        names[4] = "Matic (Universal)";
        symbols[4] = "uMATIC";
        names[5] = "Uniswap (Universal)";
        symbols[5] = "uUNI";
        names[6] = "Aptos (Universal)";
        symbols[6] = "uAPT";
        names[7] = "Stacks (Universal)";
        symbols[7] = "uSTX";
        names[8] = "Maker (Universal)";
        symbols[8] = "uMKR";
        names[9] = "Render (Universal)";
        symbols[9] = "uRNDR";
        run(vm.envString("ENVIRONMENT"), vm.envUint("CHAIN"), names, symbols);
    }

    function run(string memory env, string[] memory names, string[] memory symbols) public {
        if (bytes(env).length == 0) {
            env = vm.envString("ENVIRONMENT");
        }

        _loadChains(env);

        uint256 numChains = supportedChains.length;
        for (uint256 i; i < numChains; ++i) {
            _deployAssetsOnChain(env, supportedChains[i], names, symbols);
        }
    }

    function run(string memory env, uint256 chain, string[] memory names, string[] memory symbols) public {
        if (bytes(env).length == 0) {
            env = vm.envString("ENVIRONMENT");
        }

        _deployAssetsOnChain(env, chain, names, symbols);
    }

    function _deployAssetsOnChain(string memory env, uint256 chain, string[] memory names, string[] memory symbols)
        internal
    {
        _loadEnv(env, chain);

        uint256[] memory chainsWhitelist = _getChains();

        uint256 length = names.length;
        address[] memory newAssets = new address[](length);
        if (keccak256(abi.encodePacked(env)) == keccak256(abi.encodePacked("staging"))) {
            for (uint256 i; i < length; ++i) {
                WrappedAsset.Operator[] memory operators = _getOperators(symbols[i]);
                newAssets[i] = _deployAsset(names[i], symbols[i], operators, chainsWhitelist);

                console2.log(names[i], "address: ", newAssets[i]);
            }
        } else if (keccak256(abi.encodePacked(env)) == keccak256(abi.encodePacked("production"))) {
            assertEq(factory.owner(), multisig, "Factory owner is not multisig");

            GnosisTest gnosis;
            gnosis = new GnosisTest(multisig);
            gnosis.enableSimulation();

            GnosisTransaction[] memory batch = new GnosisTransaction[](length);
            for (uint256 i; i < length; ++i) {
                WrappedAsset.Operator[] memory operators = _getOperators(symbols[i]);

                batch[i] = GnosisTransaction({
                    to: address(factory),
                    data: abi.encodeWithSelector(
                        factory.deployBeaconProxy.selector, names[i], symbols[i], multisig, operators, chainsWhitelist
                    )
                });

                newAssets[i] = _precomputeAddress(names[i], symbols[i], operators, chainsWhitelist);
                console2.log(names[i], "address: ", newAssets[i]);
            }

            bytes memory batchExecutionData = gnosis.getBatchExecutionData(batch);
            gnosis.executeBatchData(batchExecutionData);

            console2.log("Multisig execution data:");
            console2.logBytes(batchExecutionData);
        }

        for (uint256 i; i < length; ++i) {
            _assertLimits(newAssets[i]);
            _assertRoles(newAssets[i]);
            _assertWhitelistedChains(newAssets[i]);
        }
    }

    function _precomputeAddress(
        string memory name,
        string memory symbol,
        WrappedAsset.Operator[] memory operators,
        uint256[] memory chainsWhitelist
    ) internal view returns (address) {
        bytes memory initializeData =
            abi.encodeWithSelector(WrappedAsset.initialize.selector, name, symbol, multisig, operators, chainsWhitelist);
        bytes32 bytecodeHash =
            keccak256(abi.encodePacked(BEACON_BYTECODE, abi.encode(address(factory.beacon()), initializeData)));
        bytes32 salt = keccak256(abi.encodePacked(name, symbol));

        return Create2.computeAddress(salt, bytecodeHash, address(factory));
    }
}
