// // SPDX-License-Identifier: UNLICENSED
// pragma solidity >=0.8.0;

// import "script/BaseScript.sol";
// import "safe-tools/SafeTestTools.sol";

// import {Script, console2} from "forge-std/Script.sol";
// import {ERC20Mock} from "test/Mocks/ERC20Mock.sol";
// import {UpgradeableBeacon} from "openzeppelin-contracts/proxy/beacon/UpgradeableBeacon.sol";

// contract StagingUpgradeScript is BaseScript, SafeTestTools {
//     using SafeTestLib for SafeInstance;

//     function run() public {
//         run(vm.envString("ENVIRONMENT"));
//     }

//     function run(string memory env) public {
//         _upgradeChain("ARBITRUM");
//         _upgradeChain("BASE");
//         _upgradeChain("AVALANCHE");
//         _upgradeChain("POLYGON");
//     }

//     function _upgradeChain(string memory env, uint256 chainId) internal {
//         _loadEnv(env, chainId);

//         if (keccak256(abi.encodePacked(env)) == keccak256(abi.encodePacked("staging"))) {
//             vm.startBroadcast(vm.envUint("MULTISIG_KEY"));
//             WrappedAsset newImpl = new WrappedAsset();
//             beacon.upgradeTo(address(newImpl));
//         } else if (keccak256(abi.encodePacked(env)) == keccak256(abi.encodePacked("staging"))) {
//             SafeInstance memory safeInstance = _attachToSafe(multisig);
//             vm.startBroadcast(deployerKey);
//             WrappedAsset newImpl = new WrappedAsset();
//             safeInstance.execTransaction({
//                 to: address(beacon),
//                 value: 0,
//                 data: abi.encodeWithSelector(beacon.upgradeTo.selector, address(newImpl))
//             });
//         }

//         vm.stopBroadcast();
//     }
// }
