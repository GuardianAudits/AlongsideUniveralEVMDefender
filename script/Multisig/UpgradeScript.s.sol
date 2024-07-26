// // SPDX-License-Identifier: UNLICENSED
// pragma solidity >=0.8.0;

// import "script/BaseScript.sol";
// import {GnosisTest} from "test/Helpers/GnosisTest.sol";

// import {Script, console2} from "forge-std/Script.sol";
// import {ERC20Mock} from "test/Mocks/ERC20Mock.sol";
// import {UpgradeableBeacon} from "openzeppelin-contracts/proxy/beacon/UpgradeableBeacon.sol";

// contract UpgradeScript is BaseScript, GnosisTest {
//     using SafeTestLib for SafeInstance;

//     function run() public {
//         run(vm.envString("ENVIRONMENT"));
//     }

//     function run(string memory env) public {
//         string memory env = vm.envString("ENVIRONMENT");

//         uint256 numChains = supportedChains.length;
//         for (uint256 i; i < numChains; ++i) {
//             _upgradeChain(env, supportedChains[i]);
//         }
//     }

//     function _upgradeChain(string memory env, uint256 chainId) internal {
//         _loadEnv(env, chainId);

//         if (keccak256(abi.encodePacked(env)) == keccak256(abi.encodePacked("staging"))) {
//             vm.startBroadcast(vm.envUint("MULTISIG_KEY"));
//             WrappedAsset newImpl = new WrappedAsset();
//             beacon.upgradeTo(address(newImpl));
//         } else if (keccak256(abi.encodePacked(env)) == keccak256(abi.encodePacked("production"))) {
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
