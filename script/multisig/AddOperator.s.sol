pragma solidity ^0.8.20;

import {Script, console} from "forge-std/Script.sol";
import {Environment, UniversalChain, TypesLibrary} from "script/base/Types.sol";
import {MerchantBase} from "src/Merchant/MerchantBase.sol";

import {MerchantController} from "src/WrappedAssets/MerchantController.sol";

import {GnosisTest, GnosisTransaction} from "test/Helpers/GnosisTest.sol";
import {AccessControl} from "openzeppelin-contracts/access/AccessControl.sol";

contract GrantRole is Script {
    using TypesLibrary for UniversalChain;

    Environment constant ENVIRONMENT = Environment.Production;
    UniversalChain constant CHAIN = UniversalChain.Base;

    address constant MULTISIG = 0x74eD5ED72Df3BFF374e4C87B8ff4bdEbCA954Abe;
    MerchantBase constant MERCHANT = MerchantBase(0x77C846c62DC7A04cc108A5D6285Ad4D1259cDF11);

    address constant NEW_ROLE_HOLDER = 0xE546eC3493DC18fDf34A28ff070BB0DC0662C343;

    bytes32 constant DEFAULT_ADMIN_ROLE = 0x00;
    bytes32 constant EXECUTOR_ROLE = keccak256("EXECUTOR_ROLE");
    bytes32 constant WITNESS_ROLE = keccak256("WITNESS_ROLE");

    function run() public {
        vm.createSelectFork(vm.rpcUrl(CHAIN.toString()));

        MerchantController merchantController = MerchantController(0x09485A0a7Cf3A0087cB87Cfa45e600702Dcff3dd);

        GnosisTransaction[] memory batch = new GnosisTransaction[](6);

        batch[0] = GnosisTransaction({
            to: address(merchantController),
            data: abi.encodeWithSelector(AccessControl.grantRole.selector, merchantController.MINTER_ROLE(), address(0x77C846c62DC7A04cc108A5D6285Ad4D1259cDF11))
        });
        batch[1] = GnosisTransaction({
            to: address(merchantController),
            data: abi.encodeWithSelector(AccessControl.grantRole.selector, merchantController.BURNER_ROLE(), address(0x77C846c62DC7A04cc108A5D6285Ad4D1259cDF11))
        });
        batch[2] = GnosisTransaction({
            to: address(merchantController),
            data: abi.encodeWithSelector(MerchantController.setMintLimit.selector, address(0x77C846c62DC7A04cc108A5D6285Ad4D1259cDF11), 1_000_000 ether)
        });
        batch[3] = GnosisTransaction({
            to: address(merchantController),
            data: abi.encodeWithSelector(AccessControl.grantRole.selector, merchantController.MINTER_ROLE(), address(0xAcfeBfB39C6811449C01b9f82C56b448A9d879Da))
        });
        batch[4] = GnosisTransaction({
            to: address(merchantController),
            data: abi.encodeWithSelector(AccessControl.grantRole.selector, merchantController.BURNER_ROLE(), address(0xAcfeBfB39C6811449C01b9f82C56b448A9d879Da))
        });
        batch[5] = GnosisTransaction({
            to: address(merchantController),
            data: abi.encodeWithSelector(MerchantController.setMintLimit.selector, address(0xAcfeBfB39C6811449C01b9f82C56b448A9d879Da), 1_000_000 ether)
        });

        GnosisTest gnosis = new GnosisTest(MULTISIG);

        bytes memory batchExecutionData = gnosis.getBatchExecutionData(batch);

        console.log("Multisig execution data:");
        console.logBytes(batchExecutionData);
    }
    
}