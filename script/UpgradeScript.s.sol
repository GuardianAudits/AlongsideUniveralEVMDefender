// SPDX-License-Identifier: UNLICENSED
pragma solidity >=0.8.0;

import "script/BaseScript.sol";

import {Script, console2} from "forge-std/Script.sol";
import {ERC20Mock} from "test/Mocks/ERC20Mock.sol";
import {UpgradeableBeacon} from "openzeppelin-contracts/proxy/beacon/UpgradeableBeacon.sol";

contract StagingDeploymentScript is BaseScript {
    function run() public {
        _loadEnv("staging", 0);

        _upgradeChain("ARBITRUM");
        _upgradeChain("BASE");
        _upgradeChain("AVALANCHE");
        _upgradeChain("POLYGON");
    }

    function _upgradeChain(string memory chainName) internal {
        vm.createSelectFork(vm.envString(string(abi.encodePacked("RPC_", chainName))));

        WrapFactory factory = WrapFactory(0x352b216f02079284b333FAB954ee1Cd19c780FEb);
        UpgradeableBeacon beacon = factory.beacon();

        vm.startBroadcast(multisigKey);
        WrappedAsset newImpl = new WrappedAsset();
        beacon.upgradeTo(address(newImpl));
        vm.stopBroadcast();
    }
}
