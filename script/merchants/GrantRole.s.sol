pragma solidity ^0.8.20;

import {Script, console} from "forge-std/Script.sol";
import {Environment, UniversalChain, TypesLibrary} from "script/base/Types.sol";
import {MerchantBase} from "src/Merchant/MerchantBase.sol";
import {MerchantL1} from "src/Merchant/MerchantL1.sol";

import {GnosisTest, GnosisTransaction} from "test/Helpers/GnosisTest.sol";
import {AccessControl} from "openzeppelin-contracts/access/AccessControl.sol";

contract GrantRole is Script {
    using TypesLibrary for UniversalChain;

    Environment constant ENVIRONMENT = Environment.Production;
    UniversalChain constant CHAIN = UniversalChain.Ethereum;

    address constant MULTISIG = 0x74eD5ED72Df3BFF374e4C87B8ff4bdEbCA954Abe;
    MerchantBase constant MERCHANT = MerchantBase(0xAcfeBfB39C6811449C01b9f82C56b448A9d879Da);

    address constant NEW_ROLE_HOLDER = 0xE546eC3493DC18fDf34A28ff070BB0DC0662C343;

    bytes32 constant DEFAULT_ADMIN_ROLE = 0x00;
    bytes32 constant EXECUTOR_ROLE = keccak256("EXECUTOR_ROLE");
    bytes32 constant WITNESS_ROLE = keccak256("WITNESS_ROLE");

    function run() public {
        vm.createSelectFork(vm.rpcUrl(CHAIN.toString()));

        GnosisTransaction[] memory batch = new GnosisTransaction[](1);

        batch[0] = GnosisTransaction({
            to: address(MERCHANT),
            data: abi.encodeWithSelector(MerchantL1.setCbDeposit.selector, address(0x803FDD3446f2CA7F7721370F4055dB6F82DAc2a4))
        });

        GnosisTest gnosis = new GnosisTest(MULTISIG);

        bytes memory batchExecutionData = gnosis.getBatchExecutionData(batch);

        console.log("Multisig execution data:");
        console.logBytes(batchExecutionData);
    }
    
}