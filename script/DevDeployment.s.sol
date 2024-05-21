// SPDX-License-Identifier: UNLICENSED
pragma solidity >=0.8.0;

import "script/BaseScript.sol";

import {Script, console2} from "forge-std/Script.sol";
import {DEV_MINTER, DEV_BURNER, DEV_WITNESS, USDC_BASE, USDC_ARBITRUM, AssetsHelper, Asset} from "script/Config.sol";

import {WrapFactory} from "src/WrappedAssets/WrapFactory.sol";
import {WrappedAsset} from "src/WrappedAssets/WrappedAsset.sol";
import {ExclusiveDutchOrderReactor} from "UniswapX/src/reactors/ExclusiveDutchOrderReactor.sol";
import {OrderQuoter} from "UniswapX/src/lens/OrderQuoter.sol";
import {IPermit2} from "permit2/src/interfaces/IPermit2.sol";

import {DeployWrappedAssetsScript} from "./WrappedAssets/DeployWrappedAssets.s.sol";
import {DeployAggregatorScript} from "./Aggregator/DeployAggregator.s.sol";
import {DeployPermit2Script} from "./Aggregator/DeployPermit2.s.sol";

import {ERC20Mock} from "test/WrappedAssets/mocks/ERC20Mock.sol";

contract DevDeploymentScript is BaseScript {
    uint256 public immutable baseFork;
    uint256 public immutable arbitrumFork;
    uint256[] public chains;

    address public immutable multisig;
    address public immutable deployer;

    WrapFactory public immutable factory;
    address public immutable beacon;
    ExclusiveDutchOrderReactor public immutable reactor;
    OrderQuoter public immutable quoter;
    IPermit2 public immutable permit2;

    DeployWrappedAssetsScript private wrappedAssetsDeployer;
    DeployPermit2Script private permit2Deployer;
    DeployAggregatorScript private aggregatorDeployer;

    Asset[] public assets;

    constructor() {
        baseFork = vm.createFork(vm.envString("DEV_RPC_BASE"));
        arbitrumFork = vm.createFork(vm.envString("DEV_RPC_ARBITRUM"));

        chains.push(baseFork);
        chains.push(arbitrumFork);

        multisig = vm.addr(multisigKey);
        deployer = vm.addr(deployerKey);

        factory = WrapFactory(vm.computeCreateAddress(deployer, 1));
        beacon = vm.computeCreateAddress(address(factory), 1);
        permit2 = IPermit2(0x000000000022D473030F116dDEE9F6B43aC78BA3);
        reactor = ExclusiveDutchOrderReactor(
            payable(vm.computeCreateAddress(deployer, 2))
        );
        quoter = OrderQuoter(vm.computeCreateAddress(deployer, 3));

        wrappedAssetsDeployer = new DeployWrappedAssetsScript();
        permit2Deployer = new DeployPermit2Script();
        aggregatorDeployer = new DeployAggregatorScript();

        vm.makePersistent(address(wrappedAssetsDeployer));
        vm.makePersistent(address(permit2Deployer));
        vm.makePersistent(address(aggregatorDeployer));
    }

    function run() public {
        _validateDeployer();

        console2.log("- Deploying Arbitrum Chain -");
        _deployChain(arbitrumFork, USDC_ARBITRUM);
        console2.log("- Deploying Base Chain -");
        _deployChain(baseFork, USDC_BASE);
    }

    function _deployChain(uint256 chain, address usdc) internal {
        vm.selectFork(chain);

        (
            address newFactory,
            address newBeacon,
            Asset[] memory memAssets
        ) = wrappedAssetsDeployer.run(multisig);
        require(newFactory == address(factory), "Factory address mimsmatch");
        require(newBeacon == beacon, "Beacon address mimsmatch");

        if (address(permit2).code.length == 0) {
            permit2Deployer.run();
        }

        (address newReactor, address newQuoter) = aggregatorDeployer.run(
            address(permit2),
            multisig
        );
        require(newReactor == address(reactor), "Reactor address mimsmatch");
        require(newQuoter == address(quoter), "Quoter address mimsmatch");

        console2.log(memAssets.length);
        uint256 length = memAssets.length;
        for (uint256 i; i < length; ++i) {
            assets.push(memAssets[i]);
            WrappedAsset wrappedAsset = WrappedAsset(
                memAssets[i].deployedAddress
            );

            vm.startBroadcast(multisigKey);
            wrappedAsset.grantRole(wrappedAsset.WITNESS_ROLE(), DEV_WITNESS);
            wrappedAsset.grantRole(wrappedAsset.MINTER_ROLE(), DEV_MINTER);
            wrappedAsset.grantRole(wrappedAsset.BURNER_ROLE(), DEV_BURNER);

            wrappedAsset.setMintLimit(DEV_MINTER, 100_000 ether);
            wrappedAsset.setMintLimit(DEV_WITNESS, 200_000 ether);
            vm.stopBroadcast();
        }

        if (address(usdc).code.length == 0) {
            ERC20Mock mockImpl = new ERC20Mock("USD Coin", "USDC");
            vm.rpc(
                "anvil_setCode",
                string(
                    abi.encodePacked(
                        '["',
                        vm.toString(usdc),
                        '", "',
                        vm.toString(address(mockImpl).code),
                        '"]'
                    )
                )
            );
        }
    }

    function _validateDeployer() internal {
        uint256 length = chains.length;

        for (uint256 i; i < length; ++i) {
            vm.selectFork(chains[i]);
            require(vm.getNonce(deployer) == 0, "Deployer wallet is not new.");
        }
    }
}
