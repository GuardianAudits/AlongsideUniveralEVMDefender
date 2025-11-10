// SPDX-License-Identifier: UNLICENSED
pragma solidity >=0.8.0;

import {Script, console} from "forge-std/Script.sol";

import {MerchantController} from "src/WrappedAssets/MerchantController.sol";

contract GrantWitnessRoleStaging is Script {
    // Staging
    address constant WITNESS = 0x389d490B09C8D6b64194694AD0859892ae75b9cf;
    address constant MERCHANT_CONTROLLER = 0x35194d52C595c2469ec210505832C058fCe5f92d;

    bytes32 public constant WITNESS_ROLE = keccak256("WITNESS_ROLE");

    function run() public {
        vm.createSelectFork(vm.rpcUrl("sepolia_base"));

        vm.startBroadcast();
        {
            // Grant witness role to WITNESS
            MerchantController(MERCHANT_CONTROLLER).grantRole(WITNESS_ROLE, WITNESS);

            // Increase mint limit to uint256 max
            MerchantController(MERCHANT_CONTROLLER).setMintLimit(WITNESS, type(uint256).max);
        }
        vm.stopBroadcast();
    }

}
